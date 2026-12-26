export enum AuthState {
  UNAUTHENTICATED = 'unauthenticated',
  AUTHENTICATED = 'authenticated',
  EXPIRED = 'expired'
}

export interface SessionStatus {
  state: AuthState;
  cookieCount: number;
  cookieNames: string[];
  lastCheckedAt: number;
}

export type ProbeDetectedKind = 'json' | 'html' | 'other';

export interface SpikeProbeResult {
  requestedUrl: string;
  finalSanitizedUrl: string;
  statusCode: number;
  contentType: string;
  bodyByteLength: number;
  detectedKind: ProbeDetectedKind;
  setCookieNames: string[];
  durationMs: number;
  cookieHeaderAttached: boolean;
}

/**
 * Strictly redacted structural metadata for Phase 0 M0.2 discovery.
 * Contains ZERO post text, usernames, cookie values, or query parameter values.
 */
export interface M02StructureReport {
  requestedUrl: string;
  finalSanitizedUrl: string;
  statusCode: number;
  contentType: string;
  bodyByteLength: number;
  pageTitlePresent: boolean;
  uniqueRouteTemplates: string[];
  nonBoardRouteTemplates: string[];
  sampleInternalPaths: string[];
  scriptSrcs: string[];
  apiPatternHints: string[];
  landmarkContainers: string[];
  skeletonLines: string[];
  isLoginRedirect: boolean;
  hasNuxtData: boolean;
  nuxtDataByteLength: number;
  nuxtTopKeys: string[];
}

export interface BoardInfo {
  id: string;
  slug: string;
  name: string;
  zoneId: string;
  zoneName: string;
  description: string;
  onlineCount?: number;
  articleCount?: number;
}

export interface BoardZone {
  id: string;
  sectionParam: string;
  name: string;
  featuredBoards: BoardInfo[];
}

export interface ThreadSummary {
  id: string;
  boardId: string;
  boardName: string;
  title: string;
  author: string;
  replyCount: number;
  updatedAt: string;
  pinned: boolean;
  detailPath: string;
  rank?: number;
  hasAttachment?: boolean;
}

export interface HomeFeedData {
  topTen: ThreadSummary[];
  hotBoards: BoardInfo[];
  fetchedAt: number;
}

export interface BoardDirectoryData {
  sectionFilter: string;
  zones: BoardZone[];
  boards: BoardInfo[];
  fetchedAt: number;
}

export interface BoardThreadListPage {
  board: BoardInfo;
  threads: ThreadSummary[];
  currentPage: number;
  totalPages: number;
  hasMore: boolean;
  fetchedAt: number;
}

export interface PostAttachment {
  id: string;
  filename: string;
  url: string;
  isImage: boolean;
}

export interface PostFloor {
  postId: string;
  floorNumber: number;
  author: string;
  avatarUrl: string;
  isOp: boolean;
  timestamp: string;
  ipRegion: string;
  bodyText: string;
  quotedText: string;
  parentPostId: string;
  rootPostId: string;
  likes: number;
  dislikes: number;
  imageUrls: string[];
  attachments: PostAttachment[];
}

export interface ThreadDetailPage {
  title: string;
  boardSlug: string;
  boardName: string;
  detailPath: string;
  fullTopicPath: string;
  isSinglePost: boolean;
  posts: PostFloor[];
  currentPage: number;
  totalPages: number;
  hasMore: boolean;
  fetchedAt: number;
}

export interface FavoriteBoardRecord {
  slug: string;
  name: string;
  zoneName: string;
  savedAt: number;
}

export interface FavoriteThreadRecord {
  detailPath: string;
  title: string;
  boardSlug: string;
  boardName: string;
  author: string;
  savedAt: number;
}

export interface BbsRepository {
  verifySession(): Promise<SessionStatus>;
  getTopTen(): Promise<ThreadSummary[]>;
  getBoards(): Promise<BoardInfo[]>;
  getBoardThreads(boardId: string, page: number): Promise<ThreadSummary[]>;
  getThreadPosts(boardId: string, threadId: string, page: number): Promise<PostFloor[]>;
}
