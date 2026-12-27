import { AppLocaleHelper, SafeLogger, TranslationResult } from '@pkubbs/common_core';
import { TranslationCacheEntry, TranslationCacheStore } from '@pkubbs/common_storage';
import { MyMemoryTranslationProvider } from '../translation/MyMemoryTranslationProvider';

interface LocalizedTuple {
  en: string;
  ko: string;
  ja: string;
}

const CJK_REGEX: RegExp = /[\u3400-\u9fff]/;
const MAX_QUEUE_SIZE: number = 25;

// Curated PKU BBS zone category translations (Unicode-escaped keys keep 0 literal CJK in .ets)
const ZONE_DICT: Record<string, LocalizedTuple> = {
  '\u5b66\u90e8\u9662\u7cfb': { en: 'Schools & Departments', ko: '학부·학과', ja: '\u5b66\u90e8・\u5b66\u79d1' },
  '\u7ec4\u7ec7\u673a\u6784': { en: 'Organizations', ko: '조직·기관', ja: '\u7d44\u7e54・\u6a5f\u69cb' },
  '\u793e\u56e2\u7fa4\u4f53': { en: 'Clubs & Societies', ko: '동아리·단체', ja: 'サークル・\u56e3\u4f53' },
  '\u5174\u8da3\u5929\u5730': { en: 'Interests', ko: '관심·취미', ja: '\u8da3\u5473・\u95a2\u5fc3' },
  '\u4f11\u95f2\u5a31\u4e50': { en: 'Leisure & Entertainment', ko: '여가·엔터', ja: 'レジャー・\u5a2f\u697d' },
  '\u591a\u5f69\u751f\u6d3b': { en: 'Campus Life', ko: '캠퍼스 라이프', ja: 'キャンパス\u751f\u6d3b' },
  '\u5b66\u672f\u79d1\u5b66': { en: 'Academics & Science', ko: '학술·과학', ja: '\u5b66\u8853・\u79d1\u5b66' },
  '\u6587\u5316\u827a\u672f': { en: 'Culture & Arts', ko: '문화·예술', ja: '\u6587\u5316・\u82b8\u8853' },
  '\u4f53\u80b2\u5065\u8eab': { en: 'Sports & Fitness', ko: '스포츠·피트니스', ja: 'スポーツ・\u5065\u5eb7' },
  '\u77e5\u6027\u611f\u6027': { en: 'Life & Emotions', ko: '감성·일상', ja: '\u611f\u6027・\u65e5\u5e38' },
  '\u7535\u8111\u6280\u672f': { en: 'Computers & Tech', ko: '컴퓨터·기술', ja: 'PC・\u6280\u8853' },
  '\u4e09\u89d2\u5730': { en: 'Triangle Square', ko: '삼각지 광장', ja: '\u4e09\u89d2\u5730\u5e83\u5834' },
  '\u793e\u4f1a\u4fe1\u606f': { en: 'Society & Info', ko: '사회·정보', ja: '\u793e\u4f1a・\u60c5\u5831' },
  '\u5317\u5927\u6821\u52a1': { en: 'PKU Affairs', ko: '베이징대 학사', ja: '\u5317\u4eac\u5927\u5b66\u52d9' },
  '\u7ad9\u52a1\u7ba1\u7406': { en: 'Site Management', ko: '사이트 관리', ja: '\u904b\u55b6・\u7ba1\u7406' },
  '\u6821\u56ed\u751f\u6d3b': { en: 'Campus Life', ko: '캠퍼스 생활', ja: 'キャンパス\u751f\u6d3b' },
  '\u4fe1\u606f\u4ea4\u6d41': { en: 'Info Exchange', ko: '정보 교류', ja: '\u60c5\u5831\u4ea4\u63db' },
  '\u672c\u7ad9\u7ad9\u52a1': { en: 'BBS Admin', ko: 'BBS 운영', ja: 'BBS \u904b\u55b6' }
};

