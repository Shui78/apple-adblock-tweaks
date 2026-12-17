# apple-adblock-tweaks

苹果软件去广告插件（Theos Tweak）仓库，按插件分目录管理，根目录用 Theos aggregate 统一编译。

## 插件列表

| 目录 | 插件 | 包名 | 目标 App | 说明 |
| --- | --- | --- | --- | --- |
| `CMCCNoAd/` | 中国移动去开屏广告 | `com.shui78.cmccnoad` | 中国移动（手机营业厅）`cn.10086.app` | 拦截开屏广告接口 + 自动跳过开屏 + 防摇一摇跳转 |

## CMCCNoAd：中国移动去开屏广告

针对中国移动（手机营业厅）App 的三层去广告方案：

1. **网络层**：通过 `NSURLProtocol` 拦截开屏广告接口，让请求直接失败，App 拿不到广告素材：
   - `/biz-orange/DN/init/startInit`
   - `/biz-orange/DN/explorePage/getAdverList`
   - `/biz-orange/DN/emotionMarket`
   - `/ngpsie/psieappaiddsdkserver/merger/getFeatureAndInferRule`（`h.app.coc.10086.cn`，开屏广告 SDK 特性开关）
   - `/zapi/app_common/homeWelcome/welcome.do`（`m.sd.10086.cn`）
2. **控制器层**：Hook `UIViewController`，在 `viewWillAppear` 首帧绘制前把广告控制器隐藏，`viewDidAppear` 后隐藏并延迟关闭，避免与 App 自身转场冲突
3. **交互层**：启动后 12 秒内自动点击「跳过 / Skip」、把占屏大图/视频设为透明、禁用摇一摇（加速度计/陀螺仪）并拦截广告跳转

### 安装

从 Releases 下载对应架构的 `.deb`，用 Filza / Sileo / Zebra 安装后重启 App 即可：

| 越狱环境 | 选择文件 |
| --- | --- |
| rootless（Dopamine、palera1n rootless，存在 `/var/jb`） | `*_iphoneos-arm64.deb` |
| rootful（unc0ver、Taurine、checkra1n） | `*_iphoneos-arm.deb` |

### 巨魔（TrollStore）注入

插件已内置 `MSHookMessageEx` 的 runtime 实现，不再依赖 `CydiaSubstrate`，可直接用于巨魔注入：

1. 用 TrollFools 等工具把 `CMCCNoAd.dylib` 注入中国移动 App 的 IPA；
2. 用 TrollStore 安装注入后的 IPA；
3. 启动 App 即可生效（不需要越狱）。

### 配置（可选）

配置文件路径：`/var/mobile/Library/Preferences/com.shui78.cmccnoad.plist`

```bash
# 关闭网络层拦截（只保留 UI 层跳过）
defaults write com.shui78.cmccnoad BlockNetworkAds -bool false

# 关闭整个插件
defaults write com.shui78.cmccnoad Enabled -bool false

# 打开调试日志
defaults write com.shui78.cmccnoad VerboseLog -bool true
```

完整键位：`Enabled`、`AutoSkip`、`BlockControllers`、`MaskAdContent`、`HotStart`、`BlockShake`、`BlockAdJump`、`BlockNetworkAds`、`LaunchWindow`、`ExtraKeywords`、`DisabledBundles`、`EnabledBundles`。修改后需彻底杀掉 App 重新打开。

### 本地编译

```bash
# 安装 Theos 后（macOS / Linux）
export THEOS=~/theos

# rootless（默认）
make package

# rootful
make package SCHEME=
```

产物位于 `CMCCNoAd/packages/`。

## 致谢与许可

- UI 层跳过逻辑基于 [darenni86-svg/SplashAdKiller](https://github.com/darenni86-svg/SplashAdKiller)（MIT），许可证见 `LICENSES/SplashAdKiller-LICENSE`
- 网络层接口清单参考 [zirawell/R-Store](https://github.com/zirawell/R-Store) 与 [deezertidal/shadowrocket-rules](https://github.com/deezertidal/shadowrocket-rules) 的公开规则

## 免责声明

本项目仅用于学习与个人研究，请勿用于商业用途。使用本插件可能违反目标 App 的服务条款，风险由使用者自行承担。

## 调试版排查说明（v1.5.0~debug）

- 每次启动会把日志写入 App 沙盒 `Library/Caches/CMCCNoAd.log`（含纯 C 写入的 `ctor: enter (raw)` 首行，用于区分「dylib 没加载」和「加载后崩溃」）。
- 启动约 2 秒后会弹出红色横幅「CMCCNoAd 1.5 调试版已注入」，并显示网络层统计（见到多少请求、拦截多少）。
- 网络层会记录所有经过 `NSURLProtocol` 的 `10086` 域名请求（`seen ...`）；若日志里没有 `seen` 行但开屏还在，说明该 App 的请求不经过 `NSURLProtocol`（例如 WKWebView 或自研网络栈）。
- 调试版不再沿用旧版的 `.CMCCNoAd.launch/.safemode` 标记，改为 `.CMCCNoAd2.*`，避免历史崩溃残留把插件卡在安全模式。
- 若连续崩溃，再次打开会进入 10 分钟安全模式并弹窗显示上次日志（同时复制到剪贴板）。
- 附带两个最小化探针 dylib（`CMCCProbeA.dylib` 纯 C 构造、`CMCCProbeB.dylib` Objective-C 构造），用于判断巨魔注入环境本身是否兼容。
