import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { SafeLogger } from '@pkubbs/common_core';

const DB_NAME: string = 'pkubbs_translation_cache.db';
const TABLE_NAME: string = 'translation_cache';
const CREATE_TABLE_SQL: string =
  `CREATE TABLE IF NOT EXISTS ${TABLE_NAME} (` +
  `cache_key TEXT PRIMARY KEY, ` +
  `target_lang TEXT NOT NULL, ` +
  `translated_text TEXT NOT NULL, ` +
  `provider_id TEXT NOT NULL, ` +
  `saved_at INTEGER NOT NULL` +
  `)`;

export interface TranslationCacheEntry {
  cacheKey: string;
  targetLang: string;
  translatedText: string;
  providerId: string;
  savedAt: number;
}

export class TranslationCacheStore {
  private store: relationalStore.RdbStore | null = null;

  async init(context: common.Context): Promise<void> {
    if (this.store !== null) {
      return;
    }
    try {
      const config: relationalStore.StoreConfig = {
        name: DB_NAME,
        securityLevel: relationalStore.SecurityLevel.S1
      };
      this.store = await relationalStore.getRdbStore(context.getApplicationContext(), config);
      await this.store.executeSql(CREATE_TABLE_SQL);
      SafeLogger.info('TranslationCacheStore initialized');
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`TranslationCacheStore init failed: code=${bizErr.code}`);
    }
  }

  async get(cacheKey: string): Promise<TranslationCacheEntry | null> {
    if (this.store === null || cacheKey.length === 0) {
      return null;
    }
    let rs: relationalStore.ResultSet | null = null;
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(TABLE_NAME);
      predicates.equalTo('cache_key', cacheKey);
      rs = await this.store.query(predicates);
      if (rs.goToFirstRow()) {
        return {
          cacheKey: rs.getString(rs.getColumnIndex('cache_key')),
          targetLang: rs.getString(rs.getColumnIndex('target_lang')),
          translatedText: rs.getString(rs.getColumnIndex('translated_text')),
          providerId: rs.getString(rs.getColumnIndex('provider_id')),
          savedAt: rs.getLong(rs.getColumnIndex('saved_at'))
        };
      }
      return null;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`TranslationCacheStore get failed: code=${bizErr.code}`);
      return null;
    } finally {
      if (rs !== null) {
        try {
          rs.close();
        } catch (_err) {
          // Ignore close error
        }
      }
    }
  }

  async put(cacheKey: string, targetLang: string, translatedText: string, providerId: string): Promise<void> {
    if (this.store === null || cacheKey.length === 0 || translatedText.length === 0) {
      return;
    }
    try {
      const bucket: relationalStore.ValuesBucket = {
        cache_key: cacheKey,
        target_lang: targetLang,
        translated_text: translatedText,
        provider_id: providerId,
        saved_at: Date.now()
      };
      await this.store.insert(TABLE_NAME, bucket, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`TranslationCacheStore put failed: code=${bizErr.code}`);
    }
  }

  async getByPrefix(prefix: string): Promise<TranslationCacheEntry[]> {
    if (this.store === null || prefix.length === 0) {
      return [];
    }
    let rs: relationalStore.ResultSet | null = null;
    const out: TranslationCacheEntry[] = [];
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(TABLE_NAME);
      predicates.beginsWith('cache_key', prefix);
      rs = await this.store.query(predicates);
      if (rs.goToFirstRow()) {
        do {
          out.push({
            cacheKey: rs.getString(rs.getColumnIndex('cache_key')),
            targetLang: rs.getString(rs.getColumnIndex('target_lang')),
            translatedText: rs.getString(rs.getColumnIndex('translated_text')),
            providerId: rs.getString(rs.getColumnIndex('provider_id')),
            savedAt: rs.getLong(rs.getColumnIndex('saved_at'))
          });
        } while (rs.goToNextRow());
      }
      return out;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`TranslationCacheStore getByPrefix failed: code=${bizErr.code}`);
      return [];
    } finally {
      if (rs !== null) {
        try {
          rs.close();
        } catch (_err) {
          // Ignore close error
        }
      }
    }
  }

  async count(): Promise<number> {
    if (this.store === null) {
      return 0;
    }
    let rs: relationalStore.ResultSet | null = null;
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(TABLE_NAME);
      rs = await this.store.query(predicates, ['cache_key']);
      return rs.rowCount >= 0 ? rs.rowCount : 0;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`TranslationCacheStore count failed: code=${bizErr.code}`);
      return 0;
    } finally {
      if (rs !== null) {
        try {
          rs.close();
        } catch (_err) {
          // Ignore close error
        }
      }
    }
  }

  async clear(): Promise<void> {
    if (this.store === null) {
      return;
    }
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(TABLE_NAME);
      await this.store.delete(predicates);
      SafeLogger.info('TranslationCacheStore cleared');
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`TranslationCacheStore clear failed: code=${bizErr.code}`);
    }
  }
}