// Curated PKU official schools, colleges, offices, and major boards keyed by lowercase ASCII slug
const BOARD_DICT: Record<string, LocalizedTuple> = {
  // Schools & Departments
  'hsc': { en: 'Health Science Center (HSC)', ko: '의학부 (HSC)', ja: '\u533b\u5b66\u90e8 (HSC)' },
  'chinese': { en: 'Dept. of Chinese', ko: '중문학과', ja: '\u4e2d\u6587\u7cfb' },
  'physics': { en: 'School of Physics', ko: '물리대학', ja: '\u7269\u7406\u5b66\u9662' },
  'math': { en: 'Mathematical Sciences', ko: '수학과학대학', ja: '\u6570\u5b66\u79d1\u5b66\u5b66\u9662' },
  'sms': { en: 'Mathematical Sciences', ko: '수학과학대학', ja: '\u6570\u5b66\u79d1\u5b66\u5b66\u9662' },
  'eecs': { en: 'EECS', ko: '전자정보·컴퓨터공학부', ja: '\u60c5\u5831\u79d1\u5b66\u6280\u8853\u5b66\u9662' },
  'cs': { en: 'School of Computer Science', ko: '컴퓨터대학', ja: '\u8a08\u7b97\u6a5f\u5b66\u9662' },
  'ssm': { en: 'Software & Microelectronics', ko: '소프트웨어·마이크로전자', ja: 'ソフト・\u5fae\u96fb\u5b50\u5b66\u9662' },
  'gsm': { en: 'Guanghua School of Mgmt.', ko: '광화관리대학', ja: '\u5149\u83ef\u7ba1\u7406\u5b66\u9662' },
  'ccer': { en: 'Natl. School of Development', ko: '국가발전연구원', ja: '\u56fd\u5bb6\u767a\u5c55\u7814\u7a76\u9662' },
  'nsd': { en: 'Natl. School of Development', ko: '국가발전연구원', ja: '\u56fd\u5bb6\u767a\u5c55\u7814\u7a76\u9662' },
  'law': { en: 'Law School', ko: '법과대학', ja: '\u6cd5\u5b66\u9662' },
  'sis': { en: 'International Studies', ko: '국제관계대학', ja: '\u56fd\u969b\u95a2\u4fc2\u5b66\u9662' },
  'philo': { en: 'Dept. of Philosophy', ko: '철학과', ja: '\u54f2\u5b66\u7cfb' },
  'sfl': { en: 'Foreign Languages', ko: '외국어대학', ja: '\u5916\u56fd\u8a9e\u5b66\u9662' },
  'pkuhistory': { en: 'Dept. of History', ko: '역사학과', ja: '\u6b74\u53f2\u5b66\u7cfb' },
  'history': { en: 'Dept. of History', ko: '역사학과', ja: '\u6b74\u53f2\u5b66\u7cfb' },
  'archaeology': { en: 'Archaeology & Museology', ko: '고고문박대학', ja: '\u8003\u53e4\u6587\u535a\u5b66\u9662' },
  'art': { en: 'School of Arts', ko: '예술대학', ja: '\u82b8\u8853\u5b66\u9662' },
  'yuanpei': { en: 'Yuanpei College', ko: '위안페이 학원', ja: '\u5143\u57f9\u5b66\u9662' },
  'ccme': { en: 'Chemistry & Mol. Eng.', ko: '화학분자공학대학', ja: '\u5316\u5b66\u5b66\u9662' },
  'chem': { en: 'Chemistry & Mol. Eng.', ko: '화학분자공학대학', ja: '\u5316\u5b66\u5b66\u9662' },
  'cese': { en: 'Environmental Sciences', ko: '환경과학공학대학', ja: '\u74b0\u5883\u5b66\u9662' },
  'coe': { en: 'College of Engineering', ko: '공과대학', ja: '\u5de5\u5b66\u9662' },
  'earth': { en: 'Earth & Space Sciences', ko: '지구공간과학대학', ja: '\u5730\u7403\u7a7a\u9593\u5b66\u9662' },
  'ess': { en: 'Earth & Space Sciences', ko: '지구공간과학대학', ja: '\u5730\u7403\u7a7a\u9593\u5b66\u9662' },
  'lifescience': { en: 'Life Sciences', ko: '생명과학대학', ja: '\u751f\u547d\u79d1\u5b66\u5b66\u9662' },
  'bio': { en: 'Life Sciences', ko: '생명과학대학', ja: '\u751f\u547d\u79d1\u5b66\u5b66\u9662' },
  'econ': { en: 'School of Economics', ko: '경제대학', ja: '\u7d4c\u6e08\u5b66\u9662' },
  'economics': { en: 'School of Economics', ko: '경제대학', ja: '\u7d4c\u6e08\u5b66\u9662' },
  'government': { en: 'School of Government', ko: '정부관리대학', ja: '\u653f\u5e9c\u7ba1\u7406\u5b66\u9662' },
  'sg': { en: 'School of Government', ko: '정부관리대학', ja: '\u653f\u5e9c\u7ba1\u7406\u5b66\u9662' },
  'infomanage': { en: 'Information Management', ko: '정보관리학과', ja: '\u60c5\u5831\u7ba1\u7406\u7cfb' },
  'im': { en: 'Information Management', ko: '정보관리학과', ja: '\u60c5\u5831\u7ba1\u7406\u7cfb' },
  'journalism': { en: 'Journalism & Comm.', ko: '신문방송대학', ja: '\u65b0\u805e\u4f1d\u64ad\u5b66\u9662' },
  'sjc': { en: 'Journalism & Comm.', ko: '신문방송대학', ja: '\u65b0\u805e\u4f1d\u64ad\u5b66\u9662' },
  'education': { en: 'Graduate School of Ed.', ko: '교육대학원', ja: '\u6559\u80b2\u5b66\u9662' },
  'gse': { en: 'Graduate School of Ed.', ko: '교육대학원', ja: '\u6559\u80b2\u5b66\u9662' },
  'marxism': { en: 'School of Marxism', ko: '마르크스주의대학', ja: 'マルクス\u4e3b\u7fa9\u5b66\u9662' },
  'psy': { en: 'Psychological Sciences', ko: '심리인지과학대학', ja: '\u5fc3\u7406\u8a8d\u77e5\u5b66\u9662' },
  'psychology': { en: 'Psychological Sciences', ko: '심리인지과학대학', ja: '\u5fc3\u7406\u8a8d\u77e5\u5b66\u9662' },
  'sociology': { en: 'Dept. of Sociology', ko: '사회학과', ja: '\u793e\u4f1a\u5b66\u7cfb' },
  'urban': { en: 'Urban & Env. Sciences', ko: '도시환경대학', ja: '\u90fd\u5e02\u74b0\u5883\u5b66\u9662' },
  'architecture': { en: 'Architecture & Landscape', ko: '건축경관대학', ja: '\u5efa\u7bc9\u666f\u89b3\u5b66\u9662' },
  'yenching': { en: 'Yenching Academy', ko: '옌징 아카데미', ja: '\u71d5\u4eac\u5b66\u5802' },
  'newmedia': { en: 'School of New Media', ko: '뉴미디어연구원', ja: '\u65b0メディア\u7814\u7a76\u9662' },
  'aoa': { en: 'Academy for Advanced Studies', ko: '첨단학제연구원', ja: '\u524d\u6cbf\u4ea4\u53c9\u5b66\u79d1\u7814\u7a76\u9662' },
  'ist': { en: 'Information Science & Tech', ko: '정보과학기술대학', ja: '\u60c5\u5831\u79d1\u5b66\u6280\u8853\u5b66\u9662' },
  'elec': { en: 'School of Electronics', ko: '전자대학', ja: '\u96fb\u5b50\u5b66\u9662' },
  'ic': { en: 'Integrated Circuits', ko: '집적회로대학', ja: '\u96c6\u7a4d\u56de\u8def\u5b66\u9662' },
  'materials': { en: 'Materials Science & Eng.', ko: '재료과학공학대학', ja: '\u6750\u6599\u5b66\u9662' },
  'futuretech': { en: 'Future Technology', ko: '미래기술대학', ja: '\u672a\u6765\u6280\u8853\u5b66\u9662' },
  'ai': { en: 'Artificial Intelligence', ko: '인공지능연구원', ja: 'AI \u7814\u7a76\u9662' },
  'pku_ai': { en: 'Artificial Intelligence', ko: '인공지능', ja: '\u4eba\u5de5\u77e5\u80fd' },
  // Popular PKU BBS Boards
  'piebridge': { en: 'PieBridge (Dating)', ko: '오작교 (인연)', ja: '\u9d72\u6a4b (\u51fa\u4f1aい)' },
  'triangle': { en: 'Triangle Square', ko: '삼각지 광장', ja: '\u4e09\u89d2\u5730' },
  'water': { en: 'Weiming Lake (Chat)', ko: '미명호 (잡담)', ja: '\u672a\u540d\u6e56 (\u96d1\u8ac7)' },
  'secondhand': { en: 'Flea Market', ko: '벼룩시장', ja: 'フリマ・\u4e2d\u53e4' },
  'fleamarket': { en: 'Flea Market', ko: '벼룩시장', ja: 'フリマ・\u4e2d\u53e4' },
  'job': { en: 'Job Market', ko: '취업 정보', ja: '\u5c31\u8077・\u63a1\u7528' },
  'intern': { en: 'Internships', ko: '인턴십', ja: 'インターン' },
  'parttime': { en: 'Part-Time Jobs', ko: '아르바이트', ja: 'アルバイト' },
  'mentalhealth': { en: 'Mental Health Center', ko: '심리건강상담센터', ja: '\u5fc3\u7406\u5065\u5eb7\u76f8\u8ac7センター' },
  'linux': { en: 'Linux Club', ko: 'Linux 클럽', ja: 'Linux クラブ' },
  'computer': { en: 'Computer & Network', ko: '컴퓨터·네트워크', ja: 'PC・ネットワーク' },
  'network': { en: 'Computer & Network', ko: '컴퓨터·네트워크', ja: 'PC・ネットワーク' },
  'compnet': { en: 'Computer & Network', ko: '컴퓨터·네트워크', ja: 'PC・ネットワーク' },
  'joke': { en: 'Jokes & Humor', ko: '유머 게시판', ja: 'ジョーク・\u7b11い' },
  'diary': { en: 'Diary', ko: '일기장', ja: '\u65e5\u8a18' },
  'love': { en: 'Love & Relationships', ko: '사랑·연애', ja: '\u604b\u611b' },
  'family': { en: 'Family Life', ko: '가정생활', ja: '\u5bb6\u5ead' },
  'house': { en: 'Housing & Rentals', ko: '주거·임대', ja: '\u4f4fまい・\u8cc3\u8cb8' },
  'course': { en: 'Courses & Exams', ko: '수업·강의', ja: '\u6388\u696d・\u5c65\u4fee' },
  'academicinfo': { en: 'Academic Info', ko: '학술 정보', ja: '\u5b66\u8853\u60c5\u5831' },
  'library': { en: 'Library', ko: '도서관', ja: '\u56f3\u66f8\u9928' },
  'graduate': { en: 'Graduate Students', ko: '대학원생', ja: '\u5927\u5b66\u9662\u751f' },
  'postdoc': { en: 'Postdocs', ko: '박사후연구원', ja: 'ポスドク' },
  'overseas': { en: 'Overseas Study', ko: '유학·해외', ja: '\u7559\u5b66・\u6d77\u5916' },
  'alumni': { en: 'PKU Alumni', ko: '동문 게시판', ja: '\u6821\u53cb・OB' },
  'notice': { en: 'Notices', ko: '공지사항', ja: 'お\u77e5らせ' },
  'sysop': { en: 'BBS Sysop', ko: '운영진', ja: '\u904b\u55b6・Sysop' },
  'suggest': { en: 'Suggestions', ko: '건의함', ja: 'ご\u610f\u898b・\u63d0\u6848' },
  'help': { en: 'Help Desk', ko: '도움말', ja: 'ヘルプ' },
  'test': { en: 'Test Board', ko: '테스트', ja: 'テスト' },
  'news': { en: 'Campus & World News', ko: '뉴스', ja: 'ニュース' },
  'food': { en: 'Food & Dining', ko: '맛집·음식', ja: 'グルメ・\u98df' },
  'travel': { en: 'Travel', ko: '여행', ja: '\u65c5\u884c' },
  'photo': { en: 'Photography', ko: '사진', ja: '\u5199\u771f' },
  'movie': { en: 'Movies', ko: '영화', ja: '\u6620\u753b' },
  'music': { en: 'Music', ko: '음악', ja: '\u97f3\u697d' },
  'reading': { en: 'Books & Reading', ko: '독서', ja: '\u8aad\u66f8' },
  'comic': { en: 'Anime & Comics', ko: '만화·애니', ja: '\u6f2b\u753b・アニメ' },
  'acg': { en: 'ACG', ko: 'ACG', ja: 'ACG' },
  'game': { en: 'Games', ko: '게임', ja: 'ゲーム' },
  'sports': { en: 'Sports', ko: '스포츠', ja: 'スポーツ' },
  'football': { en: 'Football', ko: '축구', ja: 'サッカー' },
  'basketball': { en: 'Basketball', ko: '농구', ja: 'バスケ' },
  'badminton': { en: 'Badminton', ko: '배드민턴', ja: 'バドミントン' },
  'swim': { en: 'Swimming', ko: '수영', ja: '\u6c34\u6cf3' },
  'tennis': { en: 'Tennis', ko: '테니스', ja: 'テニス' },
  'run': { en: 'Running', ko: '러닝', ja: 'ランニング' },
  'cycling': { en: 'Cycling', ko: '자전거', ja: 'サイクリング' },
  'mountain': { en: 'Mountaineering', ko: '등산', ja: '\u767b\u5c71' },
  'gym': { en: 'Fitness & Gym', ko: '헬스·피트니스', ja: 'ジム・\u7b4bトレ' },
  'fitness': { en: 'Fitness', ko: '피트니스', ja: 'フィットネス' },
  'pet': { en: 'Pets', ko: '반려동물', ja: 'ペット' },
  'cat': { en: 'Cats', ko: '고양이', ja: '\u732b' },
  'dog': { en: 'Dogs', ko: '강아지', ja: '\u72ac' },
  'beauty': { en: 'Beauty', ko: '뷰티', ja: '\u7f8e\u5bb9' },
  'fashion': { en: 'Fashion', ko: '패션', ja: 'ファッション' },
  'finance': { en: 'Finance', ko: '금융', ja: '\u91d1\u878d' },
  'stock': { en: 'Stock Market', ko: '주식', ja: '\u682a\u5f0f' },
  'car': { en: 'Cars', ko: '자동차', ja: '\u8eca' },
  'express': { en: 'Campus Express', ko: '캠퍼스 택배', ja: '\u5b66\u5185\u914d\u9001' },
  'lostandfound': { en: 'Lost & Found', ko: '분실물', ja: '\u843dし\u7269' },
  'military': { en: 'Military', ko: '밀리터리', ja: '\u8ecd\u4e8b' },
  'english': { en: 'English', ko: '영어', ja: '\u82f1\u8a9e' },
  'japanese': { en: 'Japanese', ko: '일본어', ja: '\u65e5\u672c\u8a9e' },
  'korean': { en: 'Korean', ko: '한국어', ja: '\u97d3\u56fd\u8a9e' },
  'french': { en: 'French', ko: '프랑스어', ja: 'フランス\u8a9e' },
  'german': { en: 'German', ko: '독일어', ja: 'ドイツ\u8a9e' },
  'literature': { en: 'Literature', ko: '문학', ja: '\u6587\u5b66' },
  'poetry': { en: 'Poetry', ko: '시', ja: '\u8a69' },
  'guitar': { en: 'Guitar', ko: '기타', ja: 'ギター' },
  'piano': { en: 'Piano', ko: '피아노', ja: 'ピアノ' },
  'chess': { en: 'Chess', ko: '체스', ja: 'チェス' },
  'go': { en: 'Go (Weiqi)', ko: '바둑', ja: '\u56f2\u7881' },
  'campus': { en: 'Campus Info', ko: '캠퍼스 정보', ja: '\u5b66\u5185\u60c5\u5831' },
  'pku': { en: 'Peking University', ko: '베이징대학교', ja: '\u5317\u4eac\u5927\u5b66' },
  'pku_info': { en: 'PKU Info', ko: '베이징대 정보', ja: '\u5317\u5927\u60c5\u5831' },
  'graduate_school': { en: 'Graduate School', ko: '대학원', ja: '\u5927\u5b66\u9662' },
  'scholarship': { en: 'Scholarships', ko: '장학금', ja: '\u5968\u5b66\u91d1' },
  'dorm': { en: 'Dormitory', ko: '기숙사', ja: '\u5b66\u751f\u5bee' },
  'health': { en: 'Health', ko: '건강', ja: '\u5065\u5eb7' },
  'software': { en: 'Software', ko: '소프트웨어', ja: 'ソフトウェア' },
  'hardware': { en: 'Hardware', ko: '하드웨어', ja: 'ハードウェア' },
  'apple': { en: 'Apple', ko: 'Apple', ja: 'Apple' },
  'android': { en: 'Android', ko: 'Android', ja: 'Android' },
  'programming': { en: 'Programming', ko: '프로그래밍', ja: 'プログラミング' },
  'python': { en: 'Python', ko: 'Python', ja: 'Python' }
};

