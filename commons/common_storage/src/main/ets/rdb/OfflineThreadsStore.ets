import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { OfflineThreadRecord, SafeLogger } from '@pkubbs/common_core';

const STORE_CONFIG: relationalStore.StoreConfig = {
  name: 'pkubbs_offline_threads.db',
  securityLevel: relationalStore.SecurityLevel.S1
};

const SQL_CREATE_OFFLINE_THREADS: string =
  'CREATE TABLE IF NOT EXISTS offline_threads (' +
  'detail_path TEXT PRIMARY KEY, ' +
  'title TEXT NOT NULL, ' +
  'board_slug TEXT NOT NULL, ' +
  'board_name TEXT NOT NULL, ' +
  'author TEXT NOT NULL, ' +
  'post_count INTEGER NOT NULL, ' +
  'image_count INTEGER NOT NULL, ' +
  'bytes INTEGER NOT NULL, ' +
  'saved_at INTEGER NOT NULL, ' +
  'payload_json TEXT NOT NULL)';

/**
 * Explicit user-triggered offline thread snapshot store.
 * Persists parsed read-only ThreadDetailPage JSON independent of LRU read_cache eviction.
 */
export class OfflineThreadsStore {
  private store: relationalStore.RdbStore | null = null;

  async init(context: common.Context): Promise<void> {
    if (this.store !== null) {
      return;
    }
    try {
      const appContext: common.ApplicationContext = context.getApplicationContext();
      this.store = await relationalStore.getRdbStore(appContext, STORE_CONFIG);
      await this.store.executeSql(SQL_CREATE_OFFLINE_THREADS);
      SafeLogger.info('OfflineThreadsStore initialized');
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`OfflineThreadsStore init failed: code=${bizErr.code}`);
    }
  }

  async saveThread(record: OfflineThreadRecord): Promise<boolean> {
    if (this.store === null || record.detailPath.length === 0 || record.payloadJson.length === 0) {
      return false;
    }
    try {
      const delPred: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('offline_threads');
      delPred.equalTo('detail_path', record.detailPath);
      await this.store.delete(delPred);

      const bucket: relationalStore.ValuesBucket = {
        'detail_path': record.detailPath,
        'title': record.title,
        'board_slug': record.boardSlug,
        'board_name': record.boardName,
        'author': record.author,
        'post_count': record.postCount,
        'image_count': record.imageCount,
        'bytes': record.bytes,
        'saved_at': record.savedAt > 0 ? record.savedAt : Date.now(),
        'payload_json': record.payloadJson
      };
      await this.store.insert('offline_threads', bucket);
      return true;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`OfflineThreadsStore saveThread failed: code=${bizErr.code}`);
      return false;
    }
  }

  async getThread(detailPath: string): Promise<OfflineThreadRecord | null> {
    if (this.store === null || detailPath.length === 0) {
      return null;
    }
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('offline_threads');
      predicates.equalTo('detail_path', detailPath);
      resultSet = await this.store.query(
        predicates,
        ['detail_path', 'title', 'board_slug', 'board_name', 'author', 'post_count', 'image_count', 'bytes', 'saved_at', 'payload_json']
      );
      if (!resultSet.goToFirstRow()) {
        return null;
      }
      return {
        detailPath: resultSet.getString(resultSet.getColumnIndex('detail_path')),
        title: resultSet.getString(resultSet.getColumnIndex('title')),
        boardSlug: resultSet.getString(resultSet.getColumnIndex('board_slug')),
        boardName: resultSet.getString(resultSet.getColumnIndex('board_name')),
        author: resultSet.getString(resultSet.getColumnIndex('author')),
        postCount: resultSet.getLong(resultSet.getColumnIndex('post_count')),
        imageCount: resultSet.getLong(resultSet.getColumnIndex('image_count')),
        bytes: resultSet.getLong(resultSet.getColumnIndex('bytes')),
        savedAt: resultSet.getLong(resultSet.getColumnIndex('saved_at')),
        payloadJson: resultSet.getString(resultSet.getColumnIndex('payload_json'))
      };
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`OfflineThreadsStore getThread failed: code=${bizErr.code}`);
      return null;
    } finally {
      if (resultSet !== null) {
        resultSet.close();
      }
    }
  }

  async isSaved(detailPath: string): Promise<boolean> {
    if (this.store === null || detailPath.length === 0) {
      return false;
    }
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('offline_threads');
      predicates.equalTo('detail_path', detailPath);
      resultSet = await this.store.query(predicates, ['detail_path']);
      return resultSet.rowCount > 0;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`OfflineThreadsStore isSaved failed: code=${bizErr.code}`);
      return false;
    } finally {
      if (resultSet !== null) {
        resultSet.close();
      }
    }
  }

  async listThreads(): Promise<OfflineThreadRecord[]> {
    if (this.store === null) {
      return [];
    }
    let resultSet: relationalStore.ResultSet | null = null;
    const out: OfflineThreadRecord[] = [];
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('offline_threads');
      predicates.orderByDesc('saved_at');
      resultSet = await this.store.query(
        predicates,
        ['detail_path', 'title', 'board_slug', 'board_name', 'author', 'post_count', 'image_count', 'bytes', 'saved_at']
      );
      while (resultSet.goToNextRow()) {
        out.push({
          detailPath: resultSet.getString(resultSet.getColumnIndex('detail_path')),
          title: resultSet.getString(resultSet.getColumnIndex('title')),
          boardSlug: resultSet.getString(resultSet.getColumnIndex('board_slug')),
          boardName: resultSet.getString(resultSet.getColumnIndex('board_name')),
          author: resultSet.getString(resultSet.getColumnIndex('author')),
          postCount: resultSet.getLong(resultSet.getColumnIndex('post_count')),
          imageCount: resultSet.getLong(resultSet.getColumnIndex('image_count')),
          bytes: resultSet.getLong(resultSet.getColumnIndex('bytes')),
          savedAt: resultSet.getLong(resultSet.getColumnIndex('saved_at')),
          payloadJson: ''
        });
      }
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`OfflineThreadsStore listThreads failed: code=${bizErr.code}`);
    } finally {
      if (resultSet !== null) {
        resultSet.close();
      }
    }
    return out;
  }

  async removeThread(detailPath: string): Promise<void> {
    if (this.store === null || detailPath.length === 0) {
      return;
    }
    try {
      const delPred: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('offline_threads');
      delPred.equalTo('detail_path', detailPath);
      await this.store.delete(delPred);
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`OfflineThreadsStore removeThread failed: code=${bizErr.code}`);
    }
  }

  async clearAll(): Promise<void> {
    if (this.store === null) {
      return;
    }
    try {
      await this.store.executeSql('DELETE FROM offline_threads');
      SafeLogger.info('OfflineThreadsStore cleared');
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`OfflineThreadsStore clearAll failed: code=${bizErr.code}`);
    }
  }
}
