# A 部分：服务端与通信 — 执行清单

> 负责人：A（建议兼任队长）
> 目标：交付一个能在电脑本机运行、局域网可访问、支撑全部实时功能的 WebSocket 服务端。
> 技术栈：Dart + `shelf` / `shelf_router` / `shelf_web_socket` / `sqlite3` / `dart_jsonwebtoken`
> 覆盖评分：及时通信 10 分；并为「私聊群聊 10 分」「安卓部署 10 分」提供底座。

> **阅读指引**：仅负责 A 部分时读本文件 + `docs/protocol.md`；查当前任务看「步骤总览」对应 Step；接口字段以协议为准；已完成明细见 `docs/archive/steps-2026-12-21.md`。

## 步骤总览

| Step | 对应阶段 | 内容 | 状态 |
|---|---|---|---|
| A0 | M0 | 服务端骨架与健康检查 | ✅ 2026-12-21 |
| A1 | M1 | 账号体系与 Token 鉴权 | ✅ 2026-12-21 |
| A2 | M1 | WebSocket 网关与心跳 | ✅ 2026-12-21 |
| A3 | M1 | 单聊消息路由与落库 | ✅ 2026-12-21 |
| A4 | M2 | 群聊与成员管理 | ✅ 2026-12-22 |
| A5 | M2 | 离线补拉与已读回执 | ✅ 2026-12-22 |
| A3b | M2 | 好友关系 REST 与申请推送帧 | ✅ 2026-12-22 |
| A6 | M3 | 局域网部署与联调 | ⏳ 待开始 |
| A7 | M4 | 加固、日志与演示保障 | ⏳ 待开始 |

---

## A0 服务端骨架与健康检查

- 目标：`dart run bin/server.dart` 可启动，`GET /api/health` 返回版本与时间。
- 涉及文件：`server/pubspec.yaml`、`server/bin/server.dart`、`server/lib/app.dart`、`server/lib/config.dart`、`server/lib/db/schema.dart`。
- 完成判据：控制台打印 `http://0.0.0.0:8080`；浏览器访问 health 返回 200 JSON；建表脚本可重复执行不报错。
- 依赖：无。
- 评分项：及时通信 10（基础）、安卓部署 10（服务端可达）。

## A1 账号体系与 Token 鉴权

- 目标：注册、登录、获取/修改个人资料；口令加盐哈希；JWT 7 天有效。
- 涉及文件：`server/lib/rest/auth_routes.dart`、`server/lib/rest/user_routes.dart`、`server/lib/services/auth_service.dart`、`server/lib/models/user.dart`。
- 完成判据：重名注册返回 409；错误口令返回 401；带 Token 请求 `/api/me` 成功，无 Token 返回 401；`users` 表中口令非明文。
- 依赖：A0。
- 评分项：页面 10（登录/个人页数据）、NFR-03。

## A2 WebSocket 网关与心跳

- 状态：✅ 2026-12-21（`frames.dart`、`connection_registry.dart`、`ws_gateway.dart`、`test/ws_test.dart`；`app.dart` 挂载 `/ws`；协议 WS 基础帧标为已上线；已合并 `main`；2026-12-22 修复同账号重连误广播离线 `presence`，全量 `dart test` 80 项通过）
- 目标：`/ws` 端点握手，首帧 `auth` 校验 Token，维护 userId → 连接映射；20s 心跳超时清理。
- 涉及文件：`server/lib/ws/ws_gateway.dart`、`server/lib/ws/connection_registry.dart`、`server/lib/ws/frames.dart`。
- 完成判据：`wscat` 或 Dart 测试脚本可完成 auth 并收到 `auth.ok`；无效 Token 收 `err` 后断开；同一账号重复登录按策略踢旧连接；无 pong 的连接被回收。
- 依赖：A1。
- 评分项：及时通信 10、AC-10、AC-13。

## A3 单聊消息路由与落库

- 状态：✅ 2026-12-21（提前 D2：`models/message.dart`、`models/conversation.dart`、`services/conversation_service.dart`、`services/message_service.dart`、`ws/handlers/message_handler.dart`、`rest/conversation_routes.dart`、`db/seed.dart`、`tool/seed.dart`；`msg.send` → `msg.ack` + `msg.new`、会话列表与消息分页已上线；已合并 `main`，测试纳入全量 `dart test`（当前 80 项通过））
- 目标：`msg.send` 落库分配 seq、回 `msg.ack`、向对端推 `msg.new`；`clientMsgId` 幂等去重。
- 涉及文件：`server/lib/ws/handlers/message_handler.dart`、`server/lib/services/conversation_service.dart`、`server/lib/services/message_service.dart`、`server/lib/rest/conversation_routes.dart`。
- 完成判据：两端互发消息 300ms 内到达；重复 clientMsgId 不产生第二条记录；非会话成员发送被拒；`GET /api/conversations/:id/messages` 分页正确。
- 依赖：A2。
- 评分项：及时通信 10、私聊群聊 10、AC-11、AC-14。

