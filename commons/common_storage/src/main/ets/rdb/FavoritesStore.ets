import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { FavoriteBoardRecord, FavoriteThreadRecord, SafeLogger } from '@pkubbs/common_core';

const STORE_CONFIG: relationalStore.StoreConfig = {
  name: 'pkubbs_favorites.db',
  securityLevel: relationalStore.SecurityLevel.S1
};

const SQL_CREATE_BOARDS: string =
  'CREATE TABLE IF NOT EXISTS favorite_boards (' +
  'slug TEXT PRIMARY KEY, ' +
  'name TEXT NOT NULL, ' +
  'zone_name TEXT NOT NULL, ' +
  'saved_at INTEGER NOT NULL)';

const SQL_CREATE_THREADS: string =
  'CREATE TABLE IF NOT EXISTS favorite_threads (' +
  'detail_path TEXT PRIMARY KEY, ' +
  'title TEXT NOT NULL, ' +
  'board_slug TEXT NOT NULL, ' +
  'board_name TEXT NOT NULL, ' +
  'author TEXT NOT NULL, ' +
  'saved_at INTEGER NOT NULL)';

export class FavoritesStore {
  private store: relationalStore.RdbStore | null = null;

  async init(context: common.Context): Promise<void> {
    if (this.store !== null) {
      return;
    }
    try {
      const appContext: common.ApplicationContext = context.getApplicationContext();
      this.store = await relationalStore.getRdbStore(appContext, STORE_CONFIG);
      await this.store.executeSql(SQL_CREATE_BOARDS);
      await this.store.executeSql(SQL_CREATE_THREADS);
      SafeLogger.info('FavoritesStore initialized');
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`FavoritesStore init failed: code=${bizErr.code}`);
    }
  }

  async listBoards(): Promise<FavoriteBoardRecord[]> {
    if (this.store === null) {
      return [];
    }
    let resultSet: relationalStore.ResultSet | null = null;
    const out: FavoriteBoardRecord[] = [];
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('favorite_boards');
      predicates.orderByDesc('saved_at');
      resultSet = await this.store.query(predicates, ['slug', 'name', 'zone_name', 'saved_at']);
      while (resultSet.goToNextRow()) {
        out.push({
          slug: resultSet.getString(resultSet.getColumnIndex('slug')),
          name: resultSet.getString(resultSet.getColumnIndex('name')),
          zoneName: resultSet.getString(resultSet.getColumnIndex('zone_name')),
          savedAt: resultSet.getLong(resultSet.getColumnIndex('saved_at'))
        });
      }
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`FavoritesStore listBoards failed: code=${bizErr.code}`);
    } finally {
      if (resultSet !== null) {
        resultSet.close();
      }
    }
    return out;
  }

  async isBoardFavorited(slug: string): Promise<boolean> {
    if (this.store === null || slug.length === 0) {
      return false;
    }
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('favorite_boards');
      predicates.equalTo('slug', slug);
      resultSet = await this.store.query(predicates, ['slug']);
      return resultSet.rowCount > 0;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`FavoritesStore isBoardFavorited failed: code=${bizErr.code}`);
      return false;
    } finally {
      if (resultSet !== null) {
        resultSet.close();
      }
    }
  }

  async toggleBoard(record: FavoriteBoardRecord): Promise<boolean> {
    if (this.store === null || record.slug.length === 0) {
      return false;
    }
    const exists: boolean = await this.isBoardFavorited(record.slug);
    if (exists) {
      await this.removeBoard(record.slug);
      return false;
    }
    try {
      const bucket: relationalStore.ValuesBucket = {
        'slug': record.slug,
        'name': record.name,
        'zone_name': record.zoneName,
        'saved_at': record.savedAt > 0 ? record.savedAt : Date.now()
      };
      await this.store.insert('favorite_boards', bucket);
      return true;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`FavoritesStore insert board failed: code=${bizErr.code}`);
      return false;
    }
  }

  async removeBoard(slug: string): Promise<void> {
    if (this.store === null || slug.length === 0) {
      return;
    }
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('favorite_boards');
      predicates.equalTo('slug', slug);
      await this.store.delete(predicates);
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`FavoritesStore removeBoard failed: code=${bizErr.code}`);
    }
  }

  async listThreads(): Promise<FavoriteThreadRecord[]> {
    if (this.store === null) {
      return [];
    }
    let resultSet: relationalStore.ResultSet | null = null;
    const out: FavoriteThreadRecord[] = [];
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('favorite_threads');
      predicates.orderByDesc('saved_at');
      resultSet = await this.store.query(
        predicates,
        ['detail_path', 'title', 'board_slug', 'board_name', 'author', 'saved_at']
      );
      while (resultSet.goToNextRow()) {
        out.push({
          detailPath: resultSet.getString(resultSet.getColumnIndex('detail_path')),
          title: resultSet.getString(resultSet.getColumnIndex('title')),
          boardSlug: resultSet.getString(resultSet.getColumnIndex('board_slug')),
          boardName: resultSet.getString(resultSet.getColumnIndex('board_name')),
          author: resultSet.getString(resultSet.getColumnIndex('author')),
          savedAt: resultSet.getLong(resultSet.getColumnIndex('saved_at'))
        });
      }
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`FavoritesStore listThreads failed: code=${bizErr.code}`);
    } finally {
      if (resultSet !== null) {
        resultSet.close();
      }
    }
    return out;
  }

  async isThreadFavorited(detailPath: string): Promise<boolean> {
    if (this.store === null || detailPath.length === 0) {
      return false;
    }
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('favorite_threads');
      predicates.equalTo('detail_path', detailPath);
      resultSet = await this.store.query(predicates, ['detail_path']);
      return resultSet.rowCount > 0;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`FavoritesStore isThreadFavorited failed: code=${bizErr.code}`);
      return false;
    } finally {
      if (resultSet !== null) {
        resultSet.close();
      }
    }
  }

  async toggleThread(record: FavoriteThreadRecord): Promise<boolean> {
    if (this.store === null || record.detailPath.length === 0) {
      return false;
    }
    const exists: boolean = await this.isThreadFavorited(record.detailPath);
    if (exists) {
      await this.removeThread(record.detailPath);
      return false;
    }
    try {
      const bucket: relationalStore.ValuesBucket = {
        'detail_path': record.detailPath,
        'title': record.title,
        'board_slug': record.boardSlug,
        'board_name': record.boardName,
        'author': record.author,
        'saved_at': record.savedAt > 0 ? record.savedAt : Date.now()
      };
      await this.store.insert('favorite_threads', bucket);
      return true;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`FavoritesStore insert thread failed: code=${bizErr.code}`);
      return false;
    }
  }

  async removeThread(detailPath: string): Promise<void> {
    if (this.store === null || detailPath.length === 0) {
      return;
    }
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('favorite_threads');
      predicates.equalTo('detail_path', detailPath);
      await this.store.delete(predicates);
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`FavoritesStore removeThread failed: code=${bizErr.code}`);
    }
  }
}
