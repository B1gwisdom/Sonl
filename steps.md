# Sonl 项目实施清单（总览）

> 课程：SW1005 Flutter 移动应用开发（2026-2027 第一学期期末考查）
> 演示：12/28、12/29 课堂（S104）；提交：12/27（周日）前，报告 + `flutter clean` 后源码包 → FTP `172.16.3.242` / `upload_2907` / `SW1005/教学班/`
> 团队：4 人（A 服务端与通信 / B 框架与账号 / C 聊天核心 / D 记录搜索+Rive+部署+报告）

## 文档体系

| 文档 | 用途 | 维护人 |
|---|---|---|
| `steps.md`（本文件） | 总览、里程碑、分部索引 | 队长 A |
| `steps_server.md` | A 部分可执行步骤（A0 ~ A7） | A |
| `steps_core.md` | B 部分可执行步骤（B0 ~ B7） | B |
| `steps_chat.md` | C 部分可执行步骤（C0 ~ C7） | C |
| `steps_extras.md` | D 部分可执行步骤（D0 ~ D7） | D |
| `docs/requirements.md` | 需求文档：评分映射、功能/非功能需求、分工、验收清单 | 全员评审 |
| `development.md` | 统一开发文档：结构、启动、契约草案、边界、规范、发布、排障 | 全员 |
| `timeline.md` | 逐日时间线（D1~D8）：每日目标、时间块、分工、晚集成检查点、兜底、新手操作手册、答辩准备 | 全员 |

> 本文件只保留总览与索引，不重复各步细节；每一步的"目标 / 涉及文件 / 完成判据"看对应分部文件。逐日任务与评分进度看 `timeline.md`。

## 本次执行清单（D1 · 2026-12-21 · A）

> 状态图例：`✅ YYYY-MM-DD` 已完成｜`⏳ 待开始`｜`🚧 进行中`｜`❌ 已阻塞（原因）`
> 当天总目标：完成 Step 3 协议冻结（G0）→ A0 服务端骨架 → 尽量 A1 账号鉴权（G1）。

| Step | 对应阶段 | 内容 | 状态 |
|---|---|---|---|
| 3 | M0 | 冻结协议并拆出 `docs/protocol.md` | ✅ 2026-12-21（待发群已读） |
| 4.1 | M0 / A0 | 服务端骨架与健康检查 | ✅ 2026-12-21 |
| 4.2 | M1 / A1 | 账号注册登录与 Token 鉴权 | ✅ 2026-12-21 |
| 4.3 | M1 / A2 | WS 网关 auth 与心跳（时间富余再做） | ✅ 2026-12-21 |
| 4.3.1 | M1 / A2 | 帧工具 + 连接注册表 | ✅ 2026-12-21 |
| 4.3.2 | M1 / A2 | WS 网关 + `/ws` 挂载 | ✅ 2026-12-21 |
| 4.3.3 | M1 / A2 | WS 测试 + analyze/test | ✅ 2026-12-21 |
| 4.3.4 | M1 / A2 | 协议就绪状态 + 记录 + 提交推送 | ✅ 2026-12-21 |

### Step 3 — 冻结协议与数据模型（G0）

- 做什么：从 `development.md` 第 5 节拆出 `docs/protocol.md` v1.0，补齐完整 JSON 字段、校验规则、分页规则、单连接策略；每个接口/帧加“就绪状态”列。
- 涉及文件：新增 `docs/protocol.md`；更新 `development.md`（§5 指向协议）；`steps.md`、`steps_server.md` 状态。
- 完成判据：协议文档自洽可联调；展示给用户确认后发群，全员回复“已读”。

### Step 4.1 — A0 服务端骨架与健康检查

- 做什么：建立 `server/` Dart 工程；`GET /api/health` 返回 200 JSON；建表 SQL 幂等；监听 `0.0.0.0:8080` 并打印地址。
- 涉及文件：`server/pubspec.yaml`、`server/bin/server.dart`、`server/lib/app.dart`、`server/lib/config.dart`、`server/lib/db/schema.dart`、`server/analysis_options.yaml`、`server/test/health_test.dart`。
- 完成判据：`dart analyze` 无 error；`dart test` 通过；启动后 `curl http://localhost:8080/api/health` 返回 200；重复初始化数据库不报错。

### Step 4.2 — A1 账号体系与 Token 鉴权（G1）

- 做什么：注册、登录、获取/修改个人资料；口令加盐哈希；JWT 7 天有效；统一响应/错误码。
- 涉及文件：`server/lib/models/user.dart`、`server/lib/services/auth_service.dart`、`server/lib/rest/auth_routes.dart`、`server/lib/rest/user_routes.dart`、`server/lib/middleware/`、`server/test/auth_test.dart`。
- 完成判据：重名注册 409；错误口令 401；无 Token 访问 `/api/me` 401；带 Token 成功；`users` 表口令非明文；`dart test` 通过；协议就绪状态更新。

