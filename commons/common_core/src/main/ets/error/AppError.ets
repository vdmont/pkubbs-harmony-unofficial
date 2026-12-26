export enum AppErrorCode {
  NETWORK_OFFLINE = 'NETWORK_OFFLINE',
  NETWORK_TIMEOUT = 'NETWORK_TIMEOUT',
  TLS_ERROR = 'TLS_ERROR',
  AUTH_REQUIRED = 'AUTH_REQUIRED',
  SESSION_EXPIRED = 'SESSION_EXPIRED',
  NOT_FOUND = 'NOT_FOUND',
  RATE_LIMITED = 'RATE_LIMITED',
  UPSTREAM_SERVER = 'UPSTREAM_SERVER',
  PARSE_ERROR = 'PARSE_ERROR',
  STORAGE_ERROR = 'STORAGE_ERROR',
  HOST_NOT_ALLOWED = 'HOST_NOT_ALLOWED',
  UNKNOWN = 'UNKNOWN'
}

export class AppError extends Error {
  readonly code: AppErrorCode;
  readonly httpStatus?: number;
  readonly retryAfterMs?: number;

  constructor(code: AppErrorCode, message: string, httpStatus?: number, retryAfterMs?: number) {
    super(message);
    this.name = 'AppError';
    this.code = code;
    this.httpStatus = httpStatus;
    this.retryAfterMs = retryAfterMs;
  }
}
