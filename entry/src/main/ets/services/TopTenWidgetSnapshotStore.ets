import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import { formBindingData, formProvider } from '@kit.FormKit';
import { SafeLogger } from '@pkubbs/common_core';

export interface WidgetThreadItem {
  rank: number;
  title: string;
  boardName: string;
  detailPath: string;
}

export interface TopTenWidgetSnapshot {
  updatedAtText: string;
  items: WidgetThreadItem[];
}

export interface RegisteredFormEntry {
  formId: string;
  maxItems: number;
}

const SNAPSHOT_FILE_NAME: string = 'widget_topten_snapshot.json';
const FORM_IDS_FILE_NAME: string = 'widget_form_ids.json';
const MAX_SNAPSHOT_ITEMS: number = 6;

function readTextFile(path: string): string {
  let file: fileIo.File | null = null;
  try {
    if (!fileIo.accessSync(path)) {
      return '';
    }
    const stat: fileIo.Stat = fileIo.statSync(path);
    if (stat.size <= 0) {
      return '';
    }
    file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
    const readLen: number = fileIo.readSync(file.fd, buffer);
    if (readLen <= 0) {
      return '';
    }
    const view: Uint8Array = new Uint8Array(buffer, 0, readLen);
    let out: string = '';
    // Decode UTF-8 cleanly without relying on TextDecoder availability in minimal FormExtension sandboxes
    let i: number = 0;
    while (i < view.length) {
      const b0: number = view[i];
      if (b0 < 0x80) {
        out += String.fromCharCode(b0);
        i += 1;
      } else if ((b0 & 0xe0) === 0xc0 && i + 1 < view.length) {
        const cp: number = ((b0 & 0x1f) << 6) | (view[i + 1] & 0x3f);
        out += String.fromCharCode(cp);
        i += 2;
      } else if ((b0 & 0xf0) === 0xe0 && i + 2 < view.length) {
        const cp: number = ((b0 & 0x0f) << 12) | ((view[i + 1] & 0x3f) << 6) | (view[i + 2] & 0x3f);
        out += String.fromCharCode(cp);
        i += 3;
      } else if ((b0 & 0xf8) === 0xf0 && i + 3 < view.length) {
        const cp: number = ((b0 & 0x07) << 18) | ((view[i + 1] & 0x3f) << 12) | ((view[i + 2] & 0x3f) << 6) | (view[i + 3] & 0x3f);
        const adj: number = cp - 0x10000;
        out += String.fromCharCode(0xd800 + (adj >> 10), 0xdc00 + (adj & 0x3ff));
        i += 4;
      } else {
        i += 1;
      }
    }
    return out;
  } catch (_err) {
    return '';
  } finally {
    if (file !== null) {
      try {
        fileIo.closeSync(file);
      } catch (_closeErr) {
        // Ignore close error
      }
    }
  }
}

function encodeUtf8(str: string): ArrayBuffer {
  const bytes: number[] = [];
  for (let i = 0; i < str.length; i++) {
    let cp: number = str.charCodeAt(i);
    if (cp >= 0xd800 && cp <= 0xdbff && i + 1 < str.length) {
      const low: number = str.charCodeAt(i + 1);
      if (low >= 0xdc00 && low <= 0xdfff) {
        cp = 0x10000 + (((cp - 0xd800) << 10) | (low - 0xdc00));
        i += 1;
      }
    }
    if (cp < 0x80) {
      bytes.push(cp);
    } else if (cp < 0x800) {
      bytes.push(0xc0 | (cp >> 6), 0x80 | (cp & 0x3f));
    } else if (cp < 0x10000) {
      bytes.push(0xe0 | (cp >> 12), 0x80 | ((cp >> 6) & 0x3f), 0x80 | (cp & 0x3f));
    } else {
      bytes.push(
        0xf0 | (cp >> 18),
        0x80 | ((cp >> 12) & 0x3f),
        0x80 | ((cp >> 6) & 0x3f),
        0x80 | (cp & 0x3f)
      );
    }
  }
  const out: Uint8Array = new Uint8Array(bytes.length);
  for (let j = 0; j < bytes.length; j++) {
    out[j] = bytes[j];
  }
  return out.buffer;
}

function writeTextFile(path: string, content: string): void {
  let file: fileIo.File | null = null;
  try {
    file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
    const data: ArrayBuffer = encodeUtf8(content);
    fileIo.writeSync(file.fd, data);
  } catch (err) {
    const bizErr = err as BusinessError;
    SafeLogger.warn(`Widget snapshot write failed: code=${bizErr.code}`);
  } finally {
    if (file !== null) {
      try {
        fileIo.closeSync(file);
      } catch (_closeErr) {
        // Ignore close error
      }
    }
  }
}

/**
 * Shared non-sensitive snapshot store bridging EntryAbility and EntryFormAbility.
 * Never persists cookies, tokens, UIDs, or private post/mail text.
 */
export class TopTenWidgetSnapshotStore {
  private static snapshotPath(context: common.Context): string {
    return `${context.getApplicationContext().filesDir}/${SNAPSHOT_FILE_NAME}`;
  }

  private static formIdsPath(context: common.Context): string {
    return `${context.getApplicationContext().filesDir}/${FORM_IDS_FILE_NAME}`;
  }

  static formatClockHHmm(ts: number): string {
    const d: Date = new Date(ts);
    const hh: string = d.getHours().toString().padStart(2, '0');
    const mm: string = d.getMinutes().toString().padStart(2, '0');
    return `${hh}:${mm}`;
  }

