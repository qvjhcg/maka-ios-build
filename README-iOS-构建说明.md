# 玛卡之声社区 iOS 构建说明

本目录是基于 `https://makazs.xyz/open-source/` 提供的 Flutter 0.5.0 源码，为 iOS（iPhone X ~ iPhone 14）准备的构建工程。

## 环境说明

- iOS 应用必须在 **macOS + Xcode** 上编译，当前 Linux 沙箱无法直接产出 IPA。
- 因此采用 **GitHub Actions 的 macOS 运行器（macos-14）** 来构建，已配置好工作流 `.github/workflows/build-ios.yml`。
- 目标机型：iPhone X ~ iPhone 14，最低系统版本设为 **iOS 12.0**。

## 已做的修改

1. 修复 `lib/screens/voice.dart` 中麦克风权限逻辑：原代码重复调用 `hasPermission()` 但从未真正请求授权，导致 iOS 上语音功能不可用。现改为调用 `requestPermission()`。
2. 工作流中自动向 `Info.plist` 写入 `NSMicrophoneUsageDescription`（麦克风用途说明）和 WebView 混合内容网络例外。
3. 添加 GitHub Actions 工作流，自动补齐 `ios/` 平台目录、编译并打包为未签名 IPA。

## 如何构建（两种方法）

### 方法一：本地有 macOS + Flutter

```bash
cd maka-ios-build
flutter pub get
flutter create --platforms=ios .
# 编辑 ios/Runner/Info.plist 添加 NSMicrophoneUsageDescription
flutter build ios --release --no-codesign
# 打包 IPA
mkdir -p Payload && cp -R build/ios/iphoneos/Runner.app Payload/
zip -qry maka-community-0.5.0-ios.ipa Payload
```

### 方法二：使用 GitHub Actions（推荐，无需本地 Mac）

1. 在 GitHub 新建一个仓库（例如 `maka-ios`）。
2. 把本目录所有文件上传到仓库（包括隐藏的 `.github` 目录）。
3. 进入仓库的 **Actions** 页面，找到「构建 iOS IPA（玛卡之声社区）」。
4. 点击 **Run workflow** 手动触发。
5. 等待构建完成（约 5~15 分钟），在本次运行的 **Artifacts** 中下载 `maka-community-ios-unsigned`。
6. 解压得到 `maka-community-0.5.0-ios.ipa`。

> 也可以通过推送 `ios-*` 标签触发构建，例如 `git tag ios-0.5.0 && git push origin ios-0.5.0`。

## 关于安装（重要）

工作流产出的是 **未签名 IPA**，因为 GitHub Actions 没有你的 Apple 签名证书。安装方式：

- **AltStore / Sideloadly / 爱思助手**：用免费 Apple ID 对 IPA 进行自签名后安装到手机（免费 Apple ID 签名的 App 7 天需重签一次）。
- 若你有 **Apple Developer 账号（$99/年）**，可用自己的证书和描述文件签名，从而通过 TestFlight 或 App Store 分发，且签名有效期更长。

若需要我帮你改成「带签名」的工作流（产出可直接 TestFlight 的 IPA），请提供：
- Apple Developer Team ID
- 签名证书（.p12）及密码
- 描述文件（.mobileprovision）
并把它们作为 GitHub Secrets 配置，我可以相应修改工作流。

## 已知限制

- 发帖/私信/群聊/小社区聊天室均已接入系统相册选图（`image_picker`），
  并统一走 `/api/upload/media` 上传（见 `lib/api_base.dart` 的 `uploadMedia`）。
  iOS 所需的 `NSPhotoLibraryUsageDescription` / `NSCameraUsageDescription` /
  `NSMicrophoneUsageDescription` 已由 `.github/workflows/build-ios.yml` 自动写入 Info.plist，
  无需再手动填写图片 URL。
- 小程序 WebView 使用 `WKWebView`，iOS 12+ 均支持。
- 本构建未经 App Store 审核，请勿用于商业分发。
