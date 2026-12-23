# Sonl

基于 Flutter 的即时通信软件。

Sonl 由 Flutter 客户端与自建 WebSocket 服务端组成：登录后可与好友单聊、建群群聊，消息实时到达并带未读提示；聊天记录本地留存且可搜索；关键交互由原创 Rive 动画承载；界面采用统一的粉色系圆角卡片风格。

> 当前进度（2026-12-23）：服务端 A0~A5 + A3b 已完成并通过 80 项测试；客户端已完成 B/C/D 在 D1~D3 范围的集成（B0~B5 + B7 初版、C0~C4 初版、D0~D3），`flutter test` 75 项通过；B6/B7 完整打磨、C5~C7、D4~D7、A6/A7 待做。详细进度见 [docs/steps.md](docs/steps.md)。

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
├─ app/            # Flutter 客户端（B/C/D，D1~D3 范围已集成）
├─ server/         # Dart WebSocket 服务端（A0~A5 + A3b 已完成，A6/A7 待开始）
├─ docs/           # 全部项目文档（入口见 docs/index.md）
├─ README.md
└─ LICENSE
```

## 文档导航

完整文档总目录（每篇讲什么、给谁看、维护人、是否默认必读）见 **[docs/index.md](docs/index.md)**。最常用的入口：

| 文档 | 内容 |
|---|---|
| [docs/agent-context.md](docs/agent-context.md) | Agent/新人最小入口：当前状态、目录地图、任务路由表、常用命令 |
| [docs/steps.md](docs/steps.md) | 实施清单总览：当前进度、待办、里程碑、归档索引 |
| [docs/requirements.md](docs/requirements.md) | 需求文档：评分映射、功能/非功能需求、页面清单、验收清单 |
| [docs/protocol.md](docs/protocol.md) | 通信协议与数据模型（冻结，唯一真相源） |
| [docs/development.md](docs/development.md) | 开发文档：目录结构、启动方式、接口边界、规范、排障 |
| [docs/plan.md](docs/plan.md) | 逐日排期与每日计划 |
| [docs/handbook.md](docs/handbook.md) | 协作与演示手册 |
| [docs/require.docx](docs/require.docx) | 课程期末考查方案原件 |

## 团队分工

| 部分 | 职责 |
|---|---|
| A 服务端与通信 | WebSocket 网关、鉴权、消息路由、离线补拉、落库、部署脚本 |
| B 框架与账号 | 工程骨架、主题与组件库、登录注册、个人页、好友/会话/群列表页 |
| C 聊天核心 | WS 客户端、会话页、私聊/群聊收发、未读提示、输入中/已读 |
| D 记录搜索 + Rive + 部署 + 报告 | 本地持久化与搜索、原创 Rive 资产与集成、安卓打包、报告 |

## 开发进度

- [x] 需求文档、统一开发文档、四份分部步骤、逐日时间线
- [x] 通信协议冻结（`docs/protocol.md`，含 REST / WebSocket 帧 / 数据表）
- [x] 服务端 A0~A5 + A3b：账号鉴权、WS 网关、单聊、群聊、好友 REST、已读回执与 seed（`dart test` 80 项通过）
- [ ] 服务端 A6/A7：局域网部署与联调、加固日志与演示保障
- [x] 客户端 D1~D3 范围集成：框架账号（B0~B5 + B7 初版）、聊天核心（C0~C4 初版，真实 WS + 单聊/群聊 + 未读提示）、本地记录与搜索（D0~D2）、4 个 Rive 资产编译通过（D3）；`flutter test` 75 项通过
- [ ] 客户端后续：B6/B7 完整打磨、C5~C7、D4 Rive 四处集成
- [ ] 安卓真机打包（D5）、验收自测（D6）、报告与提交（D7）

## 快速开始

```powershell
# 服务端（A0~A5 + A3b 已可用）
cd server; dart pub get; dart run bin/server.dart
cd server; dart run tool/seed.dart   # 幂等 seed：demo1/2/3，口令 123456

# 客户端（D1~D3 范围已可运行）
cd app; flutter pub get; flutter run --dart-define=API_BASE=http://10.0.2.2:8080
```

## 许可

见 [LICENSE](LICENSE)。