### Step 4.3 — A2 WS 网关与心跳（可选，原排 D2）

- 做什么：`/ws` 握手、首帧 `auth`、`auth.ok`、20s 心跳与超时清理、重复登录踢旧连接。
- 涉及文件：`server/lib/ws/ws_gateway.dart`、`server/lib/ws/connection_registry.dart`、`server/lib/ws/frames.dart`、`server/test/ws_test.dart`。
- 完成判据：测试脚本可完成 auth 并收到 `auth.ok`；无效 Token 收 `err` 后断开。

### Step 4.3.1 — 帧工具与连接注册表

- 做什么：新增 `ws/frames.dart`（`{t,id,ts,d}` 解析/编码、`err` 帧构造）与 `ws/connection_registry.dart`（`userId → 当前连接`、同账号旧连接替换、`sendToUser`、`isOnline`、`closeAll`）。
- 涉及文件：`server/lib/ws/frames.dart`、`server/lib/ws/connection_registry.dart`。
- 完成判据：`dart analyze` 无 issue。

### Step 4.3.2 — WS 网关与 `/ws` 挂载

- 做什么：新增 `ws/ws_gateway.dart`（5 秒 auth 超时、`auth` 校验、`auth.ok`、重复 auth 报错、`ping/pong`、10 秒扫描 60 秒超时 4003、上下线 `presence` 广播、更新 `last_seen_at`）；`app.dart` 创建注册表/网关、注入 `isOnline` 并挂载 `/ws`；`pubspec.yaml` 补 dev 依赖 `web_socket_channel`。
- 涉及文件：`server/lib/ws/ws_gateway.dart`、`server/lib/app.dart`、`server/pubspec.yaml`。
- 完成判据：`dart analyze` 无 issue；`dart pub get` 成功。

### Step 4.3.3 — WS 网关测试

- 做什么：新增 `test/ws_test.dart`，本地临时端口起真实服务并连接 `/ws`，覆盖：auth 成功、无效 Token 4001、超时 4001、未认证发其他帧 4001、重复 auth、`ping/pong`、同账号新连接踢旧连接（`AUTH_REPLACED` + 4002）、心跳超时 4003、`presence` 上下线广播（预置好友）。
- 涉及文件：`server/test/ws_test.dart`。
- 完成判据：`dart analyze` 无 issue；`dart test` 全部通过。

### Step 4.3.4 — 状态、记录与提交推送

- 做什么：`docs/protocol.md` WS 帧就绪状态更新为已上线；`steps.md`、`steps_server.md` 标记 A2 完成；提交到 `feat/A-server` 并推送；合并 `main` 另行确认。
- 涉及文件：`docs/protocol.md`、`steps.md`、`steps_server.md`。
- 完成判据：`main` 分支不受影响；`feat/A-server` 远端已更新。

## 步骤总览

| Step | 对应阶段 | 内容 | 状态 |
|---|---|---|---|
| 0 | M0 | 选型确认与文档体系建立 | ✅ 2026-12-21 |
| 1 | M0 | 需求文档 `docs/requirements.md` | ✅ 2026-12-21 |
| 2 | M0 | 统一开发文档 + 契约草案 | ✅ 2026-12-21（草案 v0.1） |
| 3 | M0 | 冻结协议与数据模型（拆出 `docs/protocol.md`） | ✅ 2026-12-21（待发群已读） |
| 4 | M1 | 服务端账号 + WS 单聊链路（A0 ~ A3） | 🚧 进行中（A0/A1/A2 已上线） |
| 5 | M1 | 客户端骨架 + 登录 + 列表页（B0 ~ B5、C0 ~ C2） | ⏳ 待开始 |
| 6 | M2 | 群聊 + 未读提示 + 本地记录搜索（A4 ~ A5、C3 ~ C5、D0 ~ D2） | ⏳ 待开始 |
| 7 | M2 | 原创 Rive 资产与集成（D3 ~ D4） | ⏳ 待开始 |
| 8 | M3 | 局域网部署 + 真机 APK（A6、D5） | ⏳ 待开始 |
| 9 | M3 | 交互打磨、验收自测（C6 ~ C7、D6、A7） | ⏳ 待开始 |
| 10 | M4 | 报告、打包、FTP 提交与彩排（D7） | ⏳ 待开始 |

## 分部步骤索引