  static buildBindingPayload(snapshot: TopTenWidgetSnapshot | null, maxItems: number): Record<string, Object> {
    const cap: number = maxItems >= 6 ? 6 : 3;
    const items: WidgetThreadItem[] = snapshot !== null ? snapshot.items.slice(0, cap) : [];
    const payload: Record<string, Object> = {};
    payload['hasData'] = items.length > 0;
    payload['updatedAtText'] = snapshot !== null ? snapshot.updatedAtText : '';
    payload['maxItems'] = cap;
    payload['itemCount'] = items.length;
    for (let i = 0; i < MAX_SNAPSHOT_ITEMS; i++) {
      const it: WidgetThreadItem | null = i < items.length ? items[i] : null;
      payload[`t${i}Title`] = it !== null ? it.title : '';
      payload[`t${i}Board`] = it !== null ? it.boardName : '';
      payload[`t${i}Path`] = it !== null ? it.detailPath : '';
    }
    return payload;
  }

  private static readRegisteredForms(context: common.Context): RegisteredFormEntry[] {
    const raw: string = readTextFile(TopTenWidgetSnapshotStore.formIdsPath(context));
    if (raw.length === 0) {
      return [];
    }
    try {
      const parsed = JSON.parse(raw) as RegisteredFormEntry[];
      return Array.isArray(parsed) ? parsed : [];
    } catch (_err) {
      return [];
    }
  }

  private static writeRegisteredForms(context: common.Context, entries: RegisteredFormEntry[]): void {
    writeTextFile(TopTenWidgetSnapshotStore.formIdsPath(context), JSON.stringify(entries));
  }

  static registerForm(context: common.Context, formId: string, maxItems: number): void {
    if (formId.length === 0) {
      return;
    }
    const existing: RegisteredFormEntry[] = TopTenWidgetSnapshotStore.readRegisteredForms(context);
    const next: RegisteredFormEntry[] = [];
    for (let i = 0; i < existing.length; i++) {
      if (existing[i].formId !== formId) {
        next.push(existing[i]);
      }
    }
    next.push({ formId: formId, maxItems: maxItems >= 6 ? 6 : 3 });
    TopTenWidgetSnapshotStore.writeRegisteredForms(context, next);
  }

  static unregisterForm(context: common.Context, formId: string): void {
    if (formId.length === 0) {
      return;
    }
    const existing: RegisteredFormEntry[] = TopTenWidgetSnapshotStore.readRegisteredForms(context);
    const next: RegisteredFormEntry[] = [];
    for (let i = 0; i < existing.length; i++) {
      if (existing[i].formId !== formId) {
        next.push(existing[i]);
      }
    }
    TopTenWidgetSnapshotStore.writeRegisteredForms(context, next);
  }

  static getMaxItemsForForm(context: common.Context, formId: string): number {
    const existing: RegisteredFormEntry[] = TopTenWidgetSnapshotStore.readRegisteredForms(context);
    for (let i = 0; i < existing.length; i++) {
      if (existing[i].formId === formId) {
        return existing[i].maxItems >= 6 ? 6 : 3;
      }
    }
    return 3;
  }

  static readSnapshot(context: common.Context): TopTenWidgetSnapshot | null {
    const raw: string = readTextFile(TopTenWidgetSnapshotStore.snapshotPath(context));
    if (raw.length === 0) {
      return null;
    }
    try {
      const parsed = JSON.parse(raw) as TopTenWidgetSnapshot;
      if (parsed !== null && Array.isArray(parsed.items)) {
        return parsed;
      }
      return null;
    } catch (_err) {
      return null;
    }
  }

  private static async pushToAllForms(context: common.Context, snapshot: TopTenWidgetSnapshot | null): Promise<void> {
    const entries: RegisteredFormEntry[] = TopTenWidgetSnapshotStore.readRegisteredForms(context);
    if (entries.length === 0) {
      return;
    }
    const staleIds: Set<string> = new Set<string>();
    for (let i = 0; i < entries.length; i++) {
      const entry: RegisteredFormEntry = entries[i];
      try {
        const data: formBindingData.FormBindingData = formBindingData.createFormBindingData(
          TopTenWidgetSnapshotStore.buildBindingPayload(snapshot, entry.maxItems)
        );
        await formProvider.updateForm(entry.formId, data);
      } catch (err) {
        const bizErr = err as BusinessError;
        if (bizErr.code === 16501001) {
          staleIds.add(entry.formId);
        } else {
          SafeLogger.warn(`Widget updateForm skipped: code=${bizErr.code}`);
        }
      }
    }
    if (staleIds.size > 0) {
      const kept: RegisteredFormEntry[] = [];
      for (let i = 0; i < entries.length; i++) {
        if (!staleIds.has(entries[i].formId)) {
          kept.push(entries[i]);
        }
      }
      TopTenWidgetSnapshotStore.writeRegisteredForms(context, kept);
    }
  }

  static async saveSnapshotAndNotify(context: common.Context, items: WidgetThreadItem[]): Promise<void> {
    const limited: WidgetThreadItem[] = items.slice(0, MAX_SNAPSHOT_ITEMS);
    const snapshot: TopTenWidgetSnapshot = {
      updatedAtText: TopTenWidgetSnapshotStore.formatClockHHmm(Date.now()),
      items: limited
    };
    writeTextFile(TopTenWidgetSnapshotStore.snapshotPath(context), JSON.stringify(snapshot));
    await TopTenWidgetSnapshotStore.pushToAllForms(context, snapshot);
  }

  static async clearAndNotify(context: common.Context): Promise<void> {
    const path: string = TopTenWidgetSnapshotStore.snapshotPath(context);
    try {
      if (fileIo.accessSync(path)) {
        fileIo.unlinkSync(path);
      }
    } catch (_err) {
      // Best-effort snapshot wipe
    }
    await TopTenWidgetSnapshotStore.pushToAllForms(context, null);
  }
}
