# Glow 构建与分发

## 环境

- Flutter **3.50.0**（本地路径通常为 `~/development/flutter-sdk-3.50.0/flutter`）。
  PATH 里若是更旧的 SDK，依赖解析会失败。
- Android：compileSdk / targetSdk 37，minSdk 26；Gradle / AGP / Kotlin 版本见 `android/`。
- iOS：Xcode 正常版本即可；本机没有开发证书时用 `--no-codesign` 验证编译。
- 多语言生成物（`lib/l10n/app_localizations*.dart`）不入库，
  **`flutter test` / `flutter analyze` 之前必须先跑 `./tool/i18n/gen.sh`**。

## 发布构建

```bash
./tool/build_release.sh
```

脚本会先生成多语言代码、清理旧产物、按架构分包构建，对包体做守卫（单包 >30MB 直接报错，
防止不小心打回通用包），并核对每个产物的签名证书。

## 正式签名

release 包用 `android/upload-keystore.jks` 签名，这是应用的**唯一身份**：Android 靠签名证书
识别「同一个应用」，上架后不能更换，换了就等于发了一个新应用。

**密钥库和口令都不入库。** `android/key.properties`（口令）和 `android/*.jks`（密钥库）
都在 `.gitignore` 里，只存在于你的本机。

### key.properties

```properties
storePassword=<密钥库口令>
keyPassword=<密钥口令>
keyAlias=glow
storeFile=upload-keystore.jks
SIGNING_SHA256=<正式证书的 SHA-256 指纹，不带冒号>
```

- `storeFile` 是相对 `android/` 的路径。
- `SIGNING_SHA256` 不是机密（上架时商店也会要求填），`build_release.sh` 用它核对每个 APK
  确实是正式证书签的。大小写都可以，脚本会统一按小写比对。
- 口令不要带尖括号，也不要有行尾空格。

Glow 正式证书的 SHA-256 指纹（上架时商店会要求填写）：

```
D9:67:D5:54:A0:56:E2:5D:A0:AA:04:2A:6A:BA:8F:5F:74:01:5D:D0:92:BB:0F:BC:73:32:AB:C4:82:FE:29:BA
```

### 自己核对一个包的签名

```bash
$ANDROID_HOME/build-tools/36.0.0/apksigner verify --print-certs <包路径>.apk
```

输出里的 `Signer #1 certificate DN` 应该是 `CN=Glow, OU=Glow, O=Glow, …`。
如果是 `CN=Android Debug`，这个包就是 debug 签名的，不能对外发布。

### 保护机制

`android/app/build.gradle` 在**没有密钥库时拒绝构建 release**，不会退回 debug 签名：

> 缺少正式签名：需要 android/key.properties 及其指向的密钥库文件。

debug / profile 构建不受影响。这样带 debug 签名的包不会被误当成正式包发出去——
一旦装到用户手机上，之后的正式包无法覆盖安装，只能卸载重装（会清掉本机数据）。

### 备份与换机器

密钥库丢失且没有备份 = 应用永久失去更新能力（只能通过商店的「密钥丢失」流程申诉）。

- 把 `android/upload-keystore.jks` 和 `android/key.properties` **一起**备份到安全的地方
  （密码管理器或加密盘）。两者缺一不可。
- 换机器时：把这两个文件放回 `android/` 下，执行 `chmod 600`，即可构建。

### 装过旧包的设备

在正式签名启用之前装过 Glow 的手机和模拟器，签的是 debug 证书，**无法覆盖安装**正式包。
处理方法：先在 App 里导出 ZIP 备份 → 卸载 → 安装正式包 → 导入备份。

## 多语言代码（gen-l10n）

`lib/l10n/app_*.arb` 是唯一事实来源；`lib/l10n/app_localizations*.dart` 是
`flutter gen-l10n` 的生成物，**已加入 `.gitignore`，不入库**。

因此克隆仓库后第一次构建/测试前必须先生成：

```bash
./tool/i18n/gen.sh
```

