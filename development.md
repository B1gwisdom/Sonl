# Sonl 统一开发文档

| 项目 | 内容 |
|---|---|
| 适用项目 | Sonl — Flutter 即时通信软件（课程 SW1005 期末考查） |
| 文档版本 | v0.2（2026-12-21；通信契约已冻结并拆出至 `docs/protocol.md` v1.0） |
| 适用范围 | A/B/C/D 四部分共用，所有成员必读 |
| 配套文档 | `docs/requirements.md`（要做什么）、`steps_server.md` / `steps_core.md` / `steps_chat.md` / `steps_extras.md`（各自怎么做） |

---

## 1. 文档定位与文档地图

本文档只写**跨部分的共同约定**：项目结构、运行方式、分层架构、通信契约、接口边界、编码规范、构建发布、排障。每个部分的实现细节与完成判据看自己的 `steps_xxx.md`，需求来源看 `docs/requirements.md`，不在这里重复。

| 文档 | 回答的问题 | 谁维护 |
|---|---|---|
| `docs/requirements.md` | 做什么、评分怎么对、谁负责哪块 | 全员评审 |
| `development.md`（本文） | 大家怎么一起做、约定是什么 | 全员，变更需在群内说明 |
| `steps_server.md` | A 的 8 步执行清单 | A |
| `steps_core.md` | B 的 8 步执行清单 | B |
| `steps_chat.md` | C 的 8 步执行清单 | C |
| `steps_extras.md` | D 的 8 步执行清单 | D |
| `steps.md` | 总览与进度索引 | 队长（A） |
| `docs/protocol.md` | 冻结后的协议与数据模型（Step 2 从第 5 节拆出） | A |
| `docs/report.md` | 课程综合报告 | D 汇总，全员供稿 |

**为什么只有一份开发文档**：协议、目录、边界是四个人的公共契约，拆成四份必然漂移；答辩也按一个项目讲。个人差异放在各自的 steps 完成判据和报告的个人反思里。

---

## 2. 项目结构

```
Sonl/
├─ app/                              # Flutter 客户端（B/C/D 共同开发，B 管公共层）
│  ├─ lib/
│  │  ├─ main.dart                   # 入口：WidgetsFlutterBinding + ProviderScope
│  │  ├─ app.dart                    # MaterialApp.router 装配主题与路由
│  │  ├─ core/                       # 公共层（B 独占）
│  │  │  ├─ config/env.dart          # API_BASE / WS_BASE / 超时
│  │  │  ├─ theme/                   # 色板、字体、圆角、ThemeData、ThemeExtension
│  │  │  ├─ router/app_router.dart   # go_router 路由表与重定向
│  │  │  ├─ network/api_client.dart  # dio 实例、拦截器、错误映射
│  │  │  ├─ ws/                      # C 独占：WS 客户端、帧解析、重连
│  │  │  ├─ storage/                 # shared_preferences 封装（Token 等）
│  │  │  ├─ notifications/           # C 独占：本地通知
│  │  │  └─ widgets/                 # 通用组件库（B 独占）
│  │  ├─ data/                       # 数据层（D 独占 local/ 与 DAO）
│  │  │  ├─ models/                  # User / Conversation / Message / FriendRequest
│  │  │  ├─ local/                   # sqflite 打开、建表、迁移、DAO、搜索 SQL
│  │  │  └─ repositories/            # 接口 + 实现（REST 与本地库组合）
│  │  └─ features/                   # 按功能分页面
│  │     ├─ splash/ auth/            # B
│  │     ├─ home/ contacts/ groups/  # B
│  │     ├─ chat/                    # C
│  │     ├─ profile/ settings/       # B
│  │     └─ search/                  # D
│  ├─ assets/
│  │  ├─ rive/                       # D：原创 .riv 资产
│  │  ├─ images/ fonts/
│  ├─ test/                          # 单测与 widget 测试
│  ├─ android/                       # D：签名与打包配置
│  ├─ pubspec.yaml
│  └─ analysis_options.yaml
├─ server/                           # Dart 服务端（A 独占）
│  ├─ bin/server.dart
│  ├─ lib/
│  │  ├─ config.dart  db/  rest/  ws/  services/  models/  middleware/
│  ├─ tool/init_db.dart  tool/seed.dart
│  ├─ test/
│  ├─ data/                          # 运行期 sonl.db（不入库）
│  ├─ run.ps1                        # 一键启动
│  └─ pubspec.yaml
├─ docs/                             # 文档
├─ steps.md  steps_server.md  steps_core.md  steps_chat.md  steps_extras.md
├─ memory/                           # 会话记忆（.gitignore 忽略）
├─ .gitignore
└─ AGENTS.md
```

