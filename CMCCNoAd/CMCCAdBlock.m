//
//  CMCCAdBlock.m
//  CMCCNoAd
//
//  网络层：通过 NSURLProtocol 拦截中国移动 App 的开屏广告接口，
//  让请求直接以“网络取消”失败，App 拿不到广告素材后不会展示开屏广告。
//  接口清单参考公开规则：
//    - zirawell/R-Store: 中国移动 10086.sgmodule
//    - deezertidal/shadowrocket-rules: modules/startingad.module
//

#import "CMCCAdBlock.h"
#import "CMCCLog.h"

static NSString *const kCMCCPreferencesDomain = @"com.shui78.cmccnoad";
static NSString *const kCMCCProtocolHandledKey = @"CMCCNoAdHandled";

static NSInteger CMCCSeenRequestCount = 0;
static NSInteger CMCCBlockedRequestCount = 0;
static NSMutableDictionary<NSString *, NSNumber *> *CMCCSeenURLs = nil;
static NSMutableDictionary<NSString *, NSNumber *> *CMCCAllURLs = nil;
static NSInteger CMCC10086URLCount = 0;

@interface CMCCAdBlockURLProtocol : NSURLProtocol
@end

static BOOL CMCCReadBoolPreference(NSString *key, BOOL fallback) {
    NSDictionary *preferences = nil;

    CFPropertyListRef copied = CFPreferencesCopyMultiple(
        NULL, (__bridge CFStringRef)kCMCCPreferencesDomain,
        kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    if (copied) {
        if (CFGetTypeID(copied) == CFDictionaryGetTypeID()) {
            preferences = (__bridge_transfer NSDictionary *)copied;
        } else {
            CFRelease(copied);
        }
    }

    if (preferences.count == 0) {
        NSString *path = [@"/var/mobile/Library/Preferences"
            stringByAppendingPathComponent:
                [kCMCCPreferencesDomain stringByAppendingPathExtension:@"plist"]];
        NSDictionary *filePreferences = [NSDictionary dictionaryWithContentsOfFile:path];
        if ([filePreferences isKindOfClass:[NSDictionary class]]) {
            preferences = filePreferences;
        }
    }

    id value = [preferences isKindOfClass:[NSDictionary class]] ? preferences[key] : nil;
    if ([value isKindOfClass:[NSNumber class]]) {
        return [(NSNumber *)value boolValue];
    }
    if ([value isKindOfClass:[NSString class]]) {
        NSString *lowercase = [(NSString *)value lowercaseString];
        return [lowercase isEqualToString:@"1"] ||
               [lowercase isEqualToString:@"true"] ||
               [lowercase isEqualToString:@"yes"] ||
               [lowercase isEqualToString:@"on"];
    }
    return fallback;
}

@implementation CMCCAdBlock

+ (BOOL)isNetworkBlockEnabled {
    static BOOL enabled;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        enabled = CMCCReadBoolPreference(@"BlockNetworkAds", YES);
    });
    return enabled;
}

+ (NSArray<NSString *> *)blockedHosts {
    static NSArray<NSString *> *hosts;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        hosts = @[
            @"app.10086.cn",
            @"client.app.10086.cn",
            @"client.app.coc.10086.cn",
            @"h.app.coc.10086.cn",
            @"m.sd.10086.cn",
        ];
    });
    return hosts;
}

+ (NSArray<NSString *> *)blockedPaths {
    static NSArray<NSString *> *paths;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        paths = @[
            // 开屏广告初始化 / 广告配置
            @"/biz-orange/DN/init/startInit",
            // 探索页广告列表
            @"/biz-orange/DN/explorePage/getAdverList",
            // 营销活动 / 推荐位
            @"/biz-orange/DN/emotionMarket",
            // 开屏广告 SDK 特性开关 / 广告规则下发
            @"/ngpsie/psieappaiddsdkserver/merger/getFeatureAndInferRule",
            // 欢迎页（开屏）接口
            @"/zapi/app_common/homeWelcome/welcome.do",
        ];
    });
    return paths;
}

+ (BOOL)shouldBlockURL:(NSURL *)url {
    if (url == nil || ![self isNetworkBlockEnabled]) {
        return NO;
    }

    NSString *scheme = url.scheme.lowercaseString;
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"]) {
        return NO;
    }

    NSString *host = url.host.lowercaseString;
    if (host.length == 0 || ![[self blockedHosts] containsObject:host]) {
        return NO;
    }

    NSString *path = url.path ?: @"";
    for (NSString *blockedPath in [self blockedPaths]) {
        if ([path hasPrefix:blockedPath]) {
            return YES;
        }
    }
    // 开屏广告 SDK 服务器整段拦截（该子域只用于广告 SDK）
    if ([host isEqualToString:@"h.app.coc.10086.cn"] &&
        [path hasPrefix:@"/ngpsie/psieappaiddsdkserver/"]) {
        return YES;
    }
    return NO;
}