脚本会先校验 17 个 ARB 与英文模板的 key / 占位符 / 复数类别一致
（`tool/i18n/check_arb.py`），再调用 `flutter gen-l10n`。

什么时候会自动生成、什么时候不会：

| 命令 | 是否自动生成 |
|---|---|
| `flutter pub get` | ✅ 检测到 `l10n.yaml` 会生成 |
| `flutter build apk` | ✅ 会生成 |
| `flutter test` | ❌ **不会** |
| `flutter analyze` | ❌ **不会** |

所以本地跑测试、IDE 里看 analyze，或者 CI 跑 analyze/test 之前，都要显式执行一次
`./tool/i18n/gen.sh`（`build_release.sh` 已经内置了这一步）。

改了 ARB 之后同样重新生成一次；只改 ARB 不生成，代码里读到的还是旧文案。

## 为什么必须按架构分包

Flutter 为每个 CPU 架构各编译一份 `libflutter.so` + `libapp.so`。不打分包时，三种架构全塞进一个 APK：

| 包类型 | 大小 | 说明 |
|---|---|---|
| 通用包 | 60MB | 用户设备只用到 1/3，其余是浪费 |
| arm64-v8a | 22MB | 绝大多数现代安卓机 |
| armeabi-v7a | 20MB | 32 位老机器 |
| x86_64 | 23MB | 模拟器 / x86 平板 |

## 分发方式

**直接分发 APK**：按设备架构给对应的包。绝大多数手机是 `arm64-v8a`。

**上架应用商店**：改用 AAB，商店会自动按设备下发，不需要手动挑包。

```bash
~/development/flutter-sdk-3.50.0/flutter/bin/flutter build appbundle --release
```

## 通过 GitHub Release 分发

签名只在你的本机完成，CI 不会拿到密钥库。流程：

```bash
./tool/build_release.sh              # 构建并用正式证书签名、核对
./tool/publish_release.sh v1.0.0     # 逐个核对证书后上传到 GitHub Release
```

`publish_release.sh` 会拒绝上传任何不是 `SIGNING_SHA256` 所对应证书签名的包。
上传前会要求本机 `gh` 已登录，且 `origin` 指向 GitHub 仓库。

## CI

`.github/workflows/ci.yml` 在每次 push / PR 上：

1. 生成多语言代码；
2. `flutter analyze`（只把 error 当失败）与 `flutter test`；
3. 以 `GLOW_CI_SKIP_SIGNING=1` 编译一次 release，确认 Dart/资源能编过。

CI 产物不带任何发布签名，不可分发。本地构建没有密钥库时仍然会直接失败，
这是刻意设计（避免打出 debug 签名的「正式包」）。

## 注意

- 生成物不入库，见上方「多语言代码」；缺失时 `flutter test` 会直接报
  `Error when reading 'lib/l10n/app_localizations.dart'`。
- **不要**在 `android/app/build.gradle` 里手写 `splits { abi { ... } }`。
  Flutter 的 Gradle 插件会自己注入 `ndk.abiFilters`，手写 splits 会与之冲突，
  构建直接失败。分包必须通过 `flutter build apk --split-per-abi` 触发。
- 构建产物在 `build/app/outputs/flutter-apk/`。

## 已知的体积构成（arm64 包，22MB）

| 部分 | 大小 | 能否再减 |
|---|---|---|
| `libflutter.so` | 11.3MB | 不能，Flutter 引擎 |
| `libapp.so` | 8.9MB | 不能，编译后的 Dart 代码 |
| `classes.dex` | 2.0MB | 有限 |
| 字体（InterTight + DMSans） | 0.8MB | 可裁 0.4MB，但会破坏字形特性，暂不动 |

## 已移除的依赖

以下 4 个包在全项目零引用，已从 `pubspec.yaml` 删除：

- `camera` —— 拍照实际走 `image_picker`，这个插件完全多余
- `geocoding` —— 有 `geolocator` 就够
- `cached_network_image` —— 数据全在本地的 App 不需要
- `screenshot` —— 无引用
