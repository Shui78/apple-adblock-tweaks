//
//  CMCCLog.m
//  CMCCNoAd
//

#import "CMCCLog.h"
#import <UIKit/UIKit.h>
#import <pthread.h>
#import <signal.h>
#import <fcntl.h>
#import <unistd.h>
#import <stdio.h>

static FILE *CMCCLogFile = NULL;
static int CMCCLogFD = -1;
static CFTimeInterval CMCCLogStartTime = 0;
static pthread_mutex_t CMCCLogLock = PTHREAD_MUTEX_INITIALIZER;

static CFTimeInterval CMCCTimeNow(void) {
    return CFAbsoluteTimeGetCurrent();
}

void CMCCLogBegin(NSString *logPath) {
    pthread_mutex_lock(&CMCCLogLock);
    if (CMCCLogFile != NULL) {
        fclose(CMCCLogFile);
        CMCCLogFile = NULL;
    }
    CMCCLogFD = -1;
    CMCCLogStartTime = CMCCTimeNow();
    if (logPath.length > 0) {
        CMCCLogFile = fopen(logPath.fileSystemRepresentation, "a");
        if (CMCCLogFile != NULL) {
            CMCCLogFD = fileno(CMCCLogFile);
            setvbuf(CMCCLogFile, NULL, _IONBF, 0);
        }
    }
    pthread_mutex_unlock(&CMCCLogLock);
}

void CMCCLog(NSString *format, ...) {
    if (format == nil) {
        return;
    }
    va_list arguments;
    va_start(arguments, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:arguments];
    va_end(arguments);

    CFTimeInterval elapsed = CMCCTimeNow() - CMCCLogStartTime;

    pthread_mutex_lock(&CMCCLogLock);
    if (CMCCLogFile != NULL) {
        fprintf(CMCCLogFile, "[%8.3f] %s\n", elapsed, message.UTF8String);
        fflush(CMCCLogFile);
    }
    pthread_mutex_unlock(&CMCCLogLock);

    NSLog(@"[CMCCNoAd] %@", message);
}

NSString *CMCCLogReadFile(NSString *path) {
    if (path.length == 0) {
        return nil;
    }
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (data.length == 0) {
        return nil;
    }
    // 只保留末尾约 64KB，避免弹窗内容过大
    const NSUInteger limit = 64 * 1024;
    if (data.length > limit) {
        data = [data subdataWithRange:NSMakeRange(data.length - limit, limit)];
    }
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    return text;
}

#pragma mark - 崩溃捕获

static void CMCCUncaughtExceptionHandler(NSException *exception) {
    NSString *info = [NSString stringWithFormat:
        @"!!! UNCAUGHT EXCEPTION %@: %@\ncallStack:\n%@",
        exception.name,
        exception.reason,
        [exception.callStackSymbols componentsJoinedByString:@"\n"]];
    CMCCLog(@"%@", info);
}

static void CMCCHandleSignal(int signalNumber) {
    char buffer[128];
    int length = snprintf(buffer, sizeof(buffer), "\n!!! SIGNAL %d received\n", signalNumber);
    if (CMCCLogFD >= 0 && length > 0) {
        (void)write(CMCCLogFD, buffer, (size_t)length);
    }
    signal(signalNumber, SIG_DFL);
    raise(signalNumber);
}

void CMCCLogInstallCrashHandlers(void) {
    NSSetUncaughtExceptionHandler(&CMCCUncaughtExceptionHandler);
    int signals[] = {SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGTRAP};
    for (size_t index = 0; index < sizeof(signals) / sizeof(signals[0]); index++) {
        signal(signals[index], CMCCHandleSignal);
    }
}

#pragma mark - 日志弹窗

static UIViewController *CMCCTopViewController(void) {
    UIApplication *application = [UIApplication sharedApplication];
    UIWindow *window = nil;
    for (UIWindow *candidate in application.windows) {
        if (candidate.isKeyWindow) {
            window = candidate;
            break;
        }
    }
    if (window == nil) {
        window = application.windows.firstObject;
    }
    UIViewController *top = window.rootViewController;
    NSInteger depth = 0;
    while (top.presentedViewController != nil && depth < 6) {
        top = top.presentedViewController;
        depth++;
    }
    return top;
}

static void CMCCPresentAlert(NSString *title,
                             NSString *message,
                             NSString *copyText,
                             BOOL autoCopy) {
    if (autoCopy && copyText.length > 0) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [UIPasteboard generalPasteboard].string = copyText;
            CMCCLog(@"log copied to pasteboard (%lu chars)", (unsigned long)copyText.length);
        });
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        UIViewController *top = CMCCTopViewController();
        if (top == nil) {
            CMCCLog(@"cannot show alert: no top view controller");
            return;
        }
        UIAlertController *alert =
            [UIAlertController alertControllerWithTitle:title
                                                message:message
                                         preferredStyle:UIAlertControllerStyleAlert];
        if (copyText.length > 0) {
            [alert addAction:[UIAlertAction actionWithTitle:@"复制日志"
                                                      style:UIAlertActionStyleDefault
                                                    handler:^(__unused UIAlertAction *action) {
                [UIPasteboard generalPasteboard].string = copyText;
            }]];
        }
        [alert addAction:[UIAlertAction actionWithTitle:@"好"
                                                  style:UIAlertActionStyleCancel
                                                handler:nil]];
        [top presentViewController:alert animated:YES completion:nil];
    });
}

void CMCCLogShowAlert(NSString *title, NSString *detail) {
    if (detail.length == 0) {
        detail = @"（没有读取到日志内容；可能插件在写入日志前就已被系统终止）";
    }
    NSString *tail = detail;
    if (tail.length > 1500) {
        tail = [tail substringFromIndex:tail.length - 1500];
    }
    NSString *message = [NSString stringWithFormat:
        @"日志已复制到剪贴板，直接粘贴发送即可。\n\n（末尾日志）\n%@", tail];
    CMCCPresentAlert(title, message, detail, YES);
}

void CMCCLogShowNotice(NSString *title, NSString *message, NSString *copyText) {
    CMCCPresentAlert(title, message, copyText, NO);
}