## A4 群聊与成员管理

- 状态：✅ 2026-12-22（`services/group_service.dart`、`rest/group_routes.dart`；`POST /api/conversations`、`GET /api/groups`、`POST/DELETE /api/conversations/:id/members`、`conversation.new` 推送；群消息扇出复用 `recipientIds`；`test/group_test.dart` 通过）
- 目标：建群、邀请成员、退群、群成员查询；群消息向全部成员扇出。
- 涉及文件：`server/lib/rest/group_routes.dart`、`server/lib/services/group_service.dart`、`server/lib/ws/handlers/message_handler.dart`。
- 完成判据：建群后成员均出现在 `conversation_members`；三端同时在线时群消息全部送达；退群后不再收到推送且会话列表消失；非成员拉群历史返回 403。
- 依赖：A3。
- 评分项：私聊群聊 10、AC-15。

## A5 离线补拉与已读回执

- 状态：✅ 2026-12-22（`ws/handlers/read_handler.dart`、`ConversationService.markRead`、`POST /api/conversations/:id/read` + WS `msg.read`；`last_read_seq` 截断到 `lastSeq` 且单调不回退；`afterSeq` 补拉回归测试通过；`test/read_test.dart` 通过）
- 目标：上线后按 `afterSeq` 补齐消息；`msg.read` 更新 `last_read_seq` 并回推已读状态。
- 涉及文件：`server/lib/rest/conversation_routes.dart`、`server/lib/ws/handlers/read_handler.dart`、`server/lib/services/message_service.dart`。
- 完成判据：离线期间的消息在重连后一次性补齐且不重复；已读序号单调递增，不回退。
- 依赖：A3、A4。
- 评分项：及时通信 10、AC-12。

## A3b 好友关系 REST 与 `friend.request` 推送（D3）

> 说明：接口在 `docs/protocol.md` v1.0 中已冻结，`docs/plan.md` 将实现排在 D3，本小节补录以便追踪。

- 状态：✅ 2026-12-22（`models/friend_request.dart`、`services/friend_service.dart`、`services/friend_helpers.dart`、`rest/friend_routes.dart`；7 个好友 REST + 新申请/同意/拒绝 `friend.request` 推送（推送在 `FriendService` 内调用 `ConnectionRegistry.sendToUser`）；`test/friend_test.dart` 通过）
- 目标：用户搜索、好友申请（发送/列表/同意/拒绝）、好友列表（含在线状态）、删除好友；申请与结果通过 WS `friend.request` 实时推送。
- 涉及文件：`server/lib/rest/friend_routes.dart`、`server/lib/services/friend_service.dart`、`server/lib/services/friend_helpers.dart`（`friend.request` 推送由 `FriendService` 直接发送，无独立 handler 文件）。
- 完成判据：搜用户 → 申请 → 对方收到实时帧 → 同意后双方好友列表互相出现且自动生成/复用单聊；拒绝可走通；非被申请人不能处理申请；删除好友后保留会话但单聊发消息被拒。
- 依赖：A1（Token 鉴权）、A2（WS 连接映射）。
- 评分项：页面 10（AC-03）、私聊群聊 10、FR-2。

## A6 局域网部署与联调

- 目标：绑定 `0.0.0.0`，打印本机局域网 IP，提供 `run.ps1`；放行防火墙说明。
- 涉及文件：`server/run.ps1`、`server/lib/config.dart`、`docs/protocol.md`。
- 完成判据：手机浏览器访问 `http://<电脑IP>:8080/api/health` 成功；`run.ps1` 双击可启动；文档写明防火墙放行命令。
- 依赖：A1 ~ A5。
- 评分项：安卓部署 10、AC-28。

## A7 加固、日志与演示保障

- 目标：统一错误码、请求日志、异常兜底；seed 演示数据；准备只读演示账号。
- 涉及文件：`server/lib/middleware/`、`server/lib/db/seed.dart`、`server/README.md`。
- 完成判据：异常不导致进程退出；日志含请求路径与耗时；`dart run tool/seed.dart` 可生成 3 用户 + 1 群 + 50 条消息。
- 依赖：A6。
- 评分项：演示稳定性、答辩可讲性。
