import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { SafeLogger } from '@pkubbs/common_core';

const ASSET_NOT_FOUND_CODE: number = 24000002;

/**
 * Hardware-backed secret storage wrapper around `@kit.AssetStoreKit`.
 * Used strictly for user-configured third-party translation API keys.
 * NEVER logs secret values or lengths.
 */
export class AssetSecretStore {
  private encodeUtf8(value: string): Uint8Array {
    const encoder: util.TextEncoder = util.TextEncoder.create('utf-8');
    return encoder.encodeInto(value);
  }

  private decodeUtf8(bytes: Uint8Array): string {
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { fatal: false });
    return decoder.decodeToString(bytes);
  }

  async setSecret(alias: string, secret: string): Promise<boolean> {
    const cleanAlias: string = alias.trim();
    const cleanSecret: string = secret.trim();
    if (cleanAlias.length === 0 || cleanSecret.length === 0) {
      return false;
    }
    try {
      const attr: asset.AssetMap = new Map<asset.Tag, asset.Value>();
      attr.set(asset.Tag.ALIAS, this.encodeUtf8(cleanAlias));
      attr.set(asset.Tag.SECRET, this.encodeUtf8(cleanSecret));
      attr.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
      attr.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
      await asset.add(attr);
      SafeLogger.info(`AssetSecretStore saved key for alias=${cleanAlias}`);
      return true;
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`AssetSecretStore setSecret failed: code=${bizErr.code}`);
      return false;
    }
  }

  async getSecret(alias: string): Promise<string> {
    const cleanAlias: string = alias.trim();
    if (cleanAlias.length === 0) {
      return '';
    }
    try {
      const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
      query.set(asset.Tag.ALIAS, this.encodeUtf8(cleanAlias));
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      const result: Array<asset.AssetMap> = await asset.query(query);
      if (result.length === 0) {
        return '';
      }
      const raw: asset.Value | undefined = result[0].get(asset.Tag.SECRET);
      if (raw instanceof Uint8Array) {
        return this.decodeUtf8(raw);
      }
      return '';
    } catch (err) {
      const bizErr = err as BusinessError;
      if (bizErr.code !== ASSET_NOT_FOUND_CODE) {
        SafeLogger.warn(`AssetSecretStore getSecret warning: code=${bizErr.code}`);
      }
      return '';
    }
  }

  async hasSecret(alias: string): Promise<boolean> {
    const val: string = await this.getSecret(alias);
    return val.length > 0;
  }

  async deleteSecret(alias: string): Promise<void> {
    const cleanAlias: string = alias.trim();
    if (cleanAlias.length === 0) {
      return;
    }
    try {
      const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
      query.set(asset.Tag.ALIAS, this.encodeUtf8(cleanAlias));
      await asset.remove(query);
      SafeLogger.info(`AssetSecretStore deleted key for alias=${cleanAlias}`);
    } catch (err) {
      const bizErr = err as BusinessError;
      if (bizErr.code !== ASSET_NOT_FOUND_CODE) {
        SafeLogger.warn(`AssetSecretStore deleteSecret warning: code=${bizErr.code}`);
      }
    }
  }
}