+ (NSInteger)seenCount {
    @synchronized (self) {
        return CMCCSeenRequestCount;
    }
}

+ (NSInteger)blockedCount {
    @synchronized (self) {
        return CMCCBlockedRequestCount;
    }
}

+ (NSString *)recentURLsText {
    @synchronized (self) {
        if (CMCCSeenURLs.count == 0) {
            return @"（没有捕获到 10086 域名的 NSURLProtocol 请求）";
        }
        NSMutableArray<NSString *> *lines = [NSMutableArray array];
        for (NSString *urlString in CMCCSeenURLs) {
            BOOL blocked = CMCCSeenURLs[urlString].boolValue;
            [lines addObject:[NSString stringWithFormat:@"%@%@",
                              blocked ? @"[BLOCK] " : @"", urlString]];
        }
        return [lines componentsJoinedByString:@"\n"];
    }
}

+ (NSString *)diagnosticText {
    @synchronized (self) {
        NSMutableString *text = [NSMutableString stringWithFormat:
            @"CMCCNoAd 1.7.2 诊断\nNSURLProtocol 共见到 %ld 个请求，拦截 %ld 个；其中 10086 域名 %ld 个。\n以下为全部被 NSURLProtocol 看到的 URL（[B]=已拦截）：\n",
            (long)CMCCSeenRequestCount, (long)CMCCBlockedRequestCount, (long)CMCC10086URLCount];
        NSInteger index = 0;
        for (NSString *urlString in CMCCAllURLs) {
            if ([urlString hasPrefix:@"data:"]) {
                continue;
            }
            BOOL blocked = CMCCAllURLs[urlString].boolValue;
            index += 1;
            if (index > 120) {
                [text appendFormat:@"……还有 %ld 条省略\n", (long)(CMCCAllURLs.count - 120)];
                break;
            }
            NSString *shortURL = urlString.length > 220
                ? [[urlString substringToIndex:220] stringByAppendingString:@"…"]
                : urlString;
            [text appendFormat:@"%@%@\n", blocked ? @"[B] " : @"", shortURL];
        }
        return text;
    }
}

+ (void)install {
    [NSURLProtocol registerClass:[CMCCAdBlockURLProtocol class]];
    CMCCLog(@"network block installed, enabled=%d", [self isNetworkBlockEnabled]);
}

@end

@implementation CMCCAdBlockURLProtocol

+ (BOOL)canInitWithRequest:(NSURLRequest *)request {
    if ([NSURLProtocol propertyForKey:kCMCCProtocolHandledKey inRequest:request] != nil) {
        return NO;
    }
    NSURL *url = request.URL;
    BOOL blocked = [CMCCAdBlock shouldBlockURL:url];
    NSString *urlString = url.absoluteString;
    NSString *host = url.host.lowercaseString;
    BOOL interesting = (host.length > 0 && [host containsString:@"10086"]);

    @synchronized (CMCCAdBlock.class) {
        CMCCSeenRequestCount += 1;
        if (blocked) {
            CMCCBlockedRequestCount += 1;
        }
        if (interesting) {
            CMCC10086URLCount += 1;
        }
        if (interesting && urlString.length > 0 && CMCCSeenURLs.count < 300) {
            if (CMCCSeenURLs == nil) {
                CMCCSeenURLs = [NSMutableDictionary dictionary];
            }
            if (CMCCSeenURLs[urlString] == nil) {
                CMCCSeenURLs[urlString] = @(blocked);
            }
        }
        if (urlString.length > 0 && CMCCAllURLs.count < 300) {
            if (CMCCAllURLs == nil) {
                CMCCAllURLs = [NSMutableDictionary dictionary];
            }
            if (CMCCAllURLs[urlString] == nil) {
                CMCCAllURLs[urlString] = @(blocked);
                CMCCLog(@"req %@%@", blocked ? @"[BLOCK] " : @"", urlString);
            }
        }
    }
    if (blocked) {
        CMCCLog(@"block url %@", urlString);
    }
    return blocked;
}

+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request {
    return request;
}

- (void)startLoading {
    NSMutableURLRequest *markedRequest = [self.request mutableCopy];
    [NSURLProtocol setProperty:@YES forKey:kCMCCProtocolHandledKey inRequest:markedRequest];

    NSDictionary *userInfo = @{
        NSLocalizedDescriptionKey: @"Blocked by CMCCNoAd",
        NSURLErrorFailingURLErrorKey: self.request.URL ?: [NSURL URLWithString:@"about:blank"],
    };
    NSError *error = [NSError errorWithDomain:NSURLErrorDomain
                                         code:NSURLErrorCancelled
                                     userInfo:userInfo];
    [self.client URLProtocol:self didFailWithError:error];
}

- (void)stopLoading {
}

@end
