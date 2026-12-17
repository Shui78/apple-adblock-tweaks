//
//  CMCCLog.h
//  CMCCNoAd
//
//  调试日志：写入 App 沙盒 Library/Caches/CMCCNoAd.log，
//  同时输出到系统日志（NSLog）。若上次启动崩溃，下次启动会弹出日志提示。
//

#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

NS_ASSUME_NONNULL_BEGIN

/// 开始记录本次启动的日志。logPath 传入后以覆盖方式写入。
void CMCCLogBegin(NSString *logPath);

/// 写入一行日志（线程安全，立即 flush）。
void CMCCLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);

/// 读取文件内容（日志过大时只保留末尾约 64KB）。
NSString * _Nullable CMCCLogReadFile(NSString *path);

/// 安装未捕获异常与信号处理器，崩溃时尽量把信息写入日志。
void CMCCLogInstallCrashHandlers(void);

/// 在屏幕顶部弹出可复制日志的提示框（内部自动切到主线程并延迟执行）。
void CMCCLogShowAlert(NSString *title, NSString *detail);

NS_ASSUME_NONNULL_END

#ifdef __cplusplus
}
#endif
