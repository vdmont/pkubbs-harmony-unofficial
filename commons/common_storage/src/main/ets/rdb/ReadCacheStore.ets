import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { SafeLogger } from '@pkubbs/common_core';

export interface CachedPayloadRecord {
  cacheKey: string;
  kind: string;
  payloadJson: string;
  savedAt: number;
}

const STORE_CONFIG: relationalStore.StoreConfig = {
  name: 'pkubbs_read_cache.db',
  securityLevel: relationalStore.SecurityLevel.S1
};

const MAX_DISK_ENTRIES: number = 120;

const SQL_CREATE_READ_CACHE: string =
  'CREATE TABLE IF NOT EXISTS read_cache (' +
  'cache_key TEXT PRIMARY KEY, ' +
  'kind TEXT NOT NULL, ' +
  'payload_json TEXT NOT NULL, ' +
  'saved_at INTEGER NOT NULL, ' +
  'accessed_at INTEGER NOT NULL)';

/**
 * Bounded persistent L2 cache storing strictly parsed non-sensitive read-only JSON.
 * Never stores cookies, tokens, credentials, or raw HTML.
 */
export class ReadCacheStore {
  private store: relationalStore.RdbStore | null = null;

  async init(context: common.Context): Promise<void> {
    if (this.store !== null) {
      return;
    }
    try {
      const appContext: common.ApplicationContext = context.getApplicationContext();
      this.store = await relationalStore.getRdbStore(appContext, STORE_CONFIG);
      await this.store.executeSql(SQL_CREATE_READ_CACHE);
      SafeLogger.info('ReadCacheStore initialized');
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`ReadCacheStore init failed: code=${bizErr.code}`);
    }
  }

  async get(cacheKey: string): Promise<CachedPayloadRecord | null> {
    if (this.store === null || cacheKey.length === 0) {
      return null;
    }
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('read_cache');
      predicates.equalTo('cache_key', cacheKey);
      resultSet = await this.store.query(predicates, ['cache_key', 'kind', 'payload_json', 'saved_at']);
      if (!resultSet.goToFirstRow()) {
        return null;
      }
      const record: CachedPayloadRecord = {
        cacheKey: resultSet.getString(resultSet.getColumnIndex('cache_key')),
        kind: resultSet.getString(resultSet.getColumnIndex('kind')),
        payloadJson: resultSet.getString(resultSet.getColumnIndex('payload_json')),
        savedAt: resultSet.getLong(resultSet.getColumnIndex('saved_at'))
      };
      // Touch accessed_at for LRU disk eviction (best-effort)
      try {
        const touchPred: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('read_cache');
        touchPred.equalTo('cache_key', cacheKey);
        const touchBucket: relationalStore.ValuesBucket = { 'accessed_at': Date.now() };
        await this.store.update(touchBucket, touchPred);
      } catch (_touchErr) {
        // Ignore non-critical LRU timestamp update error
      }
      return record;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`ReadCacheStore get failed: code=${bizErr.code}`);
      return null;
    } finally {
      if (resultSet !== null) {
        resultSet.close();
      }
    }
  }

  async put(cacheKey: string, kind: string, payloadJson: string, savedAt: number): Promise<void> {
    if (this.store === null || cacheKey.length === 0 || payloadJson.length === 0) {
      return;
    }
    try {
      const delPred: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('read_cache');
      delPred.equalTo('cache_key', cacheKey);
      await this.store.delete(delPred);

      const now: number = Date.now();
      const bucket: relationalStore.ValuesBucket = {
        'cache_key': cacheKey,
        'kind': kind,
        'payload_json': payloadJson,
        'saved_at': savedAt > 0 ? savedAt : now,
        'accessed_at': now
      };
      await this.store.insert('read_cache', bucket);
      await this.pruneIfNeeded();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`ReadCacheStore put failed: code=${bizErr.code}`);
    }
  }

  private async pruneIfNeeded(): Promise<void> {
    if (this.store === null) {
      return;
    }
    const count: number = await this.getEntryCount();
    if (count <= MAX_DISK_ENTRIES) {
      return;
    }
    const excess: number = count - MAX_DISK_ENTRIES;
    let resultSet: relationalStore.ResultSet | null = null;
    const keysToDelete: string[] = [];
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('read_cache');
      predicates.orderByAsc('accessed_at');
      resultSet = await this.store.query(predicates, ['cache_key']);
      let idx: number = 0;
      while (idx < excess && resultSet.goToNextRow()) {
        keysToDelete.push(resultSet.getString(resultSet.getColumnIndex('cache_key')));
        idx++;
      }
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`ReadCacheStore prune scan failed: code=${bizErr.code}`);
    } finally {
      if (resultSet !== null) {
        resultSet.close();
      }
    }
    for (let i = 0; i < keysToDelete.length; i++) {
      try {
        const delPred: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('read_cache');
        delPred.equalTo('cache_key', keysToDelete[i]);
        await this.store.delete(delPred);
      } catch (_delErr) {
        // Continue pruning remaining rows
      }
    }
  }

  async getEntryCount(): Promise<number> {
    if (this.store === null) {
      return 0;
    }
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('read_cache');
      resultSet = await this.store.query(predicates, ['cache_key']);
      return resultSet.rowCount >= 0 ? resultSet.rowCount : 0;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`ReadCacheStore count failed: code=${bizErr.code}`);
      return 0;
    } finally {
      if (resultSet !== null) {
        resultSet.close();
      }
    }
  }

  async listByKind(kind: string, limit: number = 60): Promise<CachedPayloadRecord[]> {
    if (this.store === null || kind.length === 0) {
      return [];
    }
    const maxRows: number = limit > 0 ? Math.floor(limit) : 60;
    let resultSet: relationalStore.ResultSet | null = null;
    const out: CachedPayloadRecord[] = [];
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('read_cache');
      predicates.equalTo('kind', kind);
      predicates.orderByDesc('accessed_at');
      resultSet = await this.store.query(predicates, ['cache_key', 'kind', 'payload_json', 'saved_at']);
      while (out.length < maxRows && resultSet.goToNextRow()) {
        out.push({
          cacheKey: resultSet.getString(resultSet.getColumnIndex('cache_key')),
          kind: resultSet.getString(resultSet.getColumnIndex('kind')),
          payloadJson: resultSet.getString(resultSet.getColumnIndex('payload_json')),
          savedAt: resultSet.getLong(resultSet.getColumnIndex('saved_at'))
        });
      }
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`ReadCacheStore listByKind failed: code=${bizErr.code}`);
    } finally {
      if (resultSet !== null) {
        resultSet.close();
      }
    }
    return out;
  }

  async clearAll(): Promise<void> {
    if (this.store === null) {
      return;
    }
    try {
      await this.store.executeSql('DELETE FROM read_cache');
      SafeLogger.info('ReadCacheStore cleared');
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`ReadCacheStore clear failed: code=${bizErr.code}`);
    }
  }
}
