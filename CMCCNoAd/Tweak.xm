//
//  Tweak.xm
//  CMCCNoAd
//
//  中国移动（手机营业厅 cn.10086.app）去开屏广告插件。
//  UI 层跳过逻辑基于 darenni86-svg/SplashAdKiller（MIT），见 LICENSES/SplashAdKiller-LICENSE。
//

#import <UIKit/UIKit.h>
#import <CoreMotion/CoreMotion.h>
#import <StoreKit/StoreKit.h>
#import <WebKit/WebKit.h>
#import "CMCCLog.h"
#import "CMCCAdBlock.h"

@interface CMCCStartContentView : UIView
@end

// 在隐藏的开屏视图里找到「跳过」按钮并触发点击，让 App 自己立刻关闭开屏（避免白屏等待倒计时）
static BOOL CMCCTryClickSkipInView(UIView *root) {
    if (root == nil) {
        return NO;
    }
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:root];
    NSInteger budget = 500;
    while (stack.count > 0 && budget-- > 0) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        if ([view isKindOfClass:[UIButton class]]) {
            UIButton *button = (UIButton *)view;
            NSString *title = [button titleForState:UIControlStateNormal] ?: @"";
            if (title.length == 0) {
                title = button.accessibilityLabel ?: @"";
            }
            if ([title containsString:@"跳过"]) {
                CMCCLog(@"force click skip button '%@'", title);
                [button sendActionsForControlEvents:UIControlEventTouchUpInside];
                return YES;
            }
        }
        for (UIView *subview in view.subviews) {
            [stack addObject:subview];
        }
    }
    return NO;
}
#import "SADCore.h"
#import "CMCCAdBlock.h"
#import "CMCCLog.h"
#include <unistd.h>
#include <stdlib.h>
#include <limits.h>
#include <sys/stat.h>
#include <string.h>
#include <fcntl.h>

%group CMCCNoAdHooks

%hook UIViewController

- (void)viewWillAppear:(BOOL)animated {
    BOOL isAd = NO;
    @try {
        static NSMutableSet<NSString *> *seenClasses;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            seenClasses = [NSMutableSet set];
        });
        NSString *className = NSStringFromClass(self.class);
        if (className.length > 0 && ![seenClasses containsObject:className]) {
            [seenClasses addObject:className];
            CMCCLog(@"appear %@", className);
        }

        isAd = [SADCore shouldBlockViewController:self];
        if (isAd) {
            CMCCLog(@"viewWillAppear matched ad VC %@", className);
            // 在首帧绘制前先把广告控制器隐藏，避免闪现
            [SADCore hideBlockedViewController:self];
        }
    } @catch (NSException *exception) {
        CMCCLog(@"viewWillAppear exception %@: %@", exception.name, exception.reason);
    }
    %orig;
    if (isAd) {
        [SADCore hideBlockedViewController:self];
    }
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try {
        if ([SADCore shouldBlockViewController:self]) {
            // 先隐藏视图避免闪现，再延迟关闭，避免与 App 自身的页面转场冲突
            [SADCore hideBlockedViewController:self];
            [SADCore dismissBlockedViewController:self];
        }
    } @catch (NSException *exception) {
        (void)exception;
    }
}

- (void)presentViewController:(UIViewController *)viewControllerToPresent
                     animated:(BOOL)flag
                   completion:(void (^)(void))completion {
    @try {
        CMCCLog(@"present %@ flag=%d", NSStringFromClass(viewControllerToPresent.class), flag);
    } @catch (NSException *exception) {
        (void)exception;
    }
    if ([SADCore shouldBlockPresentation:viewControllerToPresent]) {
        if (completion) {
            completion();
        }
        return;
    }
    BOOL isAd = [SADCore shouldBlockViewController:viewControllerToPresent];
    %orig(viewControllerToPresent, isAd ? NO : flag, completion);
}

%end

%hook UINavigationController

- (void)pushViewController:(UIViewController *)viewController animated:(BOOL)animated {
    BOOL isAd = [SADCore shouldBlockViewController:viewController];
    %orig(viewController, isAd ? NO : animated);
}

%end

%hook UIApplication

- (BOOL)openURL:(NSURL *)url {
    if ([SADCore shouldBlockAdJump]) {
        return NO;
    }
    return %orig;
}

- (void)openURL:(NSURL *)url
        options:(NSDictionary<UIApplicationOpenExternalURLOptionsKey, id> *)options
completionHandler:(void (^)(BOOL success))completion {
    if ([SADCore shouldBlockAdJump]) {
        if (completion) {
            completion(NO);
        }
        return;
    }
    %orig(url, options, completion);
}

%end

%hook SKStoreProductViewController

