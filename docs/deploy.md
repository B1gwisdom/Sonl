# Sonl 安卓真机打包与部署（D5）

> 负责人：D  
> 状态：文档与脚本已就绪；实际打包/安装/FTP 提交需等 B/C 完成并在用户确认后执行。

## 1. 环境（来自 `docs/development.md`）

| 工具 | 路径 / 版本 |
|---|---|
| Flutter | 3.47.2 stable（`D:\Flutter\bin\flutter.bat`） |
| JDK | jdk-26 |
| adb | `D:\AndroidStudio\SDK\platform-tools\adb.exe` |
| 服务端 | Dart shelf，`0.0.0.0:8080` |

真机要求：Android 8.0（API 26）及以上，手机与电脑同网段；校园网 AP 隔离时改用手机热点。

## 2. 服务端启动（A 负责代码，D 只验证连通）

```powershell
cd server
dart pub get
dart run bin/server.dart
# 若 A 提供 run.ps1，可 .\run.ps1
```

防火墙放行（管理员 PowerShell）：

```powershell
New-NetFirewallRule -DisplayName "Sonl 8080" -Direction Inbound -Protocol TCP -LocalPort 8080 -Action Allow
```

健康检查：

```powershell
curl.exe --noproxy "*" http://<电脑IP>:8080/api/health
```

## 3. 客户端打包（D 执行）

```powershell
cd app
flutter clean
flutter pub get
flutter analyze
flutter build apk --release --dart-define=API_BASE=http://<电脑IP>:8080
```

产物：`app/build/app/outputs/flutter-apk/app-release.apk`

签名：优先使用 `app/android/key.properties` + keystore（不入库）；若签名未就绪，先用 `flutter build apk --debug` 保底，并在报告中如实说明。  
包体目标 ≤80MB；过大时追加 `--split-per-abi`。

## 4. 真机安装与验证

```powershell
D:\AndroidStudio\SDK\platform-tools\adb.exe devices
D:\AndroidStudio\SDK\platform-tools\adb.exe install -r app\build\app\outputs\flutter-apk\app-release.apk
```

> 执行 adb 前须经用户确认；本任务当前只准备文档，不主动连接设备。

验证顺序：

1. 登录 demo1 / demo2（口令 `123456`）；
2. 单聊互发，确认 ack 与实时到达；
3. 群聊三端广播与未读角标；
4. 断网重开历史仍在；
5. 搜索关键字并点击定位；
6. 4 处 Rive 动画逐一点验；
7. 杀进程重开仍保持登录态。

## 5. 演示网络方案（首选手机热点）

1. 手机开热点；
2. 电脑连接该热点；
3. 电脑执行 `ipconfig` 记录热点网段 IP；
4. 用该 IP 重新打包 APK（或 B 提供服务器设置页覆盖地址）；
5. 手机浏览器打开 `http://<电脑IP>:8080/api/health` 确认返回 200；
6. 演示前群里发一条消息确认三端互通。

兜底：提前录 3 分钟完整链路视频，放桌面同一文件夹。

## 6. 换 IP 重打

API 地址由 `--dart-define=API_BASE=...` 注入，WS 地址自动派生。更换网络后必须重新执行第 3 步打包，不要改代码里的常量。

## 7. 提交包（D7）

```powershell
# 仓库根目录
powershell -ExecutionPolicy Bypass -File tool\package.ps1
```

脚本会先 `flutter clean`，再压缩 `app/`、`server/`、`docs/`、`README.md`、`LICENSE`、`.gitignore`，并排除 `memory/`、`.git/`、`build/`、`.dart_tool/`、`key.properties`、`*.jks`、`server/data/*.db`。

FTP 上传信息（来自考查方案）：

- 主机：`172.16.3.242`
- 账号/目录：`upload_2907 / upload_2907`
- 路径：`SW1005/教学班/`
- 内容：源码压缩包 + 报告电子版（Word/PDF）

> 上传前需用户确认；上传后回读文件列表并截图留档。

## 8. 排障

| 现象 | 处理 |
|---|---|
| 手机连不上电脑 | 同网段 → health 检查 → 防火墙 → 手机热点 |
| 模拟器连不上 localhost | 用 `http://10.0.2.2:8080` |
| Rive 不播放/黑块 | 检查 `pubspec.yaml` 的 `assets/rive/`、状态机名、输入名 |
| `flutter build apk` 失败 | `flutter doctor --android-licenses`，按报错补 SDK/NDK |
| 后台收不到通知 | Android 13+ 通知权限；演示用应用内横幅保底 |
