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

%group CMCCNoAdHooks

%hook UIViewController

- (void)viewWillAppear:(BOOL)animated {
    BOOL isAd = NO;
    @try {
        isAd = [SADCore shouldBlockViewController:self];
        if (isAd) {
            // 在首帧绘制前先把广告控制器隐藏，避免闪现
            [SADCore hideBlockedViewController:self];
        }
    } @catch (NSException *exception) {
        (void)exception;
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

%ctor {
    @autoreleasepool {
        // 崩溃自保护：
        // 1) 注入前写入 launch 标记，稳定运行 3 秒后删除；
        // 2) 若下次启动时标记仍在，说明上次注入后 3 秒内发生了崩溃；
        // 3) 此时进入安全模式：30 分钟内不再注入任何 Hook，保证 App 能正常打开。
        NSFileManager *fileManager = [NSFileManager defaultManager];
        NSString *cacheDirectory = [NSHomeDirectory()
            stringByAppendingPathComponent:@"Library/Caches"];
        [fileManager createDirectoryAtPath:cacheDirectory
               withIntermediateDirectories:YES
                                attributes:nil
                                     error:nil];
        NSString *launchMarker = [cacheDirectory stringByAppendingPathComponent:@".CMCCNoAd.launch"];
        NSString *safeModeMarker = [cacheDirectory stringByAppendingPathComponent:@".CMCCNoAd.safemode"];

        NSDate *safeModeUntil = nil;
        if ([fileManager fileExistsAtPath:safeModeMarker]) {
            NSDictionary *attributes = [fileManager attributesOfItemAtPath:safeModeMarker error:nil];
            NSDate *started = attributes[NSFileModificationDate];
            if (started != nil) {
                safeModeUntil = [started dateByAddingTimeInterval:1800.0];
            }
            if (safeModeUntil == nil || [safeModeUntil timeIntervalSinceNow] <= 0) {
                [fileManager removeItemAtPath:safeModeMarker error:nil];
            }
        }
        if (safeModeUntil != nil && [safeModeUntil timeIntervalSinceNow] > 0) {
            [fileManager removeItemAtPath:launchMarker error:nil];
            return;
        }

        if ([fileManager fileExistsAtPath:launchMarker]) {
            // 上次启动异常退出：写入安全模式标记，本次不注入
            [fileManager removeItemAtPath:launchMarker error:nil];
            [fileManager createFileAtPath:safeModeMarker contents:[NSData data] attributes:nil];
            return;
        }

        [fileManager createFileAtPath:launchMarker contents:[NSData data] attributes:nil];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [[NSFileManager defaultManager] removeItemAtPath:launchMarker error:nil];
        });

        @try {
            if (![SADCore isEligibleProcess]) {
                [fileManager removeItemAtPath:launchMarker error:nil];
                return;
            }
            %init(CMCCNoAdHooks);
            [SADCore install];
            [CMCCAdBlock install];
        } @catch (NSException *exception) {
            (void)exception;
        }
    }
}