**目录归属原则**：见第 6 节。跨目录改动先在群里说一声。

---

## 3. 环境与启动

### 3.1 本机环境（已确认）

| 工具 | 路径 / 版本 |
|---|---|
| Flutter | 3.47.2 stable（`D:\Flutter\bin\flutter.bat`） |
| Node.js | v24.20.0（备选方案才用，默认不用） |
| JDK | jdk-26 |
| adb | `D:\AndroidStudio\SDK\platform-tools\adb.exe` |
| Git | 已安装 |

### 3.2 服务端（A）

```powershell
cd server
dart pub get
dart run bin/server.dart          # 监听 0.0.0.0:8080
# 或
.\run.ps1                          # 启动 + 打印本机局域网 IP
```

健康检查：`curl http://localhost:8080/api/health`。放行防火墙（管理员 PowerShell）：

```powershell
New-NetFirewallRule -DisplayName "Sonl 8080" -Direction Inbound -Protocol TCP -LocalPort 8080 -Action Allow
```

### 3.3 客户端（B/C/D）

```powershell
cd app
flutter pub get
flutter run -d <device> --dart-define=API_BASE=http://10.0.2.2:8080       # 模拟器
flutter run -d <device> --dart-define=API_BASE=http://192.168.1.23:8080  # 真机（换成电脑 IP）
```

| 运行端 | API_BASE | WS_BASE（自动派生） |
|---|---|---|
| 桌面 / Chrome | `http://localhost:8080` | `ws://localhost:8080/ws` |
| Android 模拟器 | `http://10.0.2.2:8080` | `ws://10.0.2.2:8080/ws` |
| 安卓真机 | `http://<电脑局域网IP>:8080` | `ws://<电脑局域网IP>:8080/ws` |

约定：`WS_BASE` 由 `API_BASE` 替换协议头派生，不单独配置；未传 `--dart-define` 时默认 `http://10.0.2.2:8080`（模拟器）。

**真机连不上电脑时的排查顺序**：同一 Wi-Fi → 手机浏览器打开 `http://<IP>:8080/api/health` → 不通则查防火墙 → 仍不通（校园网 AP 隔离）改用手机热点让电脑连接。

---

## 4. 架构与数据流

### 4.1 总体

```
Flutter UI (features/*)
   │ watch / read
Riverpod Notifier / Provider
   │
Repository（接口） ──► ApiClient (dio, REST)
   │                └─► WsClient（C 独占，实时帧）
   └─► Local DAO（sqflite：会话/消息/搜索）
                 │
          Dart 服务端（shelf + shelf_web_socket + sqlite3）
```

### 4.2 客户端约定

- **状态管理**：Riverpod。异步数据用 `AsyncNotifier`，页面内一次性数据用 `FutureProvider`，跨页共享用 `Notifier`；禁止在 Widget 里直接 new Repository。
- **Provider 命名**：`xxxRepositoryProvider`、`xxxControllerProvider`、`xxxProvider`；放同 feature 下的 `*_providers.dart`。
- **Repository 接口**（B 定义，C/D 实现对应方法）：

```dart
abstract class MessageRepository {
  Future<void> insertSending(Message msg);            // 乐观插入
  Future<void> markAcked(String clientMsgId, Message acked);
  Future<void> markFailed(String clientMsgId);
  Future<List<Message>> pageLocal(String convId, {int? beforeSeq, int limit = 30});
  Future<int> upsertFromServer(List<Message> msgs);   // 去重、按 seq 排序
  Future<List<SearchHit>> searchMessages(String kw, {String? convId});
}
```

