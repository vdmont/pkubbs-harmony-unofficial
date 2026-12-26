export type NuxtValueKind = 'null' | 'string' | 'number' | 'boolean' | 'array' | 'object';

const NUXT_DATA_SCRIPT_REGEX: RegExp = /<script\b[^>]*\bid\s*=\s*["']__NUXT_DATA__["'][^>]*>([\s\S]*?)<\/script>/i;
const MAX_DECODE_DEPTH: number = 14;
const MAX_BFS_DEPTH: number = 8;

/**
 * Strongly-typed wrapper over decoded Nuxt 3 devalue payloads (100% ArkTS strict safe).
 */
export class NuxtValue {
  readonly kind: NuxtValueKind;
  private readonly strVal: string;
  private readonly numVal: number;
  private readonly boolVal: boolean;
  private readonly arrVal: NuxtValue[];
  private readonly mapVal: Map<string, NuxtValue>;

  private constructor(
    kind: NuxtValueKind,
    strVal: string,
    numVal: number,
    boolVal: boolean,
    arrVal: NuxtValue[],
    mapVal: Map<string, NuxtValue>
  ) {
    this.kind = kind;
    this.strVal = strVal;
    this.numVal = numVal;
    this.boolVal = boolVal;
    this.arrVal = arrVal;
    this.mapVal = mapVal;
  }

  static nullValue(): NuxtValue {
    return new NuxtValue('null', '', 0, false, [], new Map<string, NuxtValue>());
  }

  static fromString(v: string): NuxtValue {
    return new NuxtValue('string', v, 0, false, [], new Map<string, NuxtValue>());
  }

  static fromNumber(v: number): NuxtValue {
    return new NuxtValue('number', '', v, false, [], new Map<string, NuxtValue>());
  }

  static fromBoolean(v: boolean): NuxtValue {
    return new NuxtValue('boolean', '', 0, v, [], new Map<string, NuxtValue>());
  }

  static fromArray(v: NuxtValue[]): NuxtValue {
    return new NuxtValue('array', '', 0, false, v, new Map<string, NuxtValue>());
  }

  static fromMap(v: Map<string, NuxtValue>): NuxtValue {
    return new NuxtValue('object', '', 0, false, [], v);
  }

  isNull(): boolean {
    return this.kind === 'null';
  }

  asString(): string {
    if (this.kind === 'string') {
      return this.strVal;
    }
    if (this.kind === 'number') {
      return String(this.numVal);
    }
    if (this.kind === 'boolean') {
      return this.boolVal ? 'true' : 'false';
    }
    return '';
  }

  asNumber(fallback: number = 0): number {
    if (this.kind === 'number') {
      return this.numVal;
    }
    if (this.kind === 'string') {
      const parsed: number = Number(this.strVal);
      if (!isNaN(parsed)) {
        return parsed;
      }
    }
    return fallback;
  }

  asBoolean(fallback: boolean = false): boolean {
    if (this.kind === 'boolean') {
      return this.boolVal;
    }
    if (this.kind === 'number') {
      return this.numVal !== 0;
    }
    if (this.kind === 'string') {
      const lower: string = this.strVal.toLowerCase();
      if (lower === 'true' || lower === '1') {
        return true;
      }
      if (lower === 'false' || lower === '0') {
        return false;
      }
    }
    return fallback;
  }

  asArray(): NuxtValue[] {
    if (this.kind === 'array') {
      return this.arrVal;
    }
    return [];
  }

  get(key: string): NuxtValue | null {
    if (this.kind !== 'object') {
      return null;
    }
    const found: NuxtValue | undefined = this.mapVal.get(key);
    return found !== undefined ? found : null;
  }

  keys(): string[] {
    const out: string[] = [];
    if (this.kind !== 'object') {
      return out;
    }
    this.mapVal.forEach((_v: NuxtValue, k: string) => {
      out.push(k);
    });
    return out;
  }
}

class DevalueDecoder {
  private readonly raw: Object[];
  private readonly cache: Map<number, NuxtValue> = new Map<number, NuxtValue>();
  private readonly visiting: Set<number> = new Set<number>();

  constructor(raw: Object[]) {
    this.raw = raw;
  }

  decodeIndex(idx: number, depth: number): NuxtValue {
    if (idx < 0 || idx >= this.raw.length || depth > MAX_DECODE_DEPTH) {
      return NuxtValue.nullValue();
    }
    const cached: NuxtValue | undefined = this.cache.get(idx);
    if (cached !== undefined) {
      return cached;
    }
    if (this.visiting.has(idx)) {
      return NuxtValue.nullValue();
    }
    this.visiting.add(idx);
    const decoded: NuxtValue = this.decodeAny(this.raw[idx], depth);
    this.visiting.delete(idx);
    this.cache.set(idx, decoded);
    return decoded;
  }

  private decodeRefOrValue(item: Object | string | number | boolean | null | undefined, depth: number): NuxtValue {
    if (item === null || item === undefined) {
      return NuxtValue.nullValue();
    }
    if (typeof item === 'number') {
      if (Number.isInteger(item) && item >= 0 && item < this.raw.length) {
        return this.decodeIndex(item, depth + 1);
      }
      if (item === -1 || item === -2 || item === -3 || item === -4 || item === -5) {
        return NuxtValue.nullValue();
      }
      return NuxtValue.fromNumber(item);
    }
    return this.decodeAny(item, depth + 1);
  }

  private decodeAny(val: Object | string | number | boolean | null | undefined, depth: number): NuxtValue {
    if (val === null || val === undefined || depth > MAX_DECODE_DEPTH) {
      return NuxtValue.nullValue();
    }
    if (typeof val === 'string') {
      return NuxtValue.fromString(val);
    }
    if (typeof val === 'number') {
      return NuxtValue.fromNumber(val);
    }
    if (typeof val === 'boolean') {
      return NuxtValue.fromBoolean(val);
    }
    if (Array.isArray(val)) {
      const arr = val as Array<Object | string | number | boolean | null | undefined>;
      if (arr.length >= 2 && typeof arr[0] === 'string') {
        const tag: string = arr[0] as string;
        if (tag === 'ShallowReactive' || tag === 'Reactive' || tag === 'Ref' || tag === 'ShallowRef') {
          return this.decodeRefOrValue(arr[1], depth + 1);
        }
        if (tag === 'Date' && typeof arr[1] === 'string') {
          return NuxtValue.fromString(arr[1] as string);
        }
        if (tag === 'Null' || tag === 'Undefined' || tag === 'EmptyRef' || tag === 'EmptyShallowRef') {
          return NuxtValue.nullValue();
        }
        if (tag === 'Set') {
          const items: NuxtValue[] = [];
          for (let i = 1; i < arr.length; i++) {
            items.push(this.decodeRefOrValue(arr[i], depth + 1));
          }
          return NuxtValue.fromArray(items);
        }
        if (tag === 'Map') {
          const mapOut: Map<string, NuxtValue> = new Map<string, NuxtValue>();
          for (let i = 1; i + 1 < arr.length; i += 2) {
            const kVal: NuxtValue = this.decodeRefOrValue(arr[i], depth + 1);
            const vVal: NuxtValue = this.decodeRefOrValue(arr[i + 1], depth + 1);
            const kStr: string = kVal.asString();
            if (kStr.length > 0) {
              mapOut.set(kStr, vVal);
            }
          }
          return NuxtValue.fromMap(mapOut);
        }
      }
      const listOut: NuxtValue[] = [];
      for (let i = 0; i < arr.length; i++) {
        listOut.push(this.decodeRefOrValue(arr[i], depth + 1));
      }
      return NuxtValue.fromArray(listOut);
    }

    const mapOut: Map<string, NuxtValue> = new Map<string, NuxtValue>();
    const entries: Array<[string, Object | string | number | boolean | null | undefined]> =
      Object.entries(val as object);
    for (let i = 0; i < entries.length; i++) {
      const entry = entries[i];
      const key: string = entry[0];
      const rawChild = entry[1];
      mapOut.set(key, this.decodeRefOrValue(rawChild, depth + 1));
    }
    return NuxtValue.fromMap(mapOut);
  }
}

interface BfsNode {
  val: NuxtValue;
  depth: number;
}

export class NuxtDevalueParser {
  static extractNuxtDataRawJson(html: string): string {
    const match: RegExpExecArray | null = NUXT_DATA_SCRIPT_REGEX.exec(html);
    if (match === null) {
      return '';
    }
    return match[1].trim();
  }

  static parseNuxtData(html: string): NuxtValue {
    const rawJson: string = NuxtDevalueParser.extractNuxtDataRawJson(html);
    if (rawJson.length === 0) {
      return NuxtValue.nullValue();
    }
    try {
      const parsed: Object = JSON.parse(rawJson) as Object;
      if (!Array.isArray(parsed)) {
        return NuxtValue.nullValue();
      }
      const arr = parsed as Object[];
      if (arr.length === 0) {
        return NuxtValue.nullValue();
      }
      const decoder: DevalueDecoder = new DevalueDecoder(arr);
      return decoder.decodeIndex(0, 0);
    } catch (_err) {
      return NuxtValue.nullValue();
    }
  }

  static findFirstObjectProperty(root: NuxtValue, targetKey: string): NuxtValue | null {
    if (root.isNull()) {
      return null;
    }
    const queue: BfsNode[] = [{ val: root, depth: 0 }];
    let head: number = 0;
    while (head < queue.length) {
      const cur: BfsNode = queue[head++];
      if (cur.val.kind === 'object') {
        const direct: NuxtValue | null = cur.val.get(targetKey);
        if (direct !== null && !direct.isNull()) {
          return direct;
        }
        if (cur.depth < MAX_BFS_DEPTH) {
          const ks: string[] = cur.val.keys();
          for (let i = 0; i < ks.length; i++) {
            const child: NuxtValue | null = cur.val.get(ks[i]);
            if (child !== null && (child.kind === 'object' || child.kind === 'array')) {
              queue.push({ val: child, depth: cur.depth + 1 });
            }
          }
        }
      } else if (cur.val.kind === 'array' && cur.depth < MAX_BFS_DEPTH) {
        const items: NuxtValue[] = cur.val.asArray();
        for (let i = 0; i < items.length; i++) {
          const child: NuxtValue = items[i];
          if (child.kind === 'object' || child.kind === 'array') {
            queue.push({ val: child, depth: cur.depth + 1 });
          }
        }
      }
    }
    return null;
  }
}
