//
//  CMCCAdBlock.h
//  CMCCNoAd
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface CMCCAdBlock : NSObject

/// 注册 NSURLProtocol 拦截器；App 进程启动时调用一次。
+ (void)install;

/// 判断某个 URL 是否命中中国移动开屏/推荐位广告接口。
+ (BOOL)shouldBlockURL:(nullable NSURL *)url;

/// 调试统计：经过 NSURLProtocol 的请求总数 / 被拦截数 / 见过的 10086 域名请求。
+ (NSInteger)seenCount;
+ (NSInteger)blockedCount;
+ (NSString *)recentURLsText;

/// 调试诊断：全部被 NSURLProtocol 看到的 URL（含域名/拦截标记）。
+ (NSString *)diagnosticText;

@end

NS_ASSUME_NONNULL_END