- **页面三态**：每个列表/详情页必须有 `loading / empty / error`；空态可挂 Rive `empty_state.riv`。
- **主题**：颜色/圆角/字号一律从 `Theme.of(context)` 或 `AppTokens` 取，不写 `Color(0xFF...)`。
- **路由**：统一在 `core/router/app_router.dart` 注册；聊天页路径 `/chat/:convId`，可选 `?msgId=` 用于搜索定位。

### 4.3 服务端约定

- 入口只做装配；业务在 `services/`；REST 与 WS 处理器只做参数校验与调用 service，返回统一信封。
- 所有涉及会话的操作校验 `conversation_members` 成员身份。
- SQLite 单连接，写操作走事务；`messages.seq` 在同一会话内单调递增（`MAX(seq)+1` 同事务完成）。
- 全局异常中间件：记录日志，返回 `{ "code": ..., "message": ... }`，不把堆栈返回客户端。

---

## 5. 通信契约（已冻结）

> **本节的草案 v0.1 已于 2026-12-21 冻结并拆出为 [`docs/protocol.md`](docs/protocol.md) v1.0。**
> 以下内容仅作历史概览保留；字段、错误码、分页、幂等与推送细则一律以 `docs/protocol.md` 为准，任一方变更须升协议版本并通知全员。

### 5.1 通用

- 基址：`http://<host>:8080`；REST 前缀 `/api`；WebSocket `/ws`。
- 鉴权：`Authorization: Bearer <token>`；WS 在连接后的首帧发送 `auth`。
- 时间：Unix 毫秒（int）；ID：服务端生成用 `conv_` / `msg_` 前缀 + 随机串，客户端生成用 UUID v4。
- REST 成功：`{ "data": ... }`；失败：`{ "code": "AUTH_INVALID", "message": "登录已过期" }`。

### 5.2 REST 接口

| 方法 | 路径 | 请求体 / 参数 | 返回 `data` |
|---|---|---|---|
| GET | `/api/health` | — | `{status, time, version}` |
| POST | `/api/auth/register` | `{username, password, nickname}` | `{token, user}` |
| POST | `/api/auth/login` | `{username, password}` | `{token, user}` |
| GET | `/api/me` | — | `User` |
| PATCH | `/api/me` | `{nickname?, avatar?, bio?}` | `User` |
| GET | `/api/users/search?q=` | — | `User[]`（不含自己，标出是否已是好友） |
| POST | `/api/friends/requests` | `{toUserId, message?}` | `FriendRequest` |
| GET | `/api/friends/requests` | — | `{incoming: [...], outgoing: [...]}` |
| POST | `/api/friends/requests/:id/accept` | — | `{friend: User, conversation: Conversation}` |
| POST | `/api/friends/requests/:id/reject` | — | `{ok: true}` |
| GET | `/api/friends` | — | `User[]`（含 `online`） |
| DELETE | `/api/friends/:userId` | — | `{ok: true}` |
| GET | `/api/conversations` | — | `Conversation[]`（含 `lastMessage`、`unread`、`lastSeq`） |
| POST | `/api/conversations` | `{type, memberIds[], name?}` | `Conversation` |
| GET | `/api/conversations/:id/messages?beforeSeq=&afterSeq=&limit=` | — | `Message[]`（升序返回） |
| POST | `/api/conversations/:id/members` | `{userIds[]}` | `Conversation` |
| DELETE | `/api/conversations/:id/members/:userId` | — | `{ok: true}`（退群/移除） |
| POST | `/api/conversations/:id/read` | `{seq}` | `{ok: true}` |
| GET | `/api/groups` | — | `Conversation[]`（type=group） |

### 5.3 WebSocket 帧

统一信封：`{ "t": "<type>", "id": "<可选请求id>", "ts": 1700000000000, "d": { ... } }`

