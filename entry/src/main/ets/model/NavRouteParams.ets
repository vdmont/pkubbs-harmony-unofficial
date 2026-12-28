export const ROUTE_BOARD_THREADS: string = 'BoardThreads';
export const ROUTE_THREAD_DETAIL: string = 'ThreadDetail';
export const ROUTE_THREAD_PREVIEW: string = 'ThreadPreview';
export const ROUTE_SEARCH: string = 'Search';
export const ROUTE_WEB_FALLBACK: string = 'WebFallback';
export const ROUTE_DIAGNOSTICS: string = 'Diagnostics';
export const ROUTE_NOTIFICATIONS: string = 'Notifications';
export const ROUTE_COMPOSE: string = 'Compose';

export interface ComposeRouteParam {
  mode: 'new_topic' | 'reply' | 'edit';
  boardSlug: string;
  boardName: string;
  boardAnonymous: boolean;
  topicId: string;
  threadDetailPath: string;
  originalTitle: string;
  parentPostId: string;
  parentFloorNumber: number;
  parentAuthor: string;
  parentSnippet: string;
  editPostId?: string;
}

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
