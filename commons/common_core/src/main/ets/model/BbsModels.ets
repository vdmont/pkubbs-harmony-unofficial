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
  readOnly?: boolean;
  anonymous?: boolean;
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
  canReply?: boolean;
  postTitle?: string;
  userReaction?: string;
  canReact?: boolean;
  showReactions?: boolean;
  bodyHtml?: string;
  canEdit?: boolean;
  canDelete?: boolean;
  deleted?: boolean;
  marked?: boolean;
  undeletable?: boolean;
}

export interface PostReactionResult {
  likes: number;
  dislikes: number;
  reaction: string;
}

export interface ReportCategory {
  key: string;
  label: string;
}

export interface CorpusDirectory {
  id: string;
  path: string;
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
  topicId?: string;
  canReply?: boolean;
  locked?: boolean;
  noReply?: boolean;
  boardAnonymous?: boolean;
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

export interface OfflineThreadRecord {
  detailPath: string;
  title: string;
  boardSlug: string;
  boardName: string;
  author: string;
  postCount: number;
  imageCount: number;
  bytes: number;
  savedAt: number;
  payloadJson: string;
}

export interface ReadingHistoryRecord {
  detailPath: string;
  title: string;
  boardSlug: string;
  boardName: string;
  author: string;
  lastFloor: number;
  totalFloors: number;
  lastReadAt: number;
}

export type DeepLinkKind = 'thread' | 'board';

export interface DeepLinkTarget {
  kind: DeepLinkKind;
  path: string;
  slug: string;
  titleHint: string;
}

export interface UserProfileSummary {
  uid: string;
  nickname: string;
  avatarUrl: string;
  level: string;
  postCount: number;
  verified: boolean;
  institution: string;
  unreadCount: number;
  fetchedAt: number;
}

export interface ServerFavoriteBoard {
  slug: string;
  name: string;
  description: string;
  todayCount: number;
  readOnly: boolean;
  unread: boolean;
  lastPostTitle: string;
  lastPostPath: string;
  lastPostAuthor: string;
  lastPostAt: string;
}

export interface NotificationFilterOption {
  label: string;
  filterParam: string;
  active: boolean;
}

export interface NotificationItem {
  id: string;
  kind: string;
  title: string;
  excerpt: string;
  actorName: string;
  actorAvatarUrl: string;
  targetPath: string;
  createdAt: string;
  unread: boolean;
}

export interface NotificationsPage {
  filter: string;
  filters: NotificationFilterOption[];
  items: NotificationItem[];
  currentPage: number;
  totalPages: number;
  totalCount: number;
  unreadCount: number;
  hasMore: boolean;
  fetchedAt: number;
}

export interface ComposeDraftRecord {
  draftKey: string;
  title: string;
  body: string;
  submissionKey: string;
  notifyReplies: boolean;
  anonymous: boolean;
  noReply: boolean;
  updatedAt: number;
}

export interface UploadedMediaAttachment {
  id: number;
  uploadId: string;
  url: string;
  filename: string;
  isImage: boolean;
  temporary: boolean;
  sizeBytes: number;
}

export interface CreateTopicRequest {
  boardSlug: string;
  title: string;
  plainBody: string;
  notifyReplies: boolean;
  anonymous: boolean;
  noReply: boolean;
  submissionKey: string;
  mediaIds?: number[];
}

export interface CreateReplyRequest {
  topicId: string;
  title: string;
  plainBody: string;
  parentPostId: string;
  quoteEnabled: boolean;
  notifyReplies: boolean;
  anonymous: boolean;
  submissionKey: string;
  mediaIds?: number[];
}

export interface EditPostSeed {
  postId: string;
  title: string;
  html: string;
  editStamp: string;
  attachments: UploadedMediaAttachment[];
}

export interface EditPostRequest {
  postId: string;
  title: string;
  plainBody: string;
  editStamp: string;
  mediaIds?: number[];
  keepAttachmentIds?: number[];
  submissionKey: string;
}

export interface PublishPostResult {
  location: string;
}

export interface BbsRepository {
  verifySession(): Promise<SessionStatus>;
  getTopTen(): Promise<ThreadSummary[]>;
  getBoards(): Promise<BoardInfo[]>;
  getBoardThreads(boardId: string, page: number): Promise<ThreadSummary[]>;
  getThreadPosts(boardId: string, threadId: string, page: number): Promise<PostFloor[]>;
}