| 方向 | `t` | `d` | 说明 |
|---|---|---|---|
| C→S | `auth` | `{token}` | 连接后首帧，超时 5s 未认证断开 |
| S→C | `auth.ok` | `{userId, serverTime}` | 鉴权成功，服务端可开始推送离线消息 |
| S→C | `err` | `{code, message, refId?}` | 错误，`refId` 对应请求帧 `id` |
| C→S / S→C | `ping` / `pong` | `{ts}` | 客户端 20s 发一次；60s 无任何帧判掉线 |
| C→S | `msg.send` | `{clientMsgId, convId, type, content}` | type: `text` \| `image` \| `system` |
| S→C | `msg.ack` | `{clientMsgId, msgId, convId, seq, createdAt}` | 仅回给发送者 |
| S→C | `msg.new` | `{message}` | 推给会话内其他在线成员 |
| C→S | `msg.read` | `{convId, seq}` | 已读进度 |
| S→C | `msg.read` | `{convId, userId, seq}` | 广播已读 |
| C→S / S→C | `typing` | `{convId, userId?, typing}` | 3s 自动过期 |
| S→C | `presence` | `{userId, online, lastSeenAt}` | 上下线广播给好友 |
| S→C | `friend.request` | `{request}` | 新好友申请 / 被同意提醒 |
| S→C | `conversation.new` | `{conversation}` | 被拉入新会话/群 |

`Message` 结构：`{id, convId, senderId, seq, type, content, clientMsgId, createdAt, readSeq?}`。

### 5.4 错误码

| code | 含义 | 客户端处理 |
|---|---|---|
| `AUTH_INVALID` | Token 失效/缺失 | 清本地登录态，跳登录页 |
| `AUTH_BAD_CREDENTIAL` | 账号或口令错误 | 表单内提示 |
| `USER_EXISTS` | 用户名已占用 | 注册页提示 |
| `FORBIDDEN` | 非会话成员 / 无权限 | 提示并返回上一页 |
| `NOT_FOUND` | 资源不存在 | 提示并刷新列表 |
| `VALIDATION_ERROR` | 参数不合法 | 提示具体字段 |
| `INTERNAL` | 服务端异常 | 通用错误提示 + 可重试 |

### 5.5 数据库表（SQLite）

```sql
users(id TEXT PK, username TEXT UNIQUE NOT NULL, password_hash TEXT NOT NULL, salt TEXT NOT NULL,
      nickname TEXT NOT NULL, avatar TEXT, bio TEXT, created_at INTEGER, last_seen_at INTEGER)
friend_requests(id TEXT PK, from_id TEXT, to_id TEXT, status TEXT, message TEXT, created_at INTEGER)
friendships(user_id TEXT, friend_id TEXT, created_at INTEGER, PRIMARY KEY(user_id, friend_id))
conversations(id TEXT PK, type TEXT, name TEXT, avatar TEXT, owner_id TEXT, last_msg_at INTEGER, created_at INTEGER)
conversation_members(conv_id TEXT, user_id TEXT, role TEXT, joined_at INTEGER, last_read_seq INTEGER DEFAULT 0,
      PRIMARY KEY(conv_id, user_id))
messages(id TEXT PK, conv_id TEXT, sender_id TEXT, seq INTEGER, type TEXT, content TEXT,
      client_msg_id TEXT UNIQUE, created_at INTEGER)
-- 索引：messages(conv_id, seq) / messages(conv_id, created_at) / conversation_members(user_id)
```

客户端本地库 `messages_local` 与 `conversations_local` 复用同一结构，额外加 `status`（sending/sent/failed）与 `sync_state` 两列；`client_msg_id` 作为唯一键做去重。

---

## 6. 四部分接口边界与对接点

| 部分 | 独占目录 | 对外只读提供 | 需要别人提供 |
|---|---|---|---|
| A | `server/` | REST + WS 服务、`docs/protocol.md` | B/C 联调反馈 |
| B | `app/lib/core/{theme,router,network,storage,widgets}`、`features/{splash,auth,home,contacts,groups,profile,settings}` | 主题令牌、组件、路由、REST 仓储 | A 的 REST |
| C | `app/lib/core/ws`、`app/lib/core/notifications`、`features/chat` | WS 状态 Provider、未读 Notifier、`/chat/:convId` 路由 | A 的 WS 帧、B 的组件与路由、D 的本地库接口 |
| D | `app/lib/data/local`、`features/search`、`app/assets/rive`、`app/android` 签名配置、`docs/report.md` | `MessageRepository` 本地实现、搜索页、Rive 组件 | B/C 的接入点 |

