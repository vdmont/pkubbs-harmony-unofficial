import { webview } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';
import { AuthState, SafeLogger, SessionStatus } from '@pkubbs/common_core';
import { HostAllowlist, PKU_BBS_ORIGIN } from '../security/HostAllowlist';

/**
 * UI-thread cookie bridge between ArkWeb (WebCookieManager) and RCP (BbsHttpClient).
 * Raw cookie values are held privately in memory and never logged or exposed to UI.
 *
 * IMPORTANT (Verified in Phase 0 M0.2):
 * Visiting /login issues guest PHPSESSID + _Host-bbs_session cookies (count=2).
 * Therefore cookieCount > 0 alone does NOT mean AUTHENTICATED — callers must call
 * markAuthenticated() only after confirming /home does not redirect to /login.
 */
export class SessionCookieManager {
  private rawBbsCookieHeader: string = '';
  private pendingFlushTimer: number = -1;
  private status: SessionStatus = {
    state: AuthState.UNAUTHENTICATED,
    cookieCount: 0,
    cookieNames: [],
    lastCheckedAt: 0
  };

  /**
   * Must be called on the UI thread after WebEngine initialization.
   * Syncs raw cookies and cookie names WITHOUT blindly promoting state to AUTHENTICATED.
   */
  syncFromWebView(origin: string = PKU_BBS_ORIGIN): SessionStatus {
    if (!HostAllowlist.isBbsCookieHost(origin)) {
      SafeLogger.warn('Rejected cookie sync for non-BBS origin');
      return this.getStatus();
    }
    try {
      const raw: string = webview.WebCookieManager.fetchCookieSync(origin);
      const names: string[] = HostAllowlist.extractCookieNames(raw);
      this.rawBbsCookieHeader = raw;
      const nextState: AuthState = names.length === 0 ? AuthState.UNAUTHENTICATED : this.status.state;
      this.status = {
        state: nextState,
        cookieCount: names.length,
        cookieNames: names,
        lastCheckedAt: Date.now()
      };
      SafeLogger.info(`Cookie sync complete: count=${names.length} state=${nextState}`);
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Cookie sync failed: code=${bizErr.code}`);
    }
    return this.getStatus();
  }

  markAuthenticated(): SessionStatus {
    this.status = {
      state: AuthState.AUTHENTICATED,
      cookieCount: this.status.cookieCount,
      cookieNames: this.status.cookieNames.slice(),
      lastCheckedAt: Date.now()
    };
    return this.getStatus();
  }

  markUnauthenticated(): SessionStatus {
    this.status = {
      state: AuthState.UNAUTHENTICATED,
      cookieCount: this.status.cookieCount,
      cookieNames: this.status.cookieNames.slice(),
      lastCheckedAt: Date.now()
    };
    return this.getStatus();
  }

  markExpired(): SessionStatus {
    this.status = {
      state: AuthState.EXPIRED,
      cookieCount: this.status.cookieCount,
      cookieNames: this.status.cookieNames.slice(),
      lastCheckedAt: Date.now()
    };
    return this.getStatus();
  }

  /**
   * Returns BBS cookie header strictly for https://bbs.pku.edu.cn; empty string otherwise.
   */
  getCookieHeaderForUrl(url: string): string {
    if (!HostAllowlist.isBbsCookieHost(url)) {
      return '';
    }
    return this.rawBbsCookieHeader;
  }

  hasCookies(): boolean {
    return this.rawBbsCookieHeader.trim().length > 0;
  }

  getStatus(): SessionStatus {
    return {
      state: this.status.state,
      cookieCount: this.status.cookieCount,
      cookieNames: this.status.cookieNames.slice(),
      lastCheckedAt: this.status.lastCheckedAt
    };
  }

  /**
   * Writes Set-Cookie headers received from https://bbs.pku.edu.cn RCP responses back into
   * ArkWeb's cookie store (including HttpOnly cookies), then refreshes the in-memory header
   * and schedules a coalesced disk flush. Never logs cookie values.
   */
  applySetCookieHeaders(setCookieLines: string[], origin: string = PKU_BBS_ORIGIN): number {
    if (!HostAllowlist.isBbsCookieHost(origin) || setCookieLines.length === 0) {
      return 0;
    }
    let applied: number = 0;
    for (let i = 0; i < setCookieLines.length; i++) {
      const line: string = setCookieLines[i].trim();
      if (line.length === 0 || line.indexOf('=') <= 0) {
        continue;
      }
      try {
        webview.WebCookieManager.configCookieSync(origin, line, false, true);
        applied++;
      } catch (err) {
        const bizErr = err as BusinessError;
        SafeLogger.warn(`Failed to apply Set-Cookie update: code=${bizErr.code}`);
      }
    }
    if (applied > 0) {
      this.syncFromWebView(origin);
      this.scheduleFlushToDisk();
      SafeLogger.info(`Applied ${applied} Set-Cookie update(s); cookieCount=${this.status.cookieCount}`);
    }
    return applied;
  }

  private scheduleFlushToDisk(): void {
    if (this.pendingFlushTimer !== -1) {
      return;
    }
    this.pendingFlushTimer = setTimeout(() => {
      this.pendingFlushTimer = -1;
      this.flushToDisk();
    }, 1500);
  }

  /**
   * Flushes ArkWeb cookies immediately to disk (instead of waiting for periodic ~30s flush).
   */
  async flushToDisk(): Promise<void> {
    try {
      await webview.WebCookieManager.saveCookieAsync();
      SafeLogger.info('WebCookieManager flushed cookies to disk');
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Failed to flush cookies to disk: code=${bizErr.code}`);
    }
  }

  /**
   * Full logout wipe: clears ArkWeb cookies, flushes disk, clears in-memory header, resets state.
   */
  async clearAllCookies(): Promise<void> {
    if (this.pendingFlushTimer !== -1) {
      clearTimeout(this.pendingFlushTimer);
      this.pendingFlushTimer = -1;
    }
    try {
      webview.WebCookieManager.clearAllCookiesSync();
      await webview.WebCookieManager.saveCookieAsync();
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.error(`Failed to clear WebView cookies: code=${bizErr.code}`);
    }
    this.rawBbsCookieHeader = '';
    this.status = {
      state: AuthState.UNAUTHENTICATED,
      cookieCount: 0,
      cookieNames: [],
      lastCheckedAt: Date.now()
    };
    SafeLogger.info('Cleared all cookies and reset auth state');
  }
}
