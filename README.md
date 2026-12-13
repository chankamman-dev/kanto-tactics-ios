# Kanto Tactics iOS App

将网页版宝可梦自走棋 [Kanto Tactics](https://einoow.com/kanto-tactics) 封装为原生 SwiftUI (`WKWebView`) iOS 应用，并通过 GitHub Actions 云端自动构建未签名 `.ipa`。

## 功能特性

- **锁定横屏全屏**：自动隐藏状态栏与底部 Home 条，提供更大自走棋棋盘视野
- **游戏级触控优化**：禁用边缘返回手势、回弹滚动、误触文字选择与双击缩放
- **屏幕常亮**：进入游戏后自动保持屏幕常亮，退出后恢复
- **本地存档持久化**：完整保留 Cookie 与 LocalStorage，单人进度与登录状态不丢失
- **左上角隐藏工具栏**：半透明迷你按钮，支持一键刷新、返回主页、清除缓存
- **专属应用图标**：内置 1024×1024 高清应用图标与深色启动背景

## 云端打包 `.ipa`（Windows 可直接用）

1. 将本仓库推送到 GitHub（公开或私有仓库均可）。
2. 打开 GitHub 仓库的 **Actions** 页面，等待 `Build iOS IPA` 工作流运行完成（约 2~3 分钟）。
3. 在构建详情页底部的 **Artifacts** 下载 `KantoTactics-iOS-IPA.zip`，解压得到 `KantoTactics.ipa`。

## 安装到 iPhone / iPad

该 `.ipa` 为未签名包，可通过以下任意方式安装：

- **巨魔商店（TrollStore）**：直接导入安装（永久有效）
- **Sideloadly / AltStore / SideStore / 爱思助手**：使用个人 Apple ID 签名安装

## 本地 Mac 编译（可选）

如果你有 Mac 和 Xcode：

```bash
brew install xcodegen
xcodegen generate
open KantoTactics.xcodeproj
```
