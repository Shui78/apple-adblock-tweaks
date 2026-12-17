#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// ============================================================
// AdBlockTweaks —— 苹果软件去广告插件模板
//
// 使用方式：
//   1. 在 AdBlockTweaks.plist 中填写要注入的目标 App 的 Bundle ID
//   2. 在下方 %hook 中按需添加去广告逻辑
//   3. 推送到 GitHub 后 Actions 会自动编译，产物在 Artifacts 中下载
// ============================================================

// 全局开关，后续可改为读取偏好设置（NSUserDefaults / Cephei）
static BOOL const kAdBlockEnabled = YES;

%group AdBlockTweaks

%hook UIApplication

- (void)applicationDidBecomeActive:(id)application {
    %orig;
    if (!kAdBlockEnabled) {
        return;
    }
    // TODO: 在此添加去广告逻辑
}

%end

%end

%ctor {
    %init(AdBlockTweaks);
}