- (void)loadProductWithParameters:(NSDictionary *)parameters
                  completionBlock:(void (^)(BOOL, NSError *))block {
    if ([SADCore shouldBlockAdJump]) {
        if (block) {
            block(NO, nil);
        }
        return;
    }
    %orig(parameters, block);
}

%end

%hook CMMotionManager

- (void)startAccelerometerUpdates {
    if ([SADCore shouldBlockMotion]) {
        return;
    }
    %orig;
}

- (void)startAccelerometerUpdatesToQueue:(NSOperationQueue *)queue
                             withHandler:(CMAccelerometerHandler)handler {
    if ([SADCore shouldBlockMotion]) {
        return;
    }
    %orig(queue, handler);
}

- (void)startDeviceMotionUpdatesToQueue:(NSOperationQueue *)queue
                            withHandler:(CMDeviceMotionHandler)handler {
    if ([SADCore shouldBlockMotion]) {
        return;
    }
    %orig(queue, handler);
}

- (void)startGyroUpdatesToQueue:(NSOperationQueue *)queue
                    withHandler:(CMGyroHandler)handler {
    if ([SADCore shouldBlockMotion]) {
        return;
    }
    %orig(queue, handler);
}

%end

%hook WKWebView

- (WKNavigation *)loadRequest:(NSURLRequest *)request {
    @try {
        CMCCLog(@"wkwebview load %@", request.URL.absoluteString);
        if ([CMCCAdBlock shouldBlockURL:request.URL]) {
            CMCCLog(@"wkwebview BLOCK %@", request.URL.absoluteString);
            return nil;
        }
    } @catch (NSException *exception) {
        (void)exception;
    }
    return %orig;
}

- (WKNavigation *)loadHTMLString:(NSString *)string baseURL:(NSURL *)baseURL {
    @try {
        CMCCLog(@"wkwebview loadHTML base=%@ len=%lu", baseURL.absoluteString, (unsigned long)string.length);
    } @catch (NSException *exception) {
        (void)exception;
    }
    return %orig;
}

%end

%hook UIWebView

- (void)loadRequest:(NSURLRequest *)request {
    @try {
        CMCCLog(@"uiwebview load %@", request.URL.absoluteString);
        if ([CMCCAdBlock shouldBlockURL:request.URL]) {
            CMCCLog(@"uiwebview BLOCK %@", request.URL.absoluteString);
            return;
        }
    } @catch (NSException *exception) {
        (void)exception;
    }
    %orig;
}

%end

%hook UIAccelerometer

- (void)setDelegate:(id<UIAccelerometerDelegate>)delegate {
    if ([SADCore shouldBlockMotion]) {
        return;
    }
    %orig(delegate);
}

%end

// 中国移动开屏广告的实际容器：CMCCStartContentView（覆盖在主窗口上的全屏视图）
%hook CMCCStartContentView

- (void)didMoveToWindow {
    %orig;
    if (self.window == nil) {
        return;
    }
    @try {
        CMCCLog(@"CMCCStartContentView didMoveToWindow -> hide presentation container chain");
        // 只隐藏开屏自己的呈现容器（一直到 UITransitionView 之前），不碰主窗口里的首页
        UIView *current = self;
        NSInteger guard = 0;
        while (current != nil && guard < 8) {
            UIView *parent = current.superview;
            if (parent == nil || [parent isKindOfClass:[UIWindow class]] ||
                [NSStringFromClass(parent.class) isEqualToString:@"UITransitionView"]) {
                break;
            }
            current.hidden = YES;
            current.alpha = 0.0;
            current.userInteractionEnabled = NO;
            current = parent;
            guard += 1;
        }
        // 不点击跳过，让 App 按自己的倒计时正常关闭开屏；仅定时再次确认隐藏，防止被恢复
        __weak typeof(self) weakSelf = self;
        const double delays[] = {0.3, 0.8, 1.5, 2.5};
        for (int index = 0; index < 4; index++) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delays[index] * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (strongSelf == nil || strongSelf.superview == nil) {
                    return;
                }
                UIView *view = strongSelf;
                NSInteger innerGuard = 0;
                while (view != nil && innerGuard < 8) {
                    UIView *parent = view.superview;
                    if (parent == nil || [parent isKindOfClass:[UIWindow class]] ||
                        [NSStringFromClass(parent.class) isEqualToString:@"UITransitionView"]) {
                        break;
                    }
                    if (!view.hidden || view.alpha > 0.02) {
                        view.hidden = YES;
                        view.alpha = 0.0;
                    }
                    view = parent;
                    innerGuard += 1;
                }
            });
        }
    } @catch (NSException *exception) {
        (void)exception;
    }
}

- (void)setAlpha:(CGFloat)alpha {
    %orig(0.0);
}

- (void)setHidden:(BOOL)hidden {
    %orig(YES);
}

