import { deviceInfo } from '@kit.BasicServicesKit';

/**
 * Enables live HarmonyOS frosted blur on physical devices (Vulkan)
 * while automatically disabling live blur on Windows/non-Vulkan emulators to avoid GPU artifacts.
 */
export class GlassSurfaceHelper {
  private static cachedSupportsBlur: boolean | null = null;

  static supportsLiveBlur(): boolean {
    if (GlassSurfaceHelper.cachedSupportsBlur !== null) {
      return GlassSurfaceHelper.cachedSupportsBlur;
    }
    const brand: string = (deviceInfo.brand ?? '').toLowerCase();
    const model: string = (deviceInfo.productModel ?? '').toLowerCase();
    const mfr: string = (deviceInfo.manufacture ?? '').toLowerCase();
    const combined: string = `${brand} ${model} ${mfr}`;
    const isEmulator: boolean =
      combined.includes('emulator') ||
      combined.includes('generic') ||
      model === 'default' ||
      brand === 'openharmony';
    GlassSurfaceHelper.cachedSupportsBlur = !isEmulator;
    return GlassSurfaceHelper.cachedSupportsBlur;
  }
}
