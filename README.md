# BFG 电量校准

> 九号电摩电量参数校准工具（Android）
> 第三方工具，与九号官方无关。请只在自己的车辆或已获授权的车辆上使用。

<p>
  <img alt="version" src="https://img.shields.io/badge/version-5.0.36-blue">
  <img alt="android" src="https://img.shields.io/badge/Android-12%2B-brightgreen">
  <img alt="license" src="https://img.shields.io/badge/license-Apache--2.0-lightgrey">
</p>

---

## 下载

前往 **[Releases](../../releases/latest)** 页面下载最新版本。

| 安装包 | 适用设备 | 说明 |
| --- | --- | --- |
| `universal-release.apk` | 全部设备 | **推荐**，通用包 |
| `arm64-v8a-release.apk` | 64 位 ARM | 体积略小 |
| `armeabi-v7a-release.apk` | 32 位 ARM | 老旧机型 |

**安装要求**

- Android 12（API 31）及以上
- 首次安装需允许「安装未知来源应用」
- 若已安装其他来源的同名应用，**请先卸载再安装**（签名不同无法覆盖）

---

## 主要功能

- **车辆信息读取** — 蓝牙连接后核对序列号与车型
- **电量参数校准** — 读取、修改并写入电池容量参数
- **写前风控** — 写入前二次确认，写入后自动回读校验
- **配对凭证** — 密钥保存在系统安全存储，不上传
- **诊断导出** — 连接过程与回包可导出为 TXT，敏感信息自动脱敏
- **车辆备份** — 写参数前自动备份原值，支持回滚

---

## 使用前请知悉

> ⚠️ 本工具会通过蓝牙向车辆 BMS 写入电量参数，属于会改动车辆硬件状态的操作。

1. 仅在自己的车辆上使用，或在车主明确授权后使用。
2. 写入前务必完成备份，保留回滚能力。
3. 写入过程中保持车辆通电、蓝牙连接稳定，不要操作车辆。
4. 电量参数写入错误可能影响车辆续航显示与充放电策略，请谨慎设置数值。
5. 任何因使用本工具造成的车辆故障或损失，由使用者自行承担。

---

## 目录结构

```
.
├── app/                        应用代码：界面、蓝牙通信、写入逻辑
│   └── src/main/assets/
│       └── bfg-calibration-flow.html   主要界面文件
├── Bcore/                      BlackBox 虚拟环境（JNI / Dobby hook）
├── black-reflection/           反射加速
├── compiler/                   注解处理器
├── blackbox-gallery-stub/      图库占位模块
├── docs/
│   ├── FIX-INTEGRITY-CHECK.md  签名校验问题说明
│   ├── PUBLISH_TO_GITHUB.md    发布流程
│   └── UPSTREAM_HISTORY.md     上游来源
├── .github/workflows/          CI：构建 + 签名校验 + 发布
├── NOTICE.md                   来源与署名
└── LICENSE                     Apache-2.0
```

---

## 自行构建

**环境要求**：JDK 21、Android SDK 35、NDK `29.0.13846066`

```bash
# 1. 准备签名配置
cp release-signing.properties.example release-signing.properties
# 编辑该文件，填入自己的 keystore 路径、口令和别名

# 2. 构建
./gradlew :app:assembleRelease
```

产物位于 `app/build/outputs/apk/release/`。

> 运行时签名白名单由构建脚本从 keystore 自动读取并注入，无需手动修改代码。
> 未配置 keystore 时构建会直接失败，避免产出无法启动的包。

---

## CI 发布

`.github/workflows/android-release.yml` 为手动触发，需要以下仓库 Secrets：

| Secret | 说明 |
| --- | --- |
| `RELEASE_KEYSTORE_BASE64` | keystore 文件的 base64 |
| `RELEASE_STORE_PASSWORD` | keystore 口令 |
| `RELEASE_KEY_ALIAS` | 密钥别名 |
| `RELEASE_KEY_PASSWORD` | 密钥口令 |

流程：构建 → 比对 `apksigner` 实际证书摘要与运行时白名单 → 上传 GitHub Release。
签名不一致时构建直接失败。

---

## 版本记录

### 5.0.36

- **修复**：正式发布包启动即弹「安装包完整性校验失败」的问题
  - 原因：运行时白名单硬编码了旧证书摘要，与 CI 实际签名不一致
  - 修复：白名单改为构建期从 release keystore 实时读取并注入
- **加固**：CI 增加签名一致性强制校验，不一致则构建失败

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
