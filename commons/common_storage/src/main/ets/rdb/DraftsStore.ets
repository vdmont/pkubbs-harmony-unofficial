import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { ComposeDraftRecord, SafeLogger } from '@pkubbs/common_core';

const DB_NAME: string = 'pkubbs_drafts.db';
const TABLE_DRAFTS: string = 'compose_drafts';

const SQL_CREATE_DRAFTS: string =
  `CREATE TABLE IF NOT EXISTS ${TABLE_DRAFTS} (` +
  `draft_key TEXT PRIMARY KEY, ` +
  `title TEXT NOT NULL, ` +
  `body TEXT NOT NULL, ` +
  `submission_key TEXT NOT NULL, ` +
  `notify_replies INTEGER NOT NULL, ` +
  `anonymous INTEGER NOT NULL, ` +
  `no_reply INTEGER NOT NULL, ` +
  `updated_at INTEGER NOT NULL` +
  `)`;

/**
 * Local ArkData RDB store for compose/reply drafts.
 * Stores unsent drafts locally so session expiry or accidental back navigation never loses text.
 */
export class DraftsStore {
  private store: relationalStore.RdbStore | null = null;

  async init(context: common.Context): Promise<void> {
    if (this.store !== null) {
      return;
    }
    try {
      const appContext: common.ApplicationContext = context.getApplicationContext();
      const config: relationalStore.StoreConfig = {
        name: DB_NAME,
        securityLevel: relationalStore.SecurityLevel.S1
      };
      const db: relationalStore.RdbStore = await relationalStore.getRdbStore(appContext, config);
      await db.executeSql(SQL_CREATE_DRAFTS);
      this.store = db;
      SafeLogger.info('DraftsStore initialized');
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`DraftsStore init failed: code=${bizErr.code}`);
    }
  }

  async getDraft(draftKey: string): Promise<ComposeDraftRecord | null> {
    if (this.store === null || draftKey.length === 0) {
      return null;
    }
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(TABLE_DRAFTS);
      predicates.equalTo('draft_key', draftKey);
      resultSet = await this.store.query(predicates, [
        'draft_key', 'title', 'body', 'submission_key',
        'notify_replies', 'anonymous', 'no_reply', 'updated_at'
      ]);
      if (resultSet.goToFirstRow()) {
        return {
          draftKey: resultSet.getString(resultSet.getColumnIndex('draft_key')),
          title: resultSet.getString(resultSet.getColumnIndex('title')),
          body: resultSet.getString(resultSet.getColumnIndex('body')),
          submissionKey: resultSet.getString(resultSet.getColumnIndex('submission_key')),
          notifyReplies: resultSet.getLong(resultSet.getColumnIndex('notify_replies')) === 1,
          anonymous: resultSet.getLong(resultSet.getColumnIndex('anonymous')) === 1,
          noReply: resultSet.getLong(resultSet.getColumnIndex('no_reply')) === 1,
          updatedAt: resultSet.getLong(resultSet.getColumnIndex('updated_at'))
        };
      }
      return null;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`DraftsStore getDraft failed: code=${bizErr.code}`);
      return null;
    } finally {
      if (resultSet !== null) {
        try {
          resultSet.close();
        } catch (_err) {
          // Ignore close errors
        }
      }
    }
  }

  async saveDraft(record: ComposeDraftRecord): Promise<void> {
    if (this.store === null || record.draftKey.length === 0) {
      return;
    }
    try {
      const bucket: relationalStore.ValuesBucket = {
        draft_key: record.draftKey,
        title: record.title,
        body: record.body,
        submission_key: record.submissionKey,
        notify_replies: record.notifyReplies ? 1 : 0,
        anonymous: record.anonymous ? 1 : 0,
        no_reply: record.noReply ? 1 : 0,
        updated_at: record.updatedAt
      };
      await this.store.insert(TABLE_DRAFTS, bucket, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`DraftsStore saveDraft failed: code=${bizErr.code}`);
    }
  }

  async deleteDraft(draftKey: string): Promise<void> {
    if (this.store === null || draftKey.length === 0) {
      return;
    }
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(TABLE_DRAFTS);
      predicates.equalTo('draft_key', draftKey);
      await this.store.delete(predicates);
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`DraftsStore deleteDraft failed: code=${bizErr.code}`);
    }
  }

  async clearAll(): Promise<void> {
    if (this.store === null) {
      return;
    }
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(TABLE_DRAFTS);
      await this.store.delete(predicates);
      SafeLogger.info('DraftsStore cleared');
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`DraftsStore clearAll failed: code=${bizErr.code}`);
    }
  }
}