**对接顺序（关键路径）**：A0→A1（B 可联调）→A2→A3（C 可联调）；B0→B1→B2（C/D 可开工）；D0（C 可落库）；D3（独立，第 1 天就能开始做资产）。

**Mock 策略**：A 的接口没就绪前，B 用 `FakeAuthRepository` 返回固定用户走通登录；C 用内存 List 假消息走通 UI；接口就绪后只换 Provider 实现，不动页面。Mock 代码集中在 `app/lib/data/repositories/fake/`，联调后删除。

**改契约流程**：发现字段不够 → 在群里说明 → A 更新 `docs/protocol.md` 并升版本号 → 通知受影响的人 → 再改代码。不允许单方面先改代码再通知。

---

## 7. 编码与协作规范

### 7.1 Dart 风格

- `dart format` 后提交；`flutter analyze` 零 error 再合并。
- 文件/目录 `snake_case`，类型 `PascalCase`，变量/方法 `camelCase`，常量 `kXxx`。
- 单文件 ≤300 行，Widget 拆分成小 `StatelessWidget`/`ConsumerWidget`；不在 `build` 里做网络请求。
- 注释写"为什么"，不写"是什么"；公共 API 用 `///` 文档注释。
- 禁止提交 `print`；客户端日志用 `debugPrint` 且限 `kDebugMode`。

### 7.2 Git 协作

- 分支：`main`（可演示）← `feat/A-server`、`feat/B-shell`、`feat/C-chat`、`feat/D-search-rive`；小改动可在本人特性分支提交。
- 提交信息：`<部分>: <动词> <对象>`，如 `A: 实现单聊消息落库与 ACK`、`C: 会话页消息气泡与发送状态`。
- **每次合并到 `main` 前必须保证 `main` 可运行**；合并由队长 A 执行，冲突在本人分支解决。
- 每天结束前推送一次分支，避免"只存在本机"的代码。
- 提交节奏对应完成判据：完成一个小步就提交，不要攒一天。

### 7.3 每日同步（15 分钟，固定时间群内文字同步）

每人只发三行：昨天完成了哪个 Step、今天做哪个 Step、卡在哪（需要谁配合）。
调整 `steps_xxx.md` 状态列的操作由各部分负责人自己做，完成后改为 `✅ YYYY-MM-DD`。

### 7.4 完成定义（DoD）

一个 Step 算完成，必须同时满足：代码已推送本人分支并合入 `main`、`flutter analyze`/`dart analyze` 无 error、对应用例手动验证通过、`steps_xxx.md` 状态更新为 `✅ 日期`。

---

## 8. 构建与发布

### 8.1 服务端发布

- 源码直接交付，无需编译；`server/run.ps1` 一键启动。
- 演示机（Windows）需装 Flutter SDK（自带 Dart）；数据库随包不带，首次启动自动建表。
- 演示前准备：`tool/seed.dart` 生成 3 个账号（`demo1/demo2/demo3`，口令 `123456`）、1 个群、50 条历史消息。

### 8.2 客户端 release APK

```powershell
cd app
flutter clean
flutter pub get
flutter build apk --release --dart-define=API_BASE=http://192.168.1.23:8080
# 产物：build/app/outputs/flutter-apk/app-release.apk
```

- 签名：`android/key.properties` + keystore 不入库；临时演示可用 debug 签名构建（`flutter build apk --debug`），但评分项要求能部署运行，优先 release。
- 演示机变更 IP：用 `--dart-define` 重打，或在登录页"服务器设置"里允许覆盖默认地址（P1，B 负责）。
- 应用名 `Sonl`、图标自制、版本号 `1.0.0+1`。

### 8.3 提交物打包（12/27 前）

```powershell
# 源码压缩：先 flutter clean，保证不含 build/.dart_tool
cd app; flutter clean; cd ..
Compress-Archive -Path app,server,docs,steps*.md,development.md,.gitignore -DestinationPath Sonl_src.zip
```

