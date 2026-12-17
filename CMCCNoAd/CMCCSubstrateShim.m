//
//  CMCCSubstrateShim.m
//  CMCCNoAd
//
//  用 Objective-C runtime 自行实现 MSHookMessageEx，
//  使 dylib 不再依赖 CydiaSubstrate，从而可由巨魔（TrollStore / TrollFools）直接注入。
//

#import <Foundation/Foundation.h>
#import <objc/runtime.h>

__attribute__((used))
void MSHookMessageEx(Class _class, SEL sel, IMP imp, IMP *result) {
    if (result != NULL) {
        *result = NULL;
    }
    if (_class == Nil || sel == NULL || imp == NULL) {
        return;
    }

    Method method = class_getInstanceMethod(_class, sel);
    if (method == NULL) {
        return;
    }

    IMP original = method_getImplementation(method);
    const char *types = method_getTypeEncoding(method);
    if (types == NULL) {
        return;
    }

    // 如果方法是继承自父类的，先在本类里添加覆盖，避免改动父类 或 其它子类。
    if (!class_addMethod(_class, sel, imp, types)) {
        method_setImplementation(method, imp);
    }

    if (result != NULL) {
        *result = original;
    }
}

__attribute__((used))
void MSHookFunction(void *symbol, void *hook, void **result) {
    if (result != NULL) {
        *result = NULL;
    }
    (void)symbol;
    (void)hook;
}
