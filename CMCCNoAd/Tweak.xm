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
#import "SADCore.h"
#import "CMCCAdBlock.h"
#import "CMCCLog.h"
#include <unistd.h>
#include <stdlib.h>
#include <limits.h>
#include <sys/stat.h>
#include <string.h>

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

%hook UIAccelerometer

- (void)setDelegate:(id<UIAccelerometerDelegate>)delegate {
    if ([SADCore shouldBlockMotion]) {
        return;
    }
    %orig(delegate);
}

%end

%end

static BOOL CMCCPathExists(const char *path) {
    return path != NULL && access(path, F_OK) == 0;
}

static char CMCCLaunchMarkerPath[PATH_MAX];

%ctor {
    @autoreleasepool {
        // 日志与崩溃自保护。路径用 C 接口拼装，尽量保证任何阶段都能先落盘一行日志。
        const char *home = getenv("HOME");
        if (home == NULL) {
            home = "/var/mobile";
        }
        char cacheDir[PATH_MAX];
        char logPath[PATH_MAX];
        char crashLogPath[PATH_MAX];
        char launchMarker[PATH_MAX];
        char safeModeMarker[PATH_MAX];
        snprintf(cacheDir, sizeof(cacheDir), "%s/Library/Caches", home);
        mkdir(cacheDir, 0755);
        snprintf(logPath, sizeof(logPath), "%s/CMCCNoAd.log", cacheDir);
        snprintf(crashLogPath, sizeof(crashLogPath), "%s/CMCCNoAd-crash.log", cacheDir);
        snprintf(launchMarker, sizeof(launchMarker), "%s/.CMCCNoAd.launch", cacheDir);
        snprintf(safeModeMarker, sizeof(safeModeMarker), "%s/.CMCCNoAd.safemode", cacheDir);
        strlcpy(CMCCLaunchMarkerPath, launchMarker, sizeof(CMCCLaunchMarkerPath));

        BOOL previousCrashed = CMCCPathExists(launchMarker);
        if (previousCrashed) {
            unlink(launchMarker);
            unlink(crashLogPath);
            rename(logPath, crashLogPath);
        }

        CMCCLogBegin([NSString stringWithUTF8String:logPath]);
        CMCCLogInstallCrashHandlers();
        CMCCLog(@"==== CMCCNoAd ctor pid=%d bundle=%@ home=%s previousCrashed=%d ====",
                getpid(), [NSBundle mainBundle].bundleIdentifier, home, previousCrashed);

        NSString *previousLog = previousCrashed
            ? CMCCLogReadFile([NSString stringWithUTF8String:crashLogPath])
            : nil;

        // 安全模式：30 分钟内不再注入，但每次启动都弹上次崩溃日志
        struct stat safeInfo;
        if (stat(safeModeMarker, &safeInfo) == 0) {
            time_t now = time(NULL);
            if (now - safeInfo.st_mtime < 1800) {
                CMCCLog(@"safe mode active, skip injection");
                if (previousLog.length > 0) {
                    CMCCLogShowAlert(@"CMCCNoAd 上次启动崩溃日志（安全模式中）", previousLog);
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
            CMCCLog(@"previous launch crashed within 5s, entering safe mode for 30 minutes");
            if (previousLog.length > 0) {
                CMCCLogShowAlert(@"CMCCNoAd 检测到上次启动异常退出", previousLog);
            }
            return;
        }

        // 没有崩溃记录，清掉过期的崩溃日志
        unlink(crashLogPath);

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
        } @catch (NSException *exception) {
            CMCCLog(@"ctor exception %@: %@", exception.name, exception.reason);
        }
    }
}