- 上传：FTP `172.16.3.242`，账号/目录 `upload_2907/upload_2907`，路径 `SW1005/教学班/`；报告单独一份文档（`docs/report.md` 导出 Word/PDF）。
- 上传后回读核对文件名与大小；压缩包内**不得包含** `memory/`、`.git/`、`build/`、`key.properties`、keystore、`data/*.db`。

---

## 9. 测试与验收

| 层级 | 范围 | 工具/方式 | 责任 |
|---|---|---|---|
| 单元测试 | 服务端 service（seq 分配、去重、成员校验）、客户端 DAO 搜索 | `dart test`、`flutter test` | A/D |
| 接口测试 | REST 主要路径、WS 帧收发与重连 | `tool/smoke.dart` 脚本或 Apifox | A |
| Widget 测试 | 登录页、聊天页气泡、空态 | `flutter test` | B/C |
| 真机联调 | AC-01 ~ AC-28 全链路 | 两台设备 + 一台电脑 | 全员 |
| 演示彩排 | 按演示脚本完整过一遍并计时 | 12/27 晚 | 全员 |

**演示脚本（约 5 分钟）**：双机登录 → B 搜好友加 A → A 同意并进入单聊 → 互发文本（展示实时与 Rive 发送惊喜）→ 建群拉 C 入群 → 群内发消息看三端与未读角标 → 应用内横幅与系统通知 → 断网再恢复展示离线补拉 → 进搜索页搜关键字并定位 → 展示 Rive 登录/空态/铃铛 → 展示深色模式与主题一致性 → 讲架构图收尾。

**验收清单**：以 `docs/requirements.md` 第 9 节 AC-01~AC-30 为准，自测结果登记在 `docs/acceptance.md`。

---

## 10. 排障手册

| 现象 | 可能原因 | 处理 |
|---|---|---|
| 真机请求超时 | 不在同一网段 / 防火墙 / AP 隔离 | 手机浏览器验证 health → 放行 8080 → 用手机热点 |
| 模拟器连不上 `localhost` | 模拟器访问宿主机要用 `10.0.2.2` | 改 `--dart-define=API_BASE=http://10.0.2.2:8080` |
| WS 握手 401/被断开 | 未发 `auth` 帧、Token 过期、多余路径 | 检查 `WS_BASE=/ws`、首帧 `auth`、Token 是否持久化 |
| 消息重复出现 | 未按 `clientMsgId`/`msgId` 去重 | 本地唯一键 + `INSERT OR IGNORE` |
| 消息顺序错乱 | 按 `created_at` 排序 | 统一按 `seq` 升序显示 |
| 断网后不再收到消息 | 重连未触发或未补拉 | 检查重连退避与 `lastSeq`；重连成功后逐会话 `afterSeq` 拉取 |
| Rive 不播放/黑块 | 用了 Rive 1.x 的 `.flr` 或缺少资产注册 | 用 Rive 2 导出 `.riv`，`pubspec.yaml` 注册 `assets/rive/`，检查 state machine 名称 |
| Rive 报输入名不存在 | 编辑器里改了输入名 | 以 `.riv` 内实际输入名为准，文档记录 |
| 改了事务字段没生效 | 旧库未迁移 | 开发期改 `onUpgrade` 并递增 `version`，或卸载重装 |
| `flutter build apk` 失败 | 缺 Android SDK 许可 / NDK 版本 | `flutter doctor --android-licenses`；按报错补 SDK 组件 |
| 后台收不到系统通知 | Android 13+ 未授权、电池优化 | 引导通知权限；演示用应用内横幅保底 |

---

## 11. 变更记录

| 版本 | 日期 | 变更 | 提出人 |
|---|---|---|---|
| v0.1 | 2026-12-21 | 初稿：结构、环境、契约草案、边界、规范、发布、排障 | 全员草案 |
| v0.2 | 2026-12-21 | 通信契约冻结为 `docs/protocol.md` v1.0；第 5 节改为指向协议文档 | A |
