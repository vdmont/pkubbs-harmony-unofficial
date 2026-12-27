import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { SafeLogger } from '@pkubbs/common_core';

function fnv1aHashHex(input: string): string {
  let hash: number = 0x811c9dc5;
  for (let i = 0; i < input.length; i++) {
    hash ^= input.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  const hex: string = hash.toString(16);
  let hash2: number = 0x01000193;
  for (let i = input.length - 1; i >= 0; i--) {
    hash2 ^= input.charCodeAt(i);
    hash2 = Math.imul(hash2, 0x811c9dc5) >>> 0;
  }
  return `${hex.padStart(8, '0')}${hash2.toString(16).padStart(8, '0')}`;
}

/**
 * Sandboxed disk store for explicitly saved offline thread images.
 * Uses <filesDir>/offline_media/<hash>.bin with guaranteed fd closing.
 */
export class OfflineMediaStore {
  private mediaDir: string = '';

  async init(context: common.Context): Promise<void> {
    if (this.mediaDir.length > 0) {
      return;
    }
    try {
      const appContext: common.ApplicationContext = context.getApplicationContext();
      const dir: string = `${appContext.filesDir}/offline_media`;
      try {
        if (!fileIo.accessSync(dir)) {
          fileIo.mkdirSync(dir, true);
        }
      } catch (_accErr) {
        fileIo.mkdirSync(dir, true);
      }
      this.mediaDir = dir;
      SafeLogger.info('OfflineMediaStore initialized');
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`OfflineMediaStore init failed: code=${bizErr.code}`);
    }
  }

  private filePathForUrl(url: string): string {
    return `${this.mediaDir}/${fnv1aHashHex(url)}.bin`;
  }

  hasImage(url: string): boolean {
    if (this.mediaDir.length === 0 || url.length === 0) {
      return false;
    }
    try {
      return fileIo.accessSync(this.filePathForUrl(url));
    } catch (_err) {
      return false;
    }
  }

  async saveImageBytes(url: string, bytes: ArrayBuffer): Promise<boolean> {
    if (this.mediaDir.length === 0 || url.length === 0 || bytes.byteLength === 0) {
      return false;
    }
    const targetPath: string = this.filePathForUrl(url);
    let file: fileIo.File | null = null;
    try {
      file = fileIo.openSync(targetPath, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(file.fd, bytes);
      return true;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`OfflineMediaStore saveImageBytes failed: code=${bizErr.code}`);
      return false;
    } finally {
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (_closeErr) {
          // Ignore close failure
        }
      }
    }
  }

  async loadImageBytes(url: string): Promise<ArrayBuffer | null> {
    if (this.mediaDir.length === 0 || url.length === 0) {
      return null;
    }
    const targetPath: string = this.filePathForUrl(url);
    let file: fileIo.File | null = null;
    try {
      if (!fileIo.accessSync(targetPath)) {
        return null;
      }
      const stat: fileIo.Stat = fileIo.statSync(targetPath);
      if (stat.size <= 0) {
        return null;
      }
      file = fileIo.openSync(targetPath, fileIo.OpenMode.READ_ONLY);
      const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
      const readLen: number = fileIo.readSync(file.fd, buffer);
      if (readLen <= 0) {
        return null;
      }
      return readLen === stat.size ? buffer : buffer.slice(0, readLen);
    } catch (_err) {
      return null;
    } finally {
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (_closeErr) {
          // Ignore close failure
        }
      }
    }
  }

  async removeImage(url: string): Promise<void> {
    if (this.mediaDir.length === 0 || url.length === 0) {
      return;
    }
    const targetPath: string = this.filePathForUrl(url);
    try {
      if (fileIo.accessSync(targetPath)) {
        fileIo.unlinkSync(targetPath);
      }
    } catch (_err) {
      // Best-effort cleanup
    }
  }

  async removeImages(urls: string[]): Promise<void> {
    for (let i = 0; i < urls.length; i++) {
      await this.removeImage(urls[i]);
    }
  }

  async clearAll(): Promise<void> {
    if (this.mediaDir.length === 0) {
      return;
    }
    try {
      const files: string[] = fileIo.listFileSync(this.mediaDir);
      for (let i = 0; i < files.length; i++) {
        try {
          fileIo.unlinkSync(`${this.mediaDir}/${files[i]}`);
        } catch (_err) {
          // Continue clearing
        }
      }
      SafeLogger.info('OfflineMediaStore cleared');
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`OfflineMediaStore clearAll failed: code=${bizErr.code}`);
    }
  }
}
