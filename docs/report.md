# Sonl 即时通信软件期末考查综合报告（D 汇总初稿）

| 项目 | 内容 |
|---|---|
| 课程 | SW1005 Flutter 移动应用开发 |
| 学期 | 2026-2027 学年第一学期 |
| 团队 | 4 人：A 服务端与通信 / B 客户端框架与账号 / C 聊天核心交互 / D 记录搜索 + Rive + 部署 + 报告 |
| 报告状态 | 初稿：D 部分已写，A/B/C 章节待供稿补齐 |
| 提交要求 | 报告电子版 + `flutter clean` 后源码包 → FTP `172.16.3.242` / `upload_2907` / `SW1005/教学班/` |

> 说明：凡标注 `【待填：…】` 的位置需对应负责人补充，不得由 D 代写或臆造。

---

## 1. 项目概述

Sonl 是一款基于 Flutter 的即时通信应用，采用 Flutter 客户端 + 自建 Dart WebSocket 服务端架构。团队四人分工完成账号体系、好友/群聊、实时消息、未读提示、本地记录与搜索、原创 Rive 动画、安卓真机部署与综合报告。

课程要求覆盖：Dart/Flutter 基础与状态管理、事件与手势、动画、网络编程、安卓调试部署，并**必须引入自定义 Rive 动画文件**实现个性化交互。本项目以 `docs/protocol.md` v1.0 为冻结契约，保证四部分并行开发。

**评分对应**：及时通信 10（A）、页面 10（B）、安卓部署 10（D）、私聊群聊与提示 10（C）、记录搜索 10（D）、Rive 10（D）、样式 10（B）、综合报告 10（D 汇总）、工作量 20（全员）。

## 2. 架构设计

```mermaid
flowchart LR
  subgraph Client[Flutter 客户端]
    UI[features/* 页面] --> Riverpod[Riverpod Provider]
    Riverpod --> Repo[Repository]
    Repo --> Api[dio REST]
    Repo --> WS[WebSocket 客户端]
    Repo --> Local[(sqflite 本地库)]
    UI --> Rive[原创 Rive 动画组件]
  end
  subgraph Server[Dart 服务端]
    Rest[shelf REST 路由] --> Service[业务 Service]
    Gateway[WS 网关] --> Service
    Service --> DB[(SQLite)]
  end
  Api --> Rest
  WS --> Gateway
```

分层约定：客户端 `core/` 为公共层，`data/` 为数据层，`features/` 按功能拆分；服务端 `rest/` 与 `ws/` 只做校验与分发，业务集中在 `services/`。目录边界见 `docs/development.md` §6。

## 3. 通信协议说明

【待填：A 供稿。建议覆盖：REST 统一信封、JWT 鉴权、WS 首帧 auth、msg.send/ack/new、心跳、离线补拉、clientMsgId 去重、seq 排序；引用 `docs/protocol.md` v1.0。】

## 4. 功能实现

### 4.1 账号、好友与页面（B）

【待填：B 供稿。页面清单：登录/注册/会话列表/联系人/添加好友/群列表/个人/设置；主题色板、组件库、深色模式。截图占位：`【待填：登录页截图】`、`【待填：会话列表截图】`。】

### 4.2 聊天核心与消息提示（C）

【待填：C 供稿。单聊/群聊收发、发送状态、未读角标、应用内横幅、系统通知、断线重连。截图占位：`【待填：私聊截图】`、`【待填：群聊与未读截图】`。】

### 4.3 本地持久化与搜索（D）

**实现位置**：`app/lib/data/local/`、`app/lib/data/repositories/local_message_repository.dart`、`app/lib/features/search/`。

- 三张本地表：`messages_local`、`conversations_local`、`contacts_local`；`client_msg_id` 作唯一键去重；消息按 `seq` 排序。
- 发送链路：本地先插入 `status=sending` → 收到 `msg.ack` 写入正式 `id/seq/createdAt` 并置 `sent` → 失败置 `failed` 可重发。
- 接收/补拉：`msg.new` 与 `afterSeq` 结果统一调用 `upsertFromServer`，`INSERT OR IGNORE` 避免重复。
- 分页：上滑按 `beforeSeq` 读本地库，不依赖网络；断网重开历史完整。
- 搜索：300ms 防抖；全局分组为消息/联系人/群聊；会话内只搜当前会话；关键字高亮；点击消息跳 `/chat/<convId>?msgId=<msgId>` 定位。
- 性能：关键字做 `%`/`_` 转义；结果按时间倒序并限制每组 50 条；目标 1 万条内 500ms。