function pickTuple(t: LocalizedTuple, lang: string): string {
  if (lang === 'ko') {
    return t.ko;
  }
  if (lang === 'ja') {
    return t.ja;
  }
  return t.en;
}

interface PendingBoardTask {
  lang: string;
  cacheKey: string;
  sourceText: string;
}

/**
 * Localizes PKU BBS zone categories and board names across ZH / EN / KO / JA.
 * - Uses curated offline dictionaries first (zero latency, exact official PKU names).
 * - Falls back to cookie-free MyMemory background translation + permanent RDB caching
 *   for any unmapped boards or zones, refreshing UI reactively as translations arrive.
 */
export class BoardLocaleService {
  private readonly cacheStore: TranslationCacheStore;
  private readonly freeProvider: MyMemoryTranslationProvider;
  private readonly dynamicCache: Map<string, string> = new Map<string, string>();
  private readonly pendingSet: Set<string> = new Set<string>();
  private readonly queue: PendingBoardTask[] = [];
  private isDraining: boolean = false;
  private hydratedLang: string = '';
  private onUpdated: () => void = () => {};

  constructor(cacheStore: TranslationCacheStore, freeProvider: MyMemoryTranslationProvider) {
    this.cacheStore = cacheStore;
    this.freeProvider = freeProvider;
  }

