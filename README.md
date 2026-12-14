# BFG 电量校准

> 九号电摩电量参数校准工具 · Android + iOS
> 第三方工具，与九号官方无关。请只在自己的车辆或已获授权的车辆上使用。

<p>
  <img alt="version" src="https://img.shields.io/badge/version-5.0.37-blue">
  <img alt="android" src="https://img.shields.io/badge/Android-12%2B-brightgreen">
  <img alt="ios" src="https://img.shields.io/badge/iOS-16%2B-lightgrey">
  <img alt="license" src="https://img.shields.io/badge/license-Apache--2.0-blue">
</p>

---

## 下载

前往 **[Releases](../../releases)** 页面下载。两个平台共用同一个 Release，
Android 和 iOS 的安装包都在里面。

### Android

| 安装包 | 适用设备 | 说明 |
| --- | --- | --- |
| `BFGCalibration_*_universal-release.apk` | 全部设备 | **推荐**，通用包 |
| `BFGCalibration_*_arm64-v8a-release.apk` | 64 位 ARM | 体积略小 |
| `BFGCalibration_*_armeabi-v7a-release.apk` | 32 位 ARM | 老旧机型 |

- Android 12（API 31）及以上
- 首次安装需允许「安装未知来源应用」
- 若已安装其他来源的同名应用，**请先卸载再安装**（签名不同无法覆盖）

### iOS

| 文件 | 说明 |
| --- | --- |
| `BFGCalibration_*_ios_unsigned.ipa` | **未签名**，需自行签名后安装 |

未签名 ipa 不能直接安装，三种方式任选：

**方式一：AltStore / SideStore**（免费，需 Apple ID，7 天重签一次）

