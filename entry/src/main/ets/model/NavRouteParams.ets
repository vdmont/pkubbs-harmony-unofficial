export const ROUTE_BOARD_THREADS: string = 'BoardThreads';
export const ROUTE_THREAD_DETAIL: string = 'ThreadDetail';
export const ROUTE_THREAD_PREVIEW: string = 'ThreadPreview';
export const ROUTE_SEARCH: string = 'Search';
export const ROUTE_WEB_FALLBACK: string = 'WebFallback';
export const ROUTE_DIAGNOSTICS: string = 'Diagnostics';

export interface BoardRouteParam {
  slug: string;
  name: string;
  description: string;
}

export interface ThreadRouteParam {
  detailPath: string;
  title: string;
  boardSlug: string;
  boardName: string;
  author: string;
  replyCount: number;
}

export interface WebFallbackParam {
  path: string;
  title: string;
}