  setOnUpdated(cb: () => void): void {
    this.onUpdated = cb;
  }

  async hydrateFromCache(rawLang: string): Promise<void> {
    const lang: string = AppLocaleHelper.normalizeLangCode(rawLang);
    if (lang === 'zh' || this.hydratedLang === lang) {
      return;
    }
    this.hydratedLang = lang;
    const prefix: string = `board_loc:${lang}:`;
    const entries: TranslationCacheEntry[] = await this.cacheStore.getByPrefix(prefix);
    for (let i = 0; i < entries.length; i++) {
      this.dynamicCache.set(entries[i].cacheKey, entries[i].translatedText);
    }
    if (entries.length > 0) {
      this.onUpdated();
    }
  }

  localizeZone(rawName: string, rawLang: string): string {
    const trimmed: string = (rawName ?? '').trim();
    if (trimmed.length === 0) {
      return rawName;
    }
    const lang: string = AppLocaleHelper.normalizeLangCode(rawLang);
    if (lang === 'zh') {
      return trimmed;
    }
    const dictHit: LocalizedTuple | undefined = ZONE_DICT[trimmed];
    if (dictHit !== undefined) {
      return pickTuple(dictHit, lang);
    }
    const cacheKey: string = `board_loc:${lang}:zone:${trimmed}`;
    const memHit: string | undefined = this.dynamicCache.get(cacheKey);
    if (memHit !== undefined && memHit.length > 0) {
      return memHit;
    }
    if (CJK_REGEX.test(trimmed)) {
      this.enqueueBackground(lang, cacheKey, trimmed);
    }
    return trimmed;
  }

