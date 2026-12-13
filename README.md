# Kanto Tactics iOS App (iPhone Duo 折叠屏原生适配版)

将网页版宝可梦自走棋 [Kanto Tactics](https://einoow.com/kanto-tactics) 封装为原生 SwiftUI (`WKWebView`) iOS 应用，使用 **Xcode 27 / iOS 27.1+ SDK** 云端自动构建未签名 `.ipa`，专为 **iPhone Duo** 折叠屏（5.4" 外屏 + 7.6" 内屏）深度优化。

## iPhone Duo 核心适配特性

- **Xcode 27 / iOS 27.1+ SDK 编译**：彻底告别旧版 SDK 在 7.6 英寸内屏上的黑边兼容模式，原生无黑边铺满展开大屏。
- **原生动态窗口与折叠连续性**：移除已废弃的 `UIRequiresFullScreen`，完整声明 `UIApplicationSceneManifest` 与全四方向支持，支持外屏折叠（`466×678`）↔ 内屏展开（`626×890` / `890×626`）及 Split View 无缝动态切换。
- **开合自动重排防黑屏**：监听窗口几何尺寸与 `horizontalSizeClass` 变化，防抖同步 WebGL 画布 `resize`，解决折叠/展开瞬间画布短暂白/黑屏或按钮错位问题。
- **外屏 / 内屏独立缩放记忆**：自动识别「外屏 / 紧凑」与「内屏展开」状态，各自独立记住你的最佳缩放比例（`85%` / `92%` / `100%` / `110%`）。
- **挖孔 / 灵动岛安全区保护**：智能避让内/外屏摄像头挖孔与安全区，支持一键切换「原生铺满避让」与「安全区边框」。
- **原生游戏手感**：禁用误触双指缩放与长按预览、边缘手势二次确认防误退桌面、原生 Taptic Engine 拖拽震动反馈、支持 Apple Pencil (USB-C)、屏幕常亮与 Cookie/LocalStorage 存档持久化。

## 云端打包 `.ipa`

1. 推送代码到 GitHub，触发 `.github/workflows/build-ipa.yml`（运行于 `xcode-27` Apple Silicon 跑道）。
2. 在 **Actions -> Build iOS IPA -> Artifacts** 下载 `KantoTactics-iOS-IPA.zip` 并解压得到 `KantoTactics.ipa`。

## 安装到 iPhone Duo / iPhone / iPad

- **巨魔商店（TrollStore）**：直接导入安装。
- **Sideloadly / AltStore / SideStore / 爱思助手**：使用个人 Apple ID 签名安装。