截图占位：`【待填：全局搜索结果截图】`、`【待填：会话内搜索高亮截图】`。

### 4.4 服务端与通信（A）

【待填：A 供稿。截图占位：`【待填：服务端启动日志截图】`、`【待填：WS 帧调试截图】`。】

## 5. 原创 Rive 动画说明（D）

使用本机 OpenRive 0.2.14 从 blank 模板新建四个工程，图形、时间线、状态机、触发条件均为自定义，未使用官方/示例动画。每个文件包含 `idle` 循环时间线、`action` 一次性时间线、State Machine、trigger 输入与点击 listener。

| 文件 | 场景 | 状态机 | 触发输入 |
|---|---|---|---|
| `login_success.riv` | 登录成功 | `LoginSM` | `play` |
| `empty_state.riv` | 空状态 | `EmptySM` | `poke` |
| `send_delight.riv` | 发送惊喜 | `SendSM` | `burst` |
| `bell.riv` | 通知铃铛 | `BellSM` | `ring` |

原创证据：四个 `.riv` 均通过 OpenRive `diagnose_project`（`valid=true`、字节往返一致）；工程 ID、编辑器 URL、状态机/属性/时间线清单记录在 `docs/rive/rive-projects.json`；制作说明见 `docs/rive/README.md`。

截图占位：`【待填：OpenRive 工程分层截图】`、`【待填：四个动画运行截图】`。

## 6. 安卓部署与演示（D）

打包命令、签名、热点方案、防火墙、换 IP 重打与排障见 `docs/deploy.md`。实际结果待 B/C 完成后补：

- 【待填：release APK 文件大小与安装截图】
- 【待填：真机完整链路验证结果】
- 【待填：热点演示网络拓扑/IP】

## 7. 分工与工作量

| 部分 | 成员 | 主要交付 | 自评档位 |
|---|---|---|---|
| A 服务端与通信 | 【待填：姓名】 | WebSocket 网关、鉴权、消息路由、离线补拉、部署脚本 | 【待填】 |
| B 客户端框架与账号 | 【待填：姓名】 | 工程骨架、主题组件、登录注册、列表页 | 【待填】 |
| C 聊天核心交互 | 【待填：姓名】 | WS 客户端、会话页、收发、未读提示 | 【待填】 |
| D 记录搜索 + Rive + 部署 + 报告 | 【待填：姓名】 | 本地库与搜索、4 个原创 Rive、打包文档、报告整合 | 【待填】 |

工作量评分依据：提交记录、每日工作日志、答辩问题回答情况。D 的工作日志见 `docs/worklog_D.md`。

## 8. 个人总结反思（每人 300–500 字）

### A 【待填：姓名】

【待填：A 本人撰写】

### B 【待填：姓名】

【待填：B 本人撰写】

### C 【待填：姓名】

【待填：C 本人撰写】

### D 【待填：姓名】

本次负责 D 部分：聊天记录持久化与搜索、四个原创 Rive 动画、安卓部署文档与报告整合。前期先把 `docs/protocol.md` 的本地表约定和 `docs/development.md` 的目录边界读清，避免在 B/C 尚未建好工程时误改他们的文件；所有代码都限制在 `app/lib/data/local/`、`app/lib/data/repositories/`、`app/lib/features/search/` 与 `app/lib/rive/`。实现上，消息用 `client_msg_id` 做幂等键、按 `seq` 排序，断网重开只读本地库；搜索把关键字转义后再 LIKE 查询，避免通配符误匹配。Rive 部分用 OpenRive 的本地编辑接口从空白工程搭建四个状态机，导出前逐个做诊断，保证 runtime 能加载。

过程中最大的体会是“边界比功能更难”：四人共用一个仓库，任何一处越界都会让并行开发变成互相等待。因此我把依赖 B 的路由、pubspec 依赖和 C 的 ACK 调用点都写成显式契约文档，而不是替他们改代码。目前 D 的代码已就绪，真正的闭环还依赖 B 建工程、C 接仓储、以及真机打包验证；后续我会按验收清单逐项补齐证据，不把“写完代码”当成“功能通过”。

## 9. 交付清单

- [ ] `app/` Flutter 客户端源码（`flutter clean` 后）
- [ ] `server/` 服务端源码
- [ ] `docs/report.md` 综合报告
- [ ] release APK 与演示录屏备份
- [ ] 4 个原创 `.riv` 资产与制作记录
- [ ] `Sonl_src.zip` 上传 FTP 并回读核对