  localizeBoard(slug: string, rawName: string, rawLang: string): string {
    const cleanSlug: string = (slug ?? '').trim().toLowerCase();
    const cleanName: string = (rawName ?? '').trim();
    const lang: string = AppLocaleHelper.normalizeLangCode(rawLang);
    if (lang === 'zh') {
      return cleanName.length > 0 ? cleanName : slug;
    }
    const dictHit: LocalizedTuple | undefined = cleanSlug.length > 0 ? BOARD_DICT[cleanSlug] : undefined;
    if (dictHit !== undefined) {
      return pickTuple(dictHit, lang);
    }
    const keySuffix: string = cleanSlug.length > 0 ? cleanSlug : cleanName;
    const cacheKey: string = `board_loc:${lang}:b:${keySuffix}`;
    const memHit: string | undefined = this.dynamicCache.get(cacheKey);
    if (memHit !== undefined && memHit.length > 0) {
      return memHit;
    }
    if (cleanName.length > 0 && CJK_REGEX.test(cleanName)) {
      this.enqueueBackground(lang, cacheKey, cleanName);
    }
    return cleanName.length > 0 ? cleanName : slug;
  }

  private enqueueBackground(lang: string, cacheKey: string, sourceText: string): void {
    if (this.pendingSet.has(cacheKey) || this.queue.length >= MAX_QUEUE_SIZE) {
      return;
    }
    this.pendingSet.add(cacheKey);
    this.queue.push({
      lang: lang,
      cacheKey: cacheKey,
      sourceText: sourceText
    });
    if (!this.isDraining) {
      this.drainQueue();
    }
  }

  private async drainQueue(): Promise<void> {
    this.isDraining = true;
    try {
      while (this.queue.length > 0) {
        const task: PendingBoardTask | undefined = this.queue.shift();
        if (task === undefined) {
          break;
        }
        try {
          const cached: TranslationCacheEntry | null = await this.cacheStore.get(task.cacheKey);
          if (cached !== null) {
            this.dynamicCache.set(task.cacheKey, cached.translatedText);
            this.onUpdated();
            continue;
          }
          const res: TranslationResult = await this.freeProvider.translate({
            text: task.sourceText,
            sourceLang: 'zh',
            targetLang: task.lang
          });
          const cleaned: string = res.translatedText.trim();
          if (cleaned.length > 0) {
            this.dynamicCache.set(task.cacheKey, cleaned);
            await this.cacheStore.put(task.cacheKey, task.lang, cleaned, res.providerId);
            this.onUpdated();
          }
        } catch (err) {
          SafeLogger.warn(`BoardLocaleService translate skipped: ${String(err)}`);
        }
      }
    } finally {
      this.isDraining = false;
    }
  }

  clearDynamicMemory(): void {
    this.dynamicCache.clear();
    this.pendingSet.clear();
    this.hydratedLang = '';
  }
}
