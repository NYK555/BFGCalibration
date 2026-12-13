# 修复记录

## 2026-12-13：安装包完整性校验失败

### 现象

官方 Release（v5.0.35）安装后启动，立即弹出：

> 安装包完整性校验失败
> 当前安装包不是由本工具正式证书签名，可能已被重新打包或篡改。
> 为保护车辆参数，工具已停止运行。请卸载当前版本，并通过正式发布渠道重新获取。

点「退出」后进程结束，无法使用。

### 原因

`app/src/main/java/com/bfgtools/calibration/core/AppIntegrity.java` 在启动时把
APK 的实际签名证书 SHA-256 与硬编码的白名单比对，不一致即判定为篡改并退出：

```java
private static final String RELEASE_CERT_SHA256 =
        "51882e171f7e99c72f9a44dbf47788f3896110db1dec36d4bd6078ca6b7b08d0";
```

而 CI 用 `RELEASE_KEYSTORE_BASE64` secret 注入的 release keystore 实际证书是：

| 项目 | 值 |
| --- | --- |
| 源码白名单 | `51882e171f7e99c72f9a44dbf47788f3896110db1dec36d4bd6078ca6b7b08d0` |
| v5.0.35 发布包实际签名 | `2e7ff9a5de11a5acdcd5b1a2af00f3a26ef2de929f6d9520a22c3aa654a2305a` |

两者不一致，所以 **所有用该 keystore 签出的正式包都会在启动时被自己拦下**。
开发者本地用 Android Studio 跑的是 debug 构建，`BuildConfig.DEBUG` 分支直接放行，
因此该问题在开发阶段完全不可见；CI 的 `Verify signing` 步骤也只确认签名合法，
没有与白名单比对。

### 修复

**1. 白名单改为构建期注入（`app/build.gradle`）**

不再把摘要写死在 Java 里，而是在 Gradle 配置阶段读取实际使用的 release keystore：

- 存在 `release-signing.properties` → 取其中 `keyAlias` 对应证书的 SHA-256
- 不存在 → 回退到环境变量 `RELEASE_CERT_SHA256`
- 两者都没有 → 留空

读到的值通过 `buildConfigField` 注入为 `BuildConfig.RELEASE_CERT_SHA256`。

**2. `AppIntegrity.java` 支持注入值**

- 白名单来源改为 `BuildConfig.RELEASE_CERT_SHA256`
- 支持多值（数组形式），支持带冒号/大写形式的摘要
- 白名单为空时直接拒绝（fail-closed），避免「留空即放行」的安全退化
- `BuildConfig.DEBUG` 放行逻辑保持不变

**3. CI 增加一致性校验（`.github/workflows/android-release.yml`）**

`Verify signing of release APKs` 步骤现在会把 `apksigner` 输出的实际证书摘要
与 `BuildConfig.RELEASE_CERT_SHA256` 比对，不一致直接让构建失败。
这样即使将来更换 keystore 而忘记同步，也会在发布前暴露，而不是让用户装到打不开的包。

### 效果

- 白名单永远与签名证书一致，不会再出现发布包自锁
- 更换 keystore 只需更新 GitHub Secrets，无需改代码
- 第三方篡改/重新打包的包仍然会被拒绝，安全边界不变

## 签名密钥

本仓库的 release 签名使用独立 keystore，对应 GitHub Secrets：

| Secret | 内容 |
| --- | --- |
| `RELEASE_KEYSTORE_BASE64` | `BFGCalibration-release.p12` 的 base64 |
| `RELEASE_STORE_PASSWORD` | keystore 口令 |
| `RELEASE_KEY_ALIAS` | `bfg-calibration` |
| `RELEASE_KEY_PASSWORD` | key 口令 |

证书信息：CN=BFG Calibration, O=NYK555, OU=Release；RSA 4096；有效期 30 年。

**该 keystore 一旦丢失，后续版本将无法覆盖安装（签名不一致），必须妥善备份。**
