# Sonl

基于 Flutter 的即时通信软件（广州软件学院 SW1005《Flutter 移动应用开发》期末考查项目）。

Sonl 由 Flutter 客户端与自建 WebSocket 服务端组成：登录后可与好友单聊、建群群聊，消息实时到达并带未读提示；聊天记录本地留存且可搜索；关键交互由原创 Rive 动画承载；界面采用统一的粉色系圆角卡片风格。

## 功能特性

- **账号**：注册、登录、自动登录、个人资料编辑
- **好友**：搜索用户、发送/处理好友申请、好友列表与在线状态
- **即时通信**：WebSocket 双向实时收发，断线自动重连、离线消息补拉
- **会话**：私聊、群聊（建群、邀请、退群）、发送状态与失败重发
- **消息提示**：未读角标、应用内横幅、系统通知
- **记录与搜索**：本地 SQLite 持久化，会话内/全局搜索、关键字高亮与定位
- **原创 Rive 动画**：登录成功、空状态、发送惊喜、通知铃铛 4 处状态机交互
- **主题样式**：统一色板与组件库、深色模式、小屏适配

## 技术栈

| 端 | 技术 |
|---|---|
| 客户端 | Flutter · Riverpod · go_router · dio · web_socket_channel · sqflite · Rive |
| 服务端 | Dart · shelf · shelf_web_socket · sqlite3 · JWT |
| 平台 | Android 8.0+（真机部署演示） |

## 仓库结构

```
Sonl/
├─ app/            # Flutter 客户端（开发中）
├─ server/         # Dart WebSocket 服务端（开发中）
├─ docs/           # 需求文档等
├─ development.md  # 统一开发文档（架构 / 协议契约 / 规范）
├─ timeline.md     # 逐日时间线与每日验收
├─ steps.md        # 项目总览与进度索引
├─ steps_server.md / steps_core.md / steps_chat.md / steps_extras.md
└─ README.md
```

## 文档导航

| 文档 | 内容 |
|---|---|
| [docs/requirements.md](docs/requirements.md) | 需求文档：评分映射、功能/非功能需求、页面清单、验收清单 |
| [development.md](development.md) | 开发文档：目录结构、启动方式、通信契约、边界、规范、排障 |
| [timeline.md](timeline.md) | 逐日时间线：每日目标、分工、集成检查点、新手手册 |
| [steps.md](steps.md) | 总览：阶段、分部索引、里程碑 |
| steps_server / core / chat / extras | 四部分各自的可执行步骤清单 |

## 团队分工

| 部分 | 职责 |
|---|---|
| A 服务端与通信 | WebSocket 网关、鉴权、消息路由、离线补拉、落库、部署脚本 |
| B 框架与账号 | 工程骨架、主题与组件库、登录注册、个人页、好友/会话/群列表页 |
| C 聊天核心 | WS 客户端、会话页、私聊/群聊收发、未读提示、输入中/已读 |
| D 记录搜索 + Rive + 部署 + 报告 | 本地持久化与搜索、原创 Rive 资产与集成、安卓打包、报告 |

## 开发进度

- [x] 需求文档、统一开发文档、四份分部步骤、逐日时间线
- [x] 通信协议草案（REST / WebSocket 帧 / 数据表）
- [ ] 契约冻结（`docs/protocol.md`）
- [ ] 服务端骨架与账号接口
- [ ] 客户端骨架与单聊链路
- [ ] 群聊、消息提示、本地记录与搜索
- [ ] 原创 Rive 动画集成
- [ ] 安卓真机部署与验收
- [ ] 综合报告与提交

## 快速开始（源码落地后补充）

```powershell
# 服务端
cd server; dart pub get; dart run bin/server.dart

# 客户端（模拟器）
cd app; flutter pub get; flutter run --dart-define=API_BASE=http://10.0.2.2:8080
```

## 许可

见 [LICENSE](LICENSE)。
