# apple-adblock-tweaks

苹果软件去广告插件（Theos Tweak）编译仓库。

本仓库提供一套可直接编译的 iOS Tweak 模板，并内置 GitHub Actions 云端编译流程：推送代码后自动打包 `.deb`，无需本地配置 Theos 环境。

## 目录结构

```
.
├── .github/workflows/build.yml   # GitHub Actions 编译流程
├── Makefile                      # Theos 编译配置
├── control                       # deb 包信息（名称 / 版本 / 依赖）
├── Tweak.x                       # 插件源码（Logos / Objective-C++）
└── AdBlockTweaks.plist           # 注入目标 App 的 Bundle ID 过滤器
```

## 云端编译（推荐）

1. 修改 `Tweak.x` 和 `AdBlockTweaks.plist` 后推送到 `main` 分支
2. 打开仓库的 **Actions** → **Build Tweak** → 等待构建完成
3. 在构建记录页面底部的 **Artifacts** 下载 `AdBlockTweaks-rootless.zip`
4. 解压得到 `.deb` 安装包

也可以手动触发：**Actions** → **Build Tweak** → **Run workflow**。

## 本地编译

先安装 [Theos](https://github.com/theos/theos)（macOS 需安装 `ldid`）：

```bash
# macOS
brew install ldid xz
export THEOS=~/theos
git clone --recursive https://github.com/theos/theos.git $THEOS
git clone --depth 1 https://github.com/theos/sdks.git $THEOS/sdks

# 编译 rootless 包（iOS 15+，Dopamine / palera1n）
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless

# 编译 rootful 包（checkra1n / unc0ver 等有根越狱）
unset THEOS_PACKAGE_SCHEME
make package FINALPACKAGE=1
```

产物位于 `packages/` 目录。

## 适配其他 App

1. 用 `frida-ps -U`、`otool -l` 或 Filza 查看目标 App 的 Bundle ID
2. 把 Bundle ID 加入 `AdBlockTweaks.plist` 的 `Bundles` 数组
3. 在 `Tweak.x` 的 `%hook` 中添加对应的去广告逻辑（可参考目标 App 的类名与方法名）

## 安装

- **rootless**：使用 TrollStore、Sileo、Zebra、Filza 安装 `.deb`
- **rootful**：使用 Sileo、Zebra、Filza 安装 `.deb`
- 安装后重启目标 App 生效

## 免责声明

本项目仅用于学习与个人研究，请勿用于商业用途。使用本插件产生的任何风险由使用者自行承担。
