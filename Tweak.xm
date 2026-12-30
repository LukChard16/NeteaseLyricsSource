/*
 * NeteaseLyricsSource — 网易云侧「当前句 + 下一句」CarPlay 歌词源插件
 *
 * 作用：把系统 nowPlayingInfo 的 title 改写成「当前句<SEP>\n下一句」。
 *   - SEP 是 8 个已验证能穿透 MediaRemote 的不可见 Unicode 格式字符之一，
 *     按歌词行号轮换（= 行号牌 token）。CarPlayLyrics 接收端据此区分
 *     「同一拍被系统重写」与「歌词真的推进到下一句」。
 *   - 末尾保留真实 \n：系统自带播放器按单行读取时只显示当前句。
 *   - 末句没有下一句时，用不可见占位 U+034F 推一拍，让接收端把末句滚成当前句、
 *     第三行渲染空白（三行 = 倒数第二句 / 末句 / 空白）。
 * 只改 title 字段，不动网易云 UI；任何异常一律原样透传。
 */

#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>

#pragma mark - 配置常量

/* 8 个已验证穿透 MediaRemote 的不可见 Cf 字符，按行号轮换当 token。
 * 实测轮换表另有 00AD/034F，但 00AD 行尾可能显横杠、034F 留作末句占位，故不入表。 */
static const unichar kTokenSEPs[] = {
    0x200B, 0x200C, 0x200D, 0xFEFF,
    0x200E, 0x200F, 0x2060, 0x2063
};
static const NSInteger kTokenCount = 8;
static const unichar kEndMark = 0x034F;          // 末句占位（CGJ）

#pragma mark - 状态

static SEL selDefault, selHighlightedIdx, selLyricModel, selLyricList, selLyric;
static IMP sOrigSetNowPlayingInfo = NULL;        // 原 setNowPlayingInfo: 的 IMP（原生 swizzle）

#pragma mark - 歌词数据读取

static inline NSArray *CPReadLyricList(void) {
    @try {
        id pm = ((id (*)(id, SEL))objc_msgSend)(objc_getClass("NMPlayerManager"), selDefault);
        if (!pm) return nil;
        NSInteger idx = ((NSInteger (*)(id, SEL))objc_msgSend)(pm, selHighlightedIdx);
        if (idx < 0) return nil;
        id model = ((id (*)(id, SEL))objc_msgSend)(pm, selLyricModel);
        if (!model) return nil;
        NSArray *list = ((id (*)(id, SEL))objc_msgSend)(model, selLyricList);
        if (idx >= (NSInteger)list.count) return nil;
        return list;
    } @catch (...) { return nil; }
}

#pragma mark - title 构造

/* 构造要写入的 title：cur + SEP(token) + \n + next。
 * 末句（无下一句 / 下一句为空）时 next 用 kEndMark 占位。
 * 返回 nil 表示歌词无效、不改写。 */
static NSString *NPBuildTitle(NSArray *list, NSInteger idx) {
    if (idx < 0 || idx >= (NSInteger)list.count) return nil;
    id curObj = list[idx];
    NSString *cur = curObj ? ((id (*)(id, SEL))objc_msgSend)(curObj, selLyric) : nil;
    if (cur.length == 0) return nil;

    BOOL isLast = (idx + 1 >= (NSInteger)list.count);
    NSString *next = nil;
    if (!isLast) {
        id nextObj = list[idx + 1];
        next = nextObj ? ((id (*)(id, SEL))objc_msgSend)(nextObj, selLyric) : nil;
    }
    if (next.length == 0) {
        unichar endCh = kEndMark;
        next = [NSString stringWithCharacters:&endCh length:1];
    }

    NSInteger tokenIdx = ((idx % kTokenCount) + kTokenCount) % kTokenCount;   // 负数取模保护
    unichar sepCh = kTokenSEPs[tokenIdx];
    NSString *sep = [NSString stringWithCharacters:&sepCh length:1];

    return [NSString stringWithFormat:@"%@%@\n%@", cur, sep, next];
}

#pragma mark - swizzle 实现

/* 原生 runtime 替换实现：对应 -[MPNowPlayingInfoCenter setNowPlayingInfo:] */
static void NPSetNowPlayingInfo(id self, SEL _cmd, NSDictionary *info) {
    void (*orig)(id, SEL, NSDictionary *) = (void (*)(id, SEL, NSDictionary *))sOrigSetNowPlayingInfo;
    @autoreleasepool {
        @try {
            if (![info isKindOfClass:[NSDictionary class]]) { if (orig) orig(self, _cmd, info); return; }

            NSMutableDictionary *d = [info mutableCopy];
            if (!d) { if (orig) orig(self, _cmd, info); return; }

            /* title 为非空单行 + 歌词有效 → 两行歌词 */
            id t = [info objectForKey:@"title"];
            if ([t isKindOfClass:[NSString class]]
                && [(NSString *)t length] > 0
                && [(NSString *)t rangeOfString:@"\n"].location == NSNotFound) {

                NSArray *list = CPReadLyricList();
                if (list.count > 0) {
                    id pm = ((id (*)(id, SEL))objc_msgSend)(objc_getClass("NMPlayerManager"), selDefault);
                    NSInteger idx = ((NSInteger (*)(id, SEL))objc_msgSend)(pm, selHighlightedIdx);

                    NSString *built = NPBuildTitle(list, idx);
                    if (built) {
                        [d setObject:built forKey:@"title"];
                    }
                }
            }
            if (orig) orig(self, _cmd, d);
            return;
        } @catch (NSException *e) {
            /* 任何异常：原样透传，不影响网易云 */
        }
    }
    if (orig) orig(self, _cmd, info);
}

#pragma mark - 初始化

__attribute__((constructor)) static void NPInit(void) {
    @autoreleasepool {
        selDefault        = sel_registerName("defaultManager");
        selHighlightedIdx = sel_registerName("highlightedLyricIndex");
        selLyricModel     = sel_registerName("lyricModel");
        selLyricList      = sel_registerName("lyricList");
        selLyric          = sel_registerName("lyric");
        Class npc = objc_getClass("MPNowPlayingInfoCenter");
        if (!npc) return;
        SEL sel = sel_registerName("setNowPlayingInfo:");
        Method m = class_getInstanceMethod(npc, sel);
        if (!m) return;
        sOrigSetNowPlayingInfo = method_getImplementation(m);
        if (sOrigSetNowPlayingInfo) {
            method_setImplementation(m, (IMP)NPSetNowPlayingInfo);
        }
    }
}