- (void)layoutSubviews {
    %orig;
    self.hidden = YES;
    self.alpha = 0.0;
}

%end

%end

static BOOL CMCCPathExists(const char *path) {
    return path != NULL && access(path, F_OK) == 0;
}

static char CMCCLaunchMarkerPath[PATH_MAX];

%ctor {
    @autoreleasepool {
        // ============ 极早期阶段：只用 C 接口落盘，保证任何阶段崩溃都有迹可循 ============
        const char *home = getenv("HOME");
        if (home == NULL) {
            home = "/var/mobile";
        }
        char cacheDir[PATH_MAX];
        char logPath[PATH_MAX];
        char crashLogPath[PATH_MAX];
        char launchMarker[PATH_MAX];
        char safeModeMarker[PATH_MAX];
        char legacyLaunch[PATH_MAX];
        char legacySafeMode[PATH_MAX];
        char legacy2Launch[PATH_MAX];
        char legacy2SafeMode[PATH_MAX];
        snprintf(cacheDir, sizeof(cacheDir), "%s/Library/Caches", home);
        mkdir(cacheDir, 0755);
        snprintf(logPath, sizeof(logPath), "%s/CMCCNoAd.log", cacheDir);
        snprintf(crashLogPath, sizeof(crashLogPath), "%s/CMCCNoAd-crash.log", cacheDir);
        snprintf(launchMarker, sizeof(launchMarker), "%s/.CMCCNoAd3.launch", cacheDir);
        snprintf(safeModeMarker, sizeof(safeModeMarker), "%s/.CMCCNoAd3.safemode", cacheDir);
        snprintf(legacyLaunch, sizeof(legacyLaunch), "%s/.CMCCNoAd.launch", cacheDir);
        snprintf(legacySafeMode, sizeof(legacySafeMode), "%s/.CMCCNoAd.safemode", cacheDir);
        snprintf(legacy2Launch, sizeof(legacy2Launch), "%s/.CMCCNoAd2.launch", cacheDir);
        snprintf(legacy2SafeMode, sizeof(legacy2SafeMode), "%s/.CMCCNoAd2.safemode", cacheDir);
        strlcpy(CMCCLaunchMarkerPath, launchMarker, sizeof(CMCCLaunchMarkerPath));

        // 清理旧版本遗留的标记，避免被历史崩溃卡在安全模式里
        unlink(legacyLaunch);
        unlink(legacySafeMode);
        unlink(legacy2Launch);
        unlink(legacy2SafeMode);

        BOOL previousCrashed = CMCCPathExists(launchMarker);
        if (previousCrashed) {
            unlink(launchMarker);
            unlink(crashLogPath);
            rename(logPath, crashLogPath);
        }

        // 截断本次日志并先写一行纯 C 日志（不依赖 Objective-C 运行时）
        int earlyFD = open(logPath, O_WRONLY | O_CREAT | O_TRUNC, 0644);
        if (earlyFD >= 0) {
            const char *banner = "ctor: enter (raw)\n";
            ssize_t ignored = write(earlyFD, banner, strlen(banner));
            (void)ignored;
            close(earlyFD);
        }

        CMCCLogBegin([NSString stringWithUTF8String:logPath]);
        NSString *logPathObj = [NSString stringWithUTF8String:logPath];
        NSString *reportPath = [[logPathObj stringByDeletingLastPathComponent]
            stringByAppendingPathComponent:@"CMCCNoAd-urls.txt"];
        CMCCLogInstallCrashHandlers();
        CMCCLog(@"==== CMCCNoAd v1.7.3-debug ctor pid=%d bundle=%@ home=%s previousCrashed=%d ====",
                getpid(), [NSBundle mainBundle].bundleIdentifier, home, previousCrashed);

        // 无论如何都尝试读取上一次的崩溃日志（上次崩溃可能发生在更早一次启动里）
        NSString *previousLog = CMCCLogReadFile([NSString stringWithUTF8String:crashLogPath]);
        if (previousLog.length == 0 && previousCrashed) {
            previousLog = CMCCLogReadFile([NSString stringWithUTF8String:crashLogPath]);
        }

        // 安全模式：10 分钟内不再注入，避免反复闪退；每次启动都会弹提示
        struct stat safeInfo;
        if (stat(safeModeMarker, &safeInfo) == 0) {
            time_t now = time(NULL);
            if (now - safeInfo.st_mtime < 600) {
                CMCCLog(@"safe mode active (remaining %lds), skip injection",
                        (long)(600 - (now - safeInfo.st_mtime)));
                NSString *message = previousLog.length > 0
                    ? @"检测到上次启动异常退出，当前处于安全模式（10 分钟内不注入插件），本次不会去广告。崩溃日志已复制到剪贴板，直接粘贴发给开发者即可。"
                    : @"没有读到崩溃日志（可能上次崩溃发生在插件写入日志之前）。当前处于安全模式，本次不会注入。请把这张截图发给开发者，并告知越狱环境。";
                CMCCLogShowAlert(@"CMCCNoAd 安全模式", previousLog.length > 0 ? previousLog : message);
                if (previousLog.length == 0) {
                    // 无日志时也把上述说明复制到剪贴板
                    dispatch_async(dispatch_get_main_queue(), ^{
                        [UIPasteboard generalPasteboard].string = message;
                    });
                }
                return;
            }
            unlink(safeModeMarker);
        }

        if (previousCrashed) {
            FILE *fp = fopen(safeModeMarker, "w");
            if (fp != NULL) {
                fclose(fp);
            }
            CMCCLog(@"previous launch crashed within 5s, entering safe mode for 10 minutes");
            CMCCLogShowAlert(@"CMCCNoAd 检测到上次启动异常退出",
                             previousLog.length > 0 ? previousLog
                                 : @"没有读到上次的日志，说明崩溃发生在插件初始化之前。");
            return;
        }

        // 保留旧的崩溃日志文件，直到下一次崩溃时被覆盖
        FILE *markerFile = fopen(launchMarker, "w");
        if (markerFile != NULL) {
            fclose(markerFile);
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            unlink(CMCCLaunchMarkerPath);
            CMCCLog(@"launch marker cleared (stable 5s)");
        });

        @try {
            CMCCLog(@"step: check eligible process");
            if (![SADCore isEligibleProcess]) {
                CMCCLog(@"not eligible, exit");
                unlink(launchMarker);
                return;
            }
            CMCCLog(@"step: %%init hooks");
            %init(CMCCNoAdHooks);
            CMCCLog(@"step: SADCore install");
            [SADCore install];
            CMCCLog(@"step: CMCCAdBlock install");
            [CMCCAdBlock install];
            CMCCLog(@"step: ctor finished");

            // 调试横幅：确认插件是否真的注入成功，并显示网络层统计
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                CMCCLog(@"after 2s: seen=%ld blocked=%ld",
                        (long)[CMCCAdBlock seenCount], (long)[CMCCAdBlock blockedCount]);
                NSString *status = [NSString stringWithFormat:
                    @"CMCCNoAd 1.7.3 调试版已注入\n网络层: 见到 %ld 个请求 / 拦截 %ld 个\n控制器层: %@",
                    (long)[CMCCAdBlock seenCount],
                    (long)[CMCCAdBlock blockedCount],
                    [SADCore shared].config.blockControllers ? @"开" : @"关"];
                [SADCore showDebugBanner:status];
            });

            // 10 秒后自动把网络诊断报告写入剪贴板：App 弹窗会被开屏 Controller 一起关掉，所以不用弹窗
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10.0 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                NSString *report = [CMCCAdBlock diagnosticText];
                // 追加关键日志：控制器出现记录 / 拦截匹配 / tick 扫描（用来找开屏页面类名）
                NSString *rawLog = CMCCLogReadFile(logPathObj);
                NSMutableArray<NSString *> *kept = [NSMutableArray array];
                NSArray<NSString *> *needles = @[@"appear", @"shouldBlock", @"hide", @"dismiss",
                                                 @"tick", @"skip", @" top=", @"windows=", @"scan ", @"wins=", @"monitor "];
                for (NSString *line in [rawLog componentsSeparatedByString:@"\n"]) {
                    for (NSString *needle in needles) {
                        if ([line containsString:needle]) {
                            [kept addObject:line];
                            break;
                        }
                    }
                }
                if (kept.count > 220) {
                    kept = [[kept subarrayWithRange:NSMakeRange(kept.count - 220, 220)] mutableCopy];
                }
                NSString *combined = [NSString stringWithFormat:@"%@\n==== 控制器日志（最后 220 条关键行）====\n%@",
                                      report, [kept componentsJoinedByString:@"\n"]];
                CMCCLog(@"10s diagnostic:\n%@", report);
                [combined writeToFile:reportPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
                [UIPasteboard generalPasteboard].string = combined;
                CMCCLog(@"diagnostic copied to pasteboard (%lu chars)", (unsigned long)combined.length);
                NSString *banner = [NSString stringWithFormat:
                    @"CMCCNoAd 1.7.3\n诊断日志已复制到剪贴板\n见到 %ld 个请求 / 拦截 %ld 个\n切到微信长按粘贴发我",
                    (long)[CMCCAdBlock seenCount], (long)[CMCCAdBlock blockedCount]];
                [SADCore showDebugBanner:banner];
            });
        } @catch (NSException *exception) {
            CMCCLog(@"ctor exception %@: %@", exception.name, exception.reason);
        }
    }
}