| 部分 | 步骤文件 | 步骤数 | 对应评分 |
|---|---|---|---|
| A 服务端与通信 | `steps_server.md` | 8（A0~A7） | 及时通信 10、支撑私聊群聊与部署 |
| B 框架与账号 | `steps_core.md` | 8（B0~B7） | 页面 10、样式 10 |
| C 聊天核心 | `steps_chat.md` | 8（C0~C7） | 私聊群聊与提示 10 |
| D 记录搜索+Rive+部署+报告 | `steps_extras.md` | 8（D0~D7） | 记录搜索 10、Rive 10、安卓 10、报告 10 |

## 里程碑（12/21 – 12/27）

> 逐日任务、分工、集成检查点与兜底见 `timeline.md`（D1~D8）。

| 日期 | 阶段 | 目标 |
|---|---|---|
| 12/21（一） | M0 | 选型、需求、契约草案、文档体系（已完成）；如果可能启动 A0/B0/D3 |
| 12/22（二） | M1 | 注册登录、会话列表、单聊实时收发打通 |
| 12/23（三） | M2 | 建群、群广播、未读角标、应用内提示 |
| 12/24（四） | M2 | 本地库 + 搜索页、Rive 首版集成 |
| 12/25（五） | M3 | release APK 真机跑通完整链路，服务端局域网可用 |
| 12/26（六） | M3 | 样式统一、异常路径、AC 清单全绿 |
| 12/27（日） | M4 | 报告定稿、`flutter clean` 打包、FTP 上传、演示彩排 |

## 本次执行记录（2026-12-21）

- ✅ 写入 `.gitignore`（含 `memory/`、Flutter/Android 产物、服务端数据文件）
- ✅ 写入 `docs/requirements.md`（v1.0）
- ✅ 写入 `steps_server.md`、`steps_core.md`、`steps_chat.md`、`steps_extras.md`
- ✅ 写入 `development.md`（v0.1，含契约草案）
- ✅ 写入 `timeline.md`（逐日时间线 D1~D8）
- ✅ 改造 `steps.md` 为总览索引
- ✅ 初始化 `memory/2026-12-21.md` 与 `memory/index.md`

### D1 开发记录（2026-12-21，分支 `feat/A-server`）

- ✅ Step 3：新增 `docs/protocol.md` v1.0（冻结）；`development.md` §5 改为指向协议（v0.2）；`steps_server.md` 补录 A3b 好友关系 REST 小节
- ✅ A0：`server/` 骨架（`config.dart`、`app.dart`、`bin/server.dart`、`db/schema.dart`、`db/database.dart`、`http/api_response.dart`）；health 返回 200；建表幂等
- ✅ A1：注册/登录/`GET /api/me`/`PATCH /api/me`；PBKDF2-HMAC-SHA256 加盐哈希；JWT HS256 7 天；统一错误信封与鉴权中间件；`dart analyze` 0 issue，`dart test` 15 项通过，真实启动 curl 验证通过
- ⏳ 待办：A2 WS 网关（原排 D2，可选提前）；协议待用户发群并收“已读”；`main` 尚未合并，待晚间集成

### D1 追加（2026-12-21，分支 `feat/A-server`）：A2 WS 网关

- ✅ 4.3.1：新增 `server/lib/ws/frames.dart`（帧信封解析/编码、`err` 帧、关闭码常量）与 `server/lib/ws/connection_registry.dart`（`userId → 当前连接`、替换旧连接、`sendToUser`、`isOnline`、`closeAll`）
- ✅ 4.3.2：新增 `server/lib/ws/ws_gateway.dart`（5 秒 auth 超时、`auth`/`auth.ok`、重复 auth 报错、`ping/pong`、10 秒扫描 60 秒超时 4003、同账号踢旧连接 `AUTH_REPLACED` + 4002、好友 `presence` 广播、`last_seen_at` 更新）；`app.dart` 挂载 `/ws`、注入 `isOnline`、`dispose()`；`bin/server.dart` 退出时调用 `dispose()`；`error_middleware.dart` 放行 `HijackException`；`pubspec.yaml` 新增 `async`、`web_socket_channel` 直接依赖
- ✅ 4.3.3：新增 `server/test/ws_test.dart` 13 项（auth 成功/失败/超时、未认证帧、重复 auth、非法 JSON、`ping/pong`、踢旧连接、心跳超时与刷新、`presence` 上下线）；`dart analyze` 0 issue，`dart test` 28 项全部通过（原 15 + 新 13）
- ✅ 4.3.4：`docs/protocol.md` WS 帧 `auth`/`auth.ok`/`err`/`ping`/`pong`/`presence` 就绪状态更新为“已上线”并登记变更记录；`steps.md`、`steps_server.md` 状态更新
- 备注：先前的“`main` 尚未合并”已在晚间合并解决（`a474062` 已推送）；A2 提交在 `feat/A-server`，是否合并 `main` 待定
