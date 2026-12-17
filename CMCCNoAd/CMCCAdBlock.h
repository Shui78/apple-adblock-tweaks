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

@end

NS_ASSUME_NONNULL_END
