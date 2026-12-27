import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { ReadingHistoryRecord, SafeLogger } from '@pkubbs/common_core';

const STORE_CONFIG: relationalStore.StoreConfig = {
  name: 'pkubbs_reading_history.db',
  securityLevel: relationalStore.SecurityLevel.S1
};

const MAX_HISTORY_ROWS: number = 200;

const SQL_CREATE_HISTORY: string =
  'CREATE TABLE IF NOT EXISTS reading_history (' +
  'detail_path TEXT PRIMARY KEY, ' +
  'title TEXT NOT NULL, ' +
  'board_slug TEXT NOT NULL, ' +
  'board_name TEXT NOT NULL, ' +
  'author TEXT NOT NULL, ' +
  'last_floor INTEGER NOT NULL, ' +
  'total_floors INTEGER NOT NULL, ' +
  'last_read_at INTEGER NOT NULL)';

/**
 * Bounded local reading history store tracking last-read floor per thread.
 */
export class ReadingHistoryStore {
  private store: relationalStore.RdbStore | null = null;

  async init(context: common.Context): Promise<void> {
    if (this.store !== null) {
      return;
    }
    try {
      const appContext: common.ApplicationContext = context.getApplicationContext();
      this.store = await relationalStore.getRdbStore(appContext, STORE_CONFIG);
      await this.store.executeSql(SQL_CREATE_HISTORY);
      SafeLogger.info('ReadingHistoryStore initialized');
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`ReadingHistoryStore init failed: code=${bizErr.code}`);
    }
  }

  async upsert(record: ReadingHistoryRecord): Promise<void> {
    if (this.store === null || record.detailPath.length === 0) {
      return;
    }
    try {
      const delPred: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('reading_history');
      delPred.equalTo('detail_path', record.detailPath);
      await this.store.delete(delPred);

      const bucket: relationalStore.ValuesBucket = {
        'detail_path': record.detailPath,
        'title': record.title,
        'board_slug': record.boardSlug,
        'board_name': record.boardName,
        'author': record.author,
        'last_floor': Math.max(1, record.lastFloor),
        'total_floors': Math.max(0, record.totalFloors),
        'last_read_at': record.lastReadAt > 0 ? record.lastReadAt : Date.now()
      };
      await this.store.insert('reading_history', bucket);
      await this.pruneIfNeeded();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`ReadingHistoryStore upsert failed: code=${bizErr.code}`);
    }
  }

  async updateProgress(detailPath: string, lastFloor: number, totalFloors: number): Promise<void> {
    if (this.store === null || detailPath.length === 0 || lastFloor < 1) {
      return;
    }
    try {
      const pred: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('reading_history');
      pred.equalTo('detail_path', detailPath);
      const bucket: relationalStore.ValuesBucket = {
        'last_floor': Math.max(1, lastFloor),
        'total_floors': Math.max(0, totalFloors),
        'last_read_at': Date.now()
      };
      await this.store.update(bucket, pred);
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`ReadingHistoryStore updateProgress failed: code=${bizErr.code}`);
    }
  }

  async get(detailPath: string): Promise<ReadingHistoryRecord | null> {
    if (this.store === null || detailPath.length === 0) {
      return null;
    }
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('reading_history');
      predicates.equalTo('detail_path', detailPath);
      resultSet = await this.store.query(
        predicates,
        ['detail_path', 'title', 'board_slug', 'board_name', 'author', 'last_floor', 'total_floors', 'last_read_at']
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
        lastFloor: resultSet.getLong(resultSet.getColumnIndex('last_floor')),
        totalFloors: resultSet.getLong(resultSet.getColumnIndex('total_floors')),
        lastReadAt: resultSet.getLong(resultSet.getColumnIndex('last_read_at'))
      };
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`ReadingHistoryStore get failed: code=${bizErr.code}`);
      return null;
    } finally {
      if (resultSet !== null) {
        resultSet.close();
      }
    }
  }

  async listRecent(limit: number = MAX_HISTORY_ROWS): Promise<ReadingHistoryRecord[]> {
    if (this.store === null) {
      return [];
    }
    const maxRows: number = limit > 0 ? Math.floor(limit) : MAX_HISTORY_ROWS;
    let resultSet: relationalStore.ResultSet | null = null;
    const out: ReadingHistoryRecord[] = [];
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('reading_history');
      predicates.orderByDesc('last_read_at');
      resultSet = await this.store.query(
        predicates,
        ['detail_path', 'title', 'board_slug', 'board_name', 'author', 'last_floor', 'total_floors', 'last_read_at']
      );
      while (out.length < maxRows && resultSet.goToNextRow()) {
        out.push({
          detailPath: resultSet.getString(resultSet.getColumnIndex('detail_path')),
          title: resultSet.getString(resultSet.getColumnIndex('title')),
          boardSlug: resultSet.getString(resultSet.getColumnIndex('board_slug')),
          boardName: resultSet.getString(resultSet.getColumnIndex('board_name')),
          author: resultSet.getString(resultSet.getColumnIndex('author')),
          lastFloor: resultSet.getLong(resultSet.getColumnIndex('last_floor')),
          totalFloors: resultSet.getLong(resultSet.getColumnIndex('total_floors')),
          lastReadAt: resultSet.getLong(resultSet.getColumnIndex('last_read_at'))
        });
      }
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`ReadingHistoryStore listRecent failed: code=${bizErr.code}`);
    } finally {
      if (resultSet !== null) {
        resultSet.close();
      }
    }
    return out;
  }

  async remove(detailPath: string): Promise<void> {
    if (this.store === null || detailPath.length === 0) {
      return;
    }
    try {
      const delPred: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('reading_history');
      delPred.equalTo('detail_path', detailPath);
      await this.store.delete(delPred);
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`ReadingHistoryStore remove failed: code=${bizErr.code}`);
    }
  }

  async clearAll(): Promise<void> {
    if (this.store === null) {
      return;
    }
    try {
      await this.store.executeSql('DELETE FROM reading_history');
      SafeLogger.info('ReadingHistoryStore cleared');
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`ReadingHistoryStore clearAll failed: code=${bizErr.code}`);
    }
  }

  private async pruneIfNeeded(): Promise<void> {
    if (this.store === null) {
      return;
    }
    let resultSet: relationalStore.ResultSet | null = null;
    const keysToDelete: string[] = [];
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('reading_history');
      predicates.orderByDesc('last_read_at');
      resultSet = await this.store.query(predicates, ['detail_path']);
      let idx: number = 0;
      while (resultSet.goToNextRow()) {
        if (idx >= MAX_HISTORY_ROWS) {
          keysToDelete.push(resultSet.getString(resultSet.getColumnIndex('detail_path')));
        }
        idx++;
      }
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`ReadingHistoryStore prune scan failed: code=${bizErr.code}`);
    } finally {
      if (resultSet !== null) {
        resultSet.close();
      }
    }
    for (let i = 0; i < keysToDelete.length; i++) {
      await this.remove(keysToDelete[i]);
    }
  }
}