1. 在电脑上安装 [AltStore](https://altstore.io/)，把 iPhone 连上
2. 把 ipa 传到手机，用 AltStore 打开并签名
3. 首次安装后在「设置 → 通用 → VPN与设备管理」里信任描述文件

**方式二：自己的开发者证书**（推荐长期使用）

```bash
# 用 Xcode 打开 ios/App/NinebotBFG.xcodeproj
# 在 Signing & Capabilities 里选择自己的 Team
# Product → Archive → Distribute App → Ad Hoc
```

**方式三：Apple Developer Program 企业证书**（需付费账号，可长期使用）

- iOS 16.0 及以上
- 首次启动需允许蓝牙权限

---

## 主要功能

| 功能 | 说明 |
| --- | --- |
| **车辆信息读取** | 蓝牙连接后核对序列号与车型 |
| **电量参数校准** | 读取、修改并写入电池容量参数 |
| **写前风控** | 写入前二次确认，写入后自动回读校验 |
| **配对凭证** | 密钥保存在系统安全存储，不上传 |
| **诊断导出** | 连接过程与回包可导出为 TXT，敏感信息自动脱敏 |
| **车辆备份** | 写参数前自动备份原值，支持回滚 |
| **容量基准分析** | 检测电压基准失配，解释续航偏差来源 |

---

## 使用前请知悉

> ⚠️ 本工具会通过蓝牙向车辆 BMS 写入电量参数，属于会改动车辆硬件状态的操作。

1. 仅在自己的车辆上使用，或在车主明确授权后使用。
2. 写入前务必完成备份，保留回滚能力。
3. 写入过程中保持车辆通电、蓝牙连接稳定，不要操作车辆。
4. 电量参数写入错误可能影响车辆续航显示与充放电策略，请谨慎设置数值。
5. 任何因使用本工具造成的车辆故障或损失，由使用者自行承担。

---

## 项目结构

```
.
├── app/                          Android 应用（Kotlin/Java）
│   └── src/main/assets/
│       └── bfg-calibration-flow.html   主要界面文件
├── Bcore/                        Android 虚拟环境（JNI / Dobby hook）
├── black-reflection/             反射加速
├── compiler/                     注解处理器
├── blackbox-gallery-stub/        图库占位模块
│
├── ios/                          iOS 工程
│   ├── Package.swift             Swift Package 定义
│   ├── Sources/
│   │   ├── BFGCore/              核心库：协议、加密、策略（25 个文件）
│   │   ├── BFGSimulator/         模拟器，用于测试
│   │   └── bfgdemo/              命令行 demo
│   ├── Tests/BFGCoreTests/       单元测试（11 个文件）
│   └── App/
│       ├── project.yml           XcodeGen 工程定义
│       └── NinebotBFG/           SwiftUI 应用
│           ├── ContentView.swift 主界面（逐页复刻 Android 的 HTML 原型）
│           ├── NinebotTheme.swift 主题与组件（色值取自 HTML 的 CSS 变量）
│           ├── BFGSession.swift  界面状态机 + BLE 编排
│           ├── BleTransport.swift CoreBluetooth 传输层
│           └── ...
├── tools/
│   └── make_ios_icon.py          由 Android 图标生成 iOS 1024 图标
│
├── docs/
│   ├── FIX-INTEGRITY-CHECK.md    Android 签名校验问题说明
│   └── ...
├── .github/workflows/
│   └── build-and-publish.yml     统一 CI：Android APK + iOS ipa → 同一个 Release
├── NOTICE.md                     来源与署名
└── LICENSE                       Apache-2.0
```

---

## 自行构建

### Android

**环境**：JDK 21、Android SDK 35、NDK `29.0.13846066`

```bash
cp release-signing.properties.example release-signing.properties
# 编辑，填入自己的 keystore 路径、口令、别名
./gradlew :app:assembleRelease
```

产物：`app/build/outputs/apk/release/`

> 运行时签名白名单由构建脚本从 keystore 自动读取并注入，无需手改代码。
> 未配置 keystore 时构建直接失败，避免产出无法启动的包。

### iOS

**环境**：macOS、Xcode 15+、XcodeGen

```bash
cd ios
swift test                          # 跑核心层单元测试

cd App
xcodegen generate                   # 生成 NinebotBFG.xcodeproj
open NinebotBFG.xcodeproj
```

在 Xcode 里选择自己的 Team 后即可真机运行。

命令行构建未签名 ipa：

```bash
cd ios/App
xcodebuild build \
  -project NinebotBFG.xcodeproj \
  -scheme NinebotBFG \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO
```

---

## CI 发布

只有一个工作流 `build-and-publish.yml`，手动触发。

| Job | 平台 | 产出 |
| --- | --- | --- |
| `android` | ubuntu-latest | 3 个 APK，签名校验通过 |
| `ios` | macos-15 | 142 个单元测试 + 1 个未签名 ipa |
| `release` | ubuntu-latest | 汇总两个平台的产物，发布同一个 Release |

两个平台并行构建，最后由 `release` job 统一发布。

**为什么发布要收拢到一个 job**：如果 Android 和 iOS 各自发版，谁后跑谁的
Release 说明就会覆盖掉另一个平台的内容，assets 也可能被删。所以两个平台只
上传 artifact，由 `release` 一次性发布。

触发时可指定 `platforms`：`both` / `android` / `ios`。只发单平台时，Release
里会保留该平台当前已有的产物。

### Android Secrets

| Secret | 说明 |
| --- | --- |
| `RELEASE_KEYSTORE_BASE64` | keystore 文件的 base64 |
| `RELEASE_STORE_PASSWORD` | keystore 口令 |
| `RELEASE_KEY_ALIAS` | 密钥别名 |
| `RELEASE_KEY_PASSWORD` | 密钥口令 |

流程：构建 → 比对 `apksigner` 实际证书摘要与运行时白名单 → 上传 Release。
签名不一致时构建直接失败。

### iOS 说明

iOS 工作流在 GitHub 提供的 macOS runner 上运行，**不需要任何 secret**。
产出的 ipa 是未签名的，因为签名需要 Apple 开发者证书，不能放进公开仓库的 CI。

---

## 版本记录

### 5.0.37

**iOS**
- 界面按 Android 实际显示的 `bfg-calibration-flow.html` 逐页复刻
  - 顶部标题栏 + 内容区 + 底部三 tab（首页 / 车辆 / 设置）
  - 流程页：选择车辆 → 车辆已开机 → 准备配对/连接 → 连接中 →
    核对车辆信息 → 参数写入 → 写入确认 → 写入并回读 → 二次核对
  - 色值、圆角、间距取自 HTML 的 CSS 变量，与 Android 一致
- App 图标改为与 Android 一致的样式（由 `tools/make_ios_icon.py` 生成）
- 参数写入支持两个位置：计量模块（电压 + 容量）、仪表盘（仅电压，
  照搬 Android 的四项固件全匹配门槛）
- 已配对车辆可从钥匙串恢复，冷启动后直接连接

**Android**：本版无功能改动，仅版本号与 iOS 对齐

### 5.0.36

**Android**
- 修复正式发布包启动即弹「安装包完整性校验失败」
  - 原因：运行时白名单硬编码旧证书摘要，与 CI 实际签名不一致
  - 修复：白名单改为构建期从 release keystore 实时读取并注入
- CI 增加签名一致性强制校验

**iOS**
- 首次发布
- 核心层与 Android 共用协议实现，覆盖扫描、配对、读取、写入、回读、备份
- 修复 `NavigationView` → `NavigationStack`（避免 iPad 分栏错乱）
- 修复 `onChange` 废弃写法
- 补充 `NSBluetoothAlwaysUsageDescription` 等隐私权限声明

### 5.0.35

- 首个基于上游源码重新构建的版本

---

## 致谢

- 原作者：**极光枫叶good**（版本标识 `BFG-AuroraMapleGood-2026`）
- BlackBox 虚拟环境：niunaijun
- 来源与许可证细节见 [NOTICE.md](NOTICE.md)

---

## 许可证

[Apache License 2.0](LICENSE)

各子模块保留其原有许可与版权归属。
