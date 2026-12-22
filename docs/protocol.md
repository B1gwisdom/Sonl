# Sonl 通信协议与数据模型（冻结版）

| 项目 | 内容 |
|---|---|
| 文档版本 | **v1.0（冻结）** |
| 冻结日期 | 2026-12-21（D1） |
| 适用范围 | A（服务端）/ B（框架与账号）/ C（聊天核心）/ D（记录搜索）共用 |
| 来源 | 由 `docs/development.md` 第 5 节草案 v0.1 拆出并明确化 |
| 维护人 | A；任何字段变更须在群内说明、升版本号并通知全员 |

**就绪状态图例**

| 状态 | 含义 |
|---|---|
| 未开始 | 尚未实现 |
| 已上线 | 服务端已实现并可访问，等待客户端联调 |
| 联调通过 | 客户端已对接验证通过 |

> 每次实现或联调完成后，由 A 更新下表中对应行的“就绪状态”列，并在文末变更记录登记。

> **阅读指引**：对接 REST/WS 先读 §1 + 对应 §3/§4 行；数据结构看 §2；排序/补拉/去重看 §5；表结构看 §6。协议已冻结，任何改动须 A 升版本并通知全员。

---

## 1. 通用约定

### 1.1 基址与鉴权

- REST 基址：`http://<host>:8080`，前缀 `/api`；WebSocket 端点：`ws://<host>:8080/ws`。
- 除 `/api/health`、`/api/auth/register`、`/api/auth/login` 外，所有 REST 接口必须携带：
  `Authorization: Bearer <token>`。
- WebSocket 连接建立后，**首帧必须**发送 `auth` 帧，5 秒内未完成认证服务端发送 `err` 并断开。
- 请求与响应均为 `application/json; charset=utf-8`。

### 1.2 统一信封

- REST 成功：`{ "data": ... }`
- REST 失败：`{ "code": "ERROR_CODE", "message": "中文可读提示" }`
- WS 帧：`{ "t": "<type>", "id": "<可选请求id>", "ts": 1700000000000, "d": { ... } }`
  - `id`：客户端发起请求时可带，服务端在 `msg.ack` / `err.refId` 中原样回传；服务端主动推送时可省略。
  - `ts`：服务端或客户端发送时刻，Unix 毫秒。

### 1.3 时间与 ID

- 时间一律为 **Unix 毫秒（int）**；日期展示由客户端本地处理。
- 服务端生成的 ID：用户 `usr_`、好友申请 `fr_`、会话 `conv_`、消息 `msg_`，前缀 + 16 位小写十六进制随机串。
- 客户端生成的 `clientMsgId`：UUID v4 字符串（去重用，全局唯一）。

### 1.4 HTTP 状态码与错误码

| HTTP | code | 含义 | 客户端处理 |
|---|---|---|---|
| 401 | `AUTH_INVALID` | Token 缺失/失效/过期 | 清除本地登录态，跳登录页 |
| 401 | `AUTH_BAD_CREDENTIAL` | 账号或口令错误 | 登录表单内提示 |
| 409 | `USER_EXISTS` | 用户名已被占用 | 注册页提示 |
| 403 | `FORBIDDEN` | 非会话成员 / 非好友 / 无权限 | 提示并返回上一页 |
| 404 | `NOT_FOUND` | 资源不存在 | 提示并刷新列表 |
| 400 | `VALIDATION_ERROR` | 参数不合法 | 提示 `message` 中的具体原因 |
| 500 | `INTERNAL` | 服务端内部异常 | 通用错误提示，可重试 |

WS 专用错误码（通过 `err` 帧下发）：

| code | 含义 | 处理 |
|---|---|---|
| `AUTH_REPLACED` | 同一账号在新连接登录，当前旧连接被踢下线 | 提示“已在其他设备登录”，不自动重连 |
| `AUTH_INVALID` | `auth` 帧 Token 无效或超时 | 断开，由客户端按登录失效处理 |

**WS 关闭码（close code）**

| close code | 含义 |
|---|---|
| 4001 | 认证失败或 5 秒内未收到 `auth` |
| 4002 | 被新登录连接替换 |
| 4003 | 心跳超时（60 秒未收到任何帧） |
| 1000 | 客户端正常关闭 |

### 1.5 校验规则（冻结）

| 字段 | 规则 |
|---|---|
| `username` | 3–20 位，`^[a-zA-Z0-9_]{3,20}$`，唯一（不区分大小写比较，存储原样） |
| `password` | 6–64 位任意字符，服务端加盐哈希后存储，永不返回 |
| `nickname` | 1–20 个字符（去首尾空格后非空） |
| `avatar` | 可空；字符串 ≤255（内置头像标识如 `avatar_01` 或 URL 均可） |
| `bio` | 可空；≤100 字符 |
| `message`（申请验证语） | 可空；≤100 字符 |
| 群名 `name` | 1–30 字符，去首尾空格后非空 |
| 文本消息 `content` | 1–2000 字符，去首尾空白后非空 |
| `limit` | 1–100，默认 30 |

### 1.6 认证与口令

- 口令哈希：加盐慢哈希（PBKDF2-HMAC-SHA256，随机 16 字节盐，迭代 ≥ 10,000 次）；`users` 表只存 `password_hash` 与 `salt` 的十六进制串。
- JWT：HS256，`sub` = userId，`username`，有效期 **7 天**（`exp`）；密钥由服务端配置提供（环境变量 `SONL_JWT_SECRET`，缺省用开发默认值，仅限本地演示）。

---

## 2. 数据模型（JSON）

### 2.1 User

```json
{
  "id": "usr_5f1c2a9b7d3e4f60",
  "username": "demo1",
  "nickname": "云朵一号",
  "avatar": "avatar_01",
  "bio": "今天也要开心聊天",
  "online": true,
  "lastSeenAt": 1766300000000,
  "createdAt": 1766200000000
}
```

- 绝不包含 `password_hash`、`salt`、`password`。
- `avatar`、`bio` 可为 `null`。
- `online` 为服务端当前连接映射的实时结果；`lastSeenAt` 为最近一次上线/离线时间，可为 `null`。

**用户搜索结果项 `UserSearchItem`** = User 全部字段 + `"isFriend": false`；`q` 按用户名或昵称子串匹配（不区分大小写），排除自己，最多 20 条。

### 2.2 FriendRequest

```json
{
  "id": "fr_1a2b3c4d5e6f7a8b",
  "fromId": "usr_aaaa",
  "toId": "usr_bbbb",
  "status": "pending",
  "message": "我是隔壁的小明",
  "createdAt": 1766300000000,
  "fromUser": { "id": "usr_aaaa", "username": "demo1", "nickname": "云朵一号", "avatar": "avatar_01", "bio": null, "online": true, "lastSeenAt": 1766300000000, "createdAt": 1766200000000 },
  "toUser": { "id": "usr_bbbb", "username": "demo2", "nickname": "云朵二号", "avatar": null, "bio": null, "online": false, "lastSeenAt": 1766290000000, "createdAt": 1766200000000 }
}
```

- `status`：`pending` | `accepted` | `rejected`。
- `message` 可为 `null`。
- REST 与 WS 推送中的 FriendRequest 均带 `fromUser`、`toUser`，方便客户端直接展示。

### 2.3 Message

```json
{
  "id": "msg_9a8b7c6d5e4f3a2b",
  "convId": "conv_0123456789abcdef",
  "senderId": "usr_aaaa",
  "seq": 12,
  "type": "text",
  "content": "你好",
  "clientMsgId": "3f2c1b4a-5d6e-4f70-8a9b-0c1d2e3f4a5b",
  "createdAt": 1766300001234
}
```

- `type`：`text` | `image` | `system`；客户端只能发送 `text`（P1 开放 `image`），`system` 仅服务端生成。
- `clientMsgId`：普通消息必填；`system` 消息可为 `null`。
- `seq`：同一会话内从 1 开始单调递增，**全局展示与排序只认 `seq`**，不按时间排序。
- 可选字段 `readSeq` 不强制返回，客户端不要依赖。

### 2.4 Conversation

```json
{
  "id": "conv_0123456789abcdef",
  "type": "group",
  "name": "周末小分队",
  "avatar": null,
  "ownerId": "usr_aaaa",
  "memberIds": ["usr_aaaa", "usr_bbbb", "usr_cccc"],
  "members": [ /* User[]，按加入时间升序 */ ],
  "peer": null,
  "lastMessage": { /* Message 或 null */ },
  "lastSeq": 12,
  "unread": 3,
  "lastMsgAt": 1766300001234,
  "createdAt": 1766290000000
}
```

- `type`：`single` | `group`。
- 单聊：`name`、`avatar` 为 `null`，`ownerId` 为 `null`，`peer` 为对方 User，`members` 为双方；客户端显示 `peer.nickname` / `peer.avatar`。
- 群聊：`name` 必填，`ownerId` 为群主，`peer` 为 `null`。
- `lastMessage`：该会话 `seq` 最大的一条消息，没有则为 `null`。
- `lastSeq`：该会话当前最大 `seq`，没有消息为 `0`。
- `unread`：对当前请求用户而言，`seq > 我的 last_read_seq` 且 `senderId != 我` 的消息条数。
- `lastMsgAt`：最近一条消息时间；新会话尚无消息时等于 `createdAt`。会话列表按 `lastMsgAt` 倒序（相同则按 `createdAt` 倒序）。
- `POST /api/conversations` 不传 `type` 时按 `single` 处理（兼容旧草案）。

### 2.5 WS 帧信封

```json
{ "t": "msg.send", "id": "c-001", "ts": 1766300001234, "d": { "clientMsgId": "uuid", "convId": "conv_xxx", "type": "text", "content": "你好" } }
```

---

## 3. REST 接口

> 除特别说明外，成功统一返回 HTTP 200 + `{ "data": ... }`。

### 3.1 接口总表与就绪状态

| 方法 | 路径 | 鉴权 | 请求 | 成功 `data` | 主要错误码 | 就绪状态 |
|---|---|---|---|---|---|---|
| GET | `/api/health` | 否 | — | `{status, time, version}` | — | 已上线 |
| POST | `/api/auth/register` | 否 | `{username, password, nickname}` | `{token, user}` | `VALIDATION_ERROR`、`USER_EXISTS` | 已上线 |
| POST | `/api/auth/login` | 否 | `{username, password}` | `{token, user}` | `VALIDATION_ERROR`、`AUTH_BAD_CREDENTIAL` | 已上线 |
| GET | `/api/me` | 是 | — | `User` | `AUTH_INVALID` | 已上线 |
| PATCH | `/api/me` | 是 | `{nickname?, avatar?, bio?}` | `User` | `VALIDATION_ERROR`、`AUTH_INVALID` | 已上线 |
| GET | `/api/users/search?q=` | 是 | `q`（可为空） | `UserSearchItem[]` | `AUTH_INVALID` | 已上线 |
| POST | `/api/friends/requests` | 是 | `{toUserId, message?}` | `FriendRequest` | `VALIDATION_ERROR`、`NOT_FOUND` | 已上线 |
| GET | `/api/friends/requests` | 是 | — | `{incoming: FriendRequest[], outgoing: FriendRequest[]}` | `AUTH_INVALID` | 已上线 |
| POST | `/api/friends/requests/:id/accept` | 是 | — | `{friend: User, conversation: Conversation}` | `NOT_FOUND`、`FORBIDDEN`、`VALIDATION_ERROR` | 已上线 |
| POST | `/api/friends/requests/:id/reject` | 是 | — | `{ok: true}` | `NOT_FOUND`、`FORBIDDEN`、`VALIDATION_ERROR` | 已上线 |
| GET | `/api/friends` | 是 | — | `User[]`（含 `online`） | `AUTH_INVALID` | 已上线 |
| DELETE | `/api/friends/:userId` | 是 | — | `{ok: true}` | `NOT_FOUND` | 已上线 |
| GET | `/api/conversations` | 是 | — | `Conversation[]` | `AUTH_INVALID` | 已上线 |
| POST | `/api/conversations` | 是 | `{type, memberIds[], name?}` | `Conversation` | `VALIDATION_ERROR`、`FORBIDDEN`、`NOT_FOUND` | 已上线 |
| GET | `/api/conversations/:id/messages` | 是 | `beforeSeq?`、`afterSeq?`、`limit?` | `Message[]`（`seq` 升序） | `FORBIDDEN`、`NOT_FOUND`、`VALIDATION_ERROR` | 已上线 |
| POST | `/api/conversations/:id/members` | 是 | `{userIds[]}` | `Conversation` | `FORBIDDEN`、`NOT_FOUND`、`VALIDATION_ERROR` | 已上线 |
| DELETE | `/api/conversations/:id/members/:userId` | 是 | — | `{ok: true}` | `FORBIDDEN`、`NOT_FOUND` | 已上线 |
| POST | `/api/conversations/:id/read` | 是 | `{seq}` | `{ok: true}` | `FORBIDDEN`、`NOT_FOUND`、`VALIDATION_ERROR` | 已上线 |
| GET | `/api/groups` | 是 | — | `Conversation[]`（仅 `type=group`） | `AUTH_INVALID` | 已上线 |

### 3.2 健康检查

`GET /api/health` →

```json
{ "data": { "status": "ok", "time": 1766300000000, "version": "1.0.0" } }
```

### 3.3 账号（A1）

- `POST /api/auth/register`：校验 `username`/`password`/`nickname`；用户名已存在（不区分大小写）→ 409 `USER_EXISTS`；成功创建用户并直接返回 `{token, user}`。
- `POST /api/auth/login`：用户不存在或口令不匹配统一返回 401 `AUTH_BAD_CREDENTIAL`（不泄露账号是否存在）。
- `GET /api/me`：返回当前用户最新资料。
- `PATCH /api/me`：只更新传入的字段；至少传一个；`nickname` 不能为空；返回更新后的 `User`。
- Token 载荷：`{sub: userId, username, iat, exp}`，`exp = iat + 7d`。

### 3.4 好友（D3 实现，协议先冻结）

- `GET /api/users/search?q=`：`q` 去空格后为空返回 `[]`；否则按 `username` 或 `nickname` 子串匹配（不区分大小写），排除自己，最多 20 条；返回 `UserSearchItem[]`（带 `isFriend`）。
- `POST /api/friends/requests`：
  - `toUserId == 自己` → 400 `VALIDATION_ERROR`；目标不存在 → 404 `NOT_FOUND`；
  - 已是好友 → 400 `VALIDATION_ERROR`（message：“已经是好友”）；
  - 对方已向我发过 `pending` 申请 → 400 `VALIDATION_ERROR`（message：“对方已向你发送申请，请直接同意”）；
  - 我已向对方发过 `pending` 申请 → 幂等返回该申请，不新建、不重复推送；
  - 否则新建 `pending` 申请，向对方在线连接推送 `friend.request` 帧。
- `GET /api/friends/requests`：只返回 `pending` 状态的 `incoming`（`toId=我`）与 `outgoing`（`fromId=我`），按 `createdAt` 倒序，元素带 `fromUser`/`toUser`。
- `POST /api/friends/requests/:id/accept`：仅 `toId` 可操作（否则 403 `FORBIDDEN`）；不存在 404；非 `pending` → 400 `VALIDATION_ERROR`；事务内：申请置 `accepted`、写入双向 `friendships`、复用或新建单聊会话；向申请人推送 `friend.request`（`request.status=accepted` 且带 `conversation`）。重复调用已接受的申请返回 400。
- `POST /api/friends/requests/:id/reject`：仅 `toId` 可操作；申请置 `rejected`；向申请人推送 `friend.request`（status=rejected）。成功返回 `{ok: true}`。
- `GET /api/friends`：返回好友 `User[]`，`online` 实时，排序：在线优先、再按昵称。
- `DELETE /api/friends/:userId`：非好友返回 404 `NOT_FOUND`；删除双向好友关系；**保留已有会话**，但此后该单聊 `msg.send` 返回 `FORBIDDEN`（message：“对方已不是你的好友”）。

### 3.5 会话与消息

- `GET /api/conversations`：返回当前用户所在全部会话，按 `lastMsgAt` 倒序；字段见 2.4。
- `POST /api/conversations`：
  - `type=single`：`memberIds` 必须恰好为 `[peerId]`；`peerId != 自己`；必须是好友否则 403 `FORBIDDEN`；若双方已有单聊则直接返回该会话（不重复创建），否则新建并返回；新会话创建时向对方推送 `conversation.new`。
  - `type=group`：`name` 必填；`memberIds` ≥1（创建者自动加入，总成员数 ≥2）；成员必须都是创建者好友（否则 403 `FORBIDDEN`）；成员不存在 404 `NOT_FOUND`；创建者角色 `owner`，其余 `member`；向其他新成员推送 `conversation.new`。
- `GET /api/conversations/:id/messages`：
  - 非成员 403 `FORBIDDEN`；会话不存在 404 `NOT_FOUND`；`beforeSeq` 与 `afterSeq` 不能同时传（400）；`limit` 默认 30、范围 1–100；
  - `afterSeq`：返回 `seq > afterSeq` 的消息，**按 seq 升序取最早的至多 limit 条**（用于补拉）；
  - `beforeSeq`：返回 `seq < beforeSeq` 的消息，按 seq 降序取最近 limit 条后反转为升序（用于上滑加载历史）；
  - 都不传：返回最新 limit 条，升序；
  - 返回数组始终按 `seq` 升序。
- `POST /api/conversations/:id/members`：仅群聊；调用者必须是群成员；`userIds` 去重且非空，已在群内的忽略；被邀请人必须存在，否则 404；新成员 `last_read_seq` 初始化为当前 `lastSeq`；向新成员推送 `conversation.new`；返回更新后的 `Conversation`。
- `DELETE /api/conversations/:id/members/:userId`：仅群聊；`userId == 调用者` 表示退群，否则仅群主可移除他人（否则 403）；被移除者不再收到该群推送；群主退群且仍有成员时，群主转移给最早加入的其他成员；返回 `{ok: true}`。
- `POST /api/conversations/:id/read`：仅成员；`seq` 为非负整数，服务端取 `min(seq, lastSeq)` 并与旧值取最大写入（单调不回退）；同时向其他在线成员广播 `msg.read` 帧。成功 `{ok: true}`。

---

## 4. WebSocket 帧

### 4.1 帧总表与就绪状态

| 方向 | `t` | `d` | 说明 | 就绪状态 |
|---|---|---|---|---|
| C→S | `auth` | `{token}` | 连接后首帧，5 秒内未认证断开 | 已上线 |
| S→C | `auth.ok` | `{userId, serverTime}` | 鉴权成功 | 已上线 |
| S→C | `err` | `{code, message, refId?}` | 错误；`refId` 为请求帧 `id` | 已上线 |
| C→S | `ping` | `{ts}` | 客户端每 20 秒发送一次 | 已上线 |
| S→C | `pong` | `{ts}` | 原样回传 `ts` | 已上线 |
| C→S | `msg.send` | `{clientMsgId, convId, type, content}` | 发送消息 | 已上线 |
| S→C | `msg.ack` | `{clientMsgId, msgId, convId, seq, createdAt}` | 仅回给发送者 | 已上线 |
| S→C | `msg.new` | `{message: Message}` | 推给会话内其他在线成员 | 已上线 |
| C→S | `msg.read` | `{convId, seq}` | 已读进度上报 | 已上线 |
| S→C | `msg.read` | `{convId, userId, seq}` | 广播给其他在线成员 | 已上线 |
| C→S | `typing` | `{convId, typing}` | 输入中状态 | 未开始 |
| S→C | `typing` | `{convId, userId, typing}` | 广播给其他在线成员 | 未开始 |
| S→C | `presence` | `{userId, online, lastSeenAt}` | 上下线广播给好友 | 已上线 |
| S→C | `friend.request` | `{request: FriendRequest, conversation?: Conversation}` | 新申请推给被申请人；同意/拒绝推给申请人 | 已上线 |
| S→C | `conversation.new` | `{conversation: Conversation}` | 被拉入新会话/群，或单聊首次创建 | 已上线 |

### 4.2 连接生命周期

1. 客户端连接 `/ws`，5 秒内发送 `{"t":"auth","id":"...","d":{"token":"<jwt>"}}`。
2. 校验成功 → 回 `auth.ok`；若该 `userId` 已有在线连接，先向旧连接发送 `err(code=AUTH_REPLACED)` 并以 close code 4002 关闭旧连接，再登记新连接；向好友广播 `presence(online=true)`；更新 `users.last_seen_at`。
3. 校验失败或超时 → 发送 `err(code=AUTH_INVALID)`（可能时）并以 close code 4001 关闭。
4. 心跳：客户端每 20 秒发 `ping`；服务端收到回 `pong`（同 `ts`）；服务端每 10 秒扫描，最后一次收到任何帧超过 **60 秒**即关闭连接（4003）。
5. 断开（任意原因）：从连接映射移除；仅当该连接仍是该用户当前连接时，向好友广播 `presence(online=false, lastSeenAt=now)` 并更新 `last_seen_at`。
6. 未认证连接上收到除 `auth` 以外的帧 → `err(AUTH_INVALID)` 并关闭（4001）。
7. 已认证连接重复发送 `auth` → `err(VALIDATION_ERROR)`，保持原连接不变。

### 4.3 `msg.send` 处理（A3 核心）

1. 校验：`clientMsgId`、`convId`、`type`、`content` 合法；会话存在且发送者是成员，否则 `err`（`NOT_FOUND` / `FORBIDDEN` / `VALIDATION_ERROR`），`refId` 回传请求 `id`。
2. 单聊额外校验：双方仍是好友，否则 `FORBIDDEN`（“对方已不是你的好友”）。
3. 幂等去重：若 `messages.client_msg_id` 已存在：
   - 同一发送者且同一会话：**不新增消息、不分配新 seq、不重发 `msg.new`**，只重发 `msg.ack`（使用已有 `msgId/seq/createdAt`）；
   - 不同发送者或不同会话：`err(VALIDATION_ERROR)`（`clientMsgId` 冲突）。
4. 新消息（单事务）：`seq = COALESCE(MAX(seq),0)+1`（按 convId）；生成 `msg_` ID；写入 `messages`；更新 `conversations.last_msg_at = createdAt`。
5. 回发送者 `msg.ack`；向会话内**除发送者外的全部在线成员**逐个推送 `msg.new`（含发送者之外的所有连接映射；群聊即扇出）。
6. 离线成员不推送，上线后通过 `afterSeq` 补拉。

### 4.4 `msg.read` 与 `typing`

- `msg.read`（C→S）：校验成员身份；同 REST `/read` 逻辑更新 `last_read_seq`（单调不回退）；向会话内其他在线成员广播 `{convId, userId, seq}`。
- `typing`（C→S）：校验成员身份；广播给会话内其他在线成员 `{convId, userId, typing}`；服务端在最后一次 `typing=true` 后 3 秒自动补发一次 `typing=false`（期间收到新的 `typing=true` 则重新计时）。

### 4.5 `friend.request` 推送规则

- 新申请创建：只推给被申请人（`toId`）的在线连接，`d = {request}`，`request.status=pending`。
- 同意：推给申请人，`d = {request(status=accepted), conversation}`。
- 拒绝：推给申请人，`d = {request(status=rejected)}`。
- 推送失败（对方离线）不影响 REST 结果，客户端通过 `GET /api/friends/requests` 获取。

### 4.6 `conversation.new` 推送规则

- 建群/拉人：推给每个新加入的成员（不含操作者本人）。
- 单聊首次创建：推给非创建者一方；若会话已存在则不推送。

---

## 5. 排序、补拉与去重规则

1. 会话内消息排序、游标一律用 `seq`（升序）。
2. 客户端发送：本地先以 `status=sending` 乐观插入（主键 `clientMsgId`）；收到 `msg.ack` 后写入 `msgId`、`seq`、`createdAt`，状态改为 `sent`。
3. 客户端接收：`msg.new` / `afterSeq` 补拉的消息按 `clientMsgId`（或 `id`）唯一键 `INSERT OR IGNORE` 去重，再按 `seq` 排序。
4. 重连成功后：对每个本地会话记录 `lastSeq`，调用 `GET /api/conversations/:id/messages?afterSeq=<lastSeq>&limit=100`，若返回条数等于 limit 则继续以最后一条 `seq` 补拉，直到返回不足 limit 条；全程幂等去重。
5. 自己发送的消息不会通过 `msg.new` 回来；若通过补拉拿到自己的消息，按 `clientMsgId` 与本地记录合并。

---

## 6. 数据库表结构（SQLite，冻结）

> 所有语句必须幂等（`CREATE TABLE/INDEX IF NOT EXISTS`），服务端启动时自动执行。数据库文件 `server/data/sonl.db`（不入库）。

```sql
CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  username TEXT UNIQUE NOT NULL,
  password_hash TEXT NOT NULL,
  salt TEXT NOT NULL,
  nickname TEXT NOT NULL,
  avatar TEXT,
  bio TEXT,
  created_at INTEGER NOT NULL,
  last_seen_at INTEGER
);

CREATE TABLE IF NOT EXISTS friend_requests (
  id TEXT PRIMARY KEY,
  from_id TEXT NOT NULL,
  to_id TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending',
  message TEXT,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS friendships (
  user_id TEXT NOT NULL,
  friend_id TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (user_id, friend_id)
);

CREATE TABLE IF NOT EXISTS conversations (
  id TEXT PRIMARY KEY,
  type TEXT NOT NULL,
  name TEXT,
  avatar TEXT,
  owner_id TEXT,
  last_msg_at INTEGER,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS conversation_members (
  conv_id TEXT NOT NULL,
  user_id TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'member',
  joined_at INTEGER NOT NULL,
  last_read_seq INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (conv_id, user_id)
);

CREATE TABLE IF NOT EXISTS messages (
  id TEXT PRIMARY KEY,
  conv_id TEXT NOT NULL,
  sender_id TEXT NOT NULL,
  seq INTEGER NOT NULL,
  type TEXT NOT NULL DEFAULT 'text',
  content TEXT NOT NULL,
  client_msg_id TEXT UNIQUE,
  created_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_messages_conv_seq ON messages(conv_id, seq);
CREATE INDEX IF NOT EXISTS idx_messages_conv_created ON messages(conv_id, created_at);
CREATE INDEX IF NOT EXISTS idx_members_user ON conversation_members(user_id);
CREATE INDEX IF NOT EXISTS idx_friend_requests_to_status ON friend_requests(to_id, status);
CREATE INDEX IF NOT EXISTS idx_friend_requests_from_status ON friend_requests(from_id, status);
```

**服务端实现约束**

- 单连接访问 SQLite；写操作使用事务；`WAL` 模式开启。
- `messages.seq` 的分配与插入必须在同一事务内完成（`BEGIN IMMEDIATE`），保证同会话单调递增不重复。
- 客户端本地表 `messages_local` / `conversations_local` 复用服务端 `messages` / `conversations` 结构，额外增加 `status`（sending/sent/failed）与 `sync_state` 两列；`client_msg_id` 作为唯一键去重（见 `docs/development.md` §4.2 与本文件 §6 表结构）。

---

## 7. 演示种子数据约定（A3 / A7 使用）

- 账号：`demo1` / `demo2` / `demo3`，口令均为 `123456`。
- 好友关系与演示会话：D2 最小 seed 为 `demo1` 与 `demo2` 互为好友；D3 补齐 `demo1`/`demo2`/`demo3` 三人互为好友、1 个三人群与 3 个单聊，历史消息总计 50 条（群 20 条 + 3 个单聊各 10 条），支持通过 `SONL_SEED_MESSAGE_COUNT` 扩容且幂等。

---

## 8. 变更记录

| 版本 | 日期 | 变更 | 说明 |
|---|---|---|---|
| v0.1 | 2026-12-21 | 草案 | `docs/development.md` 第 5 节 |
| v1.0 | 2026-12-21 | 冻结 | 拆出独立协议；补齐数据模型完整字段、校验规则、错误码与 WS 关闭码、分页/补拉语义、单连接替换策略、幂等 `msg.send` 流程、好友/会话接口细则、就绪状态列 |
| v1.0 | 2026-12-21 | 状态更新（无协议变更） | A2 上线：WS `auth` / `auth.ok` / `err` / `ping` / `pong` / `presence` 就绪状态改为“已上线” |
| v1.0 | 2026-12-21 | 状态更新（无协议变更） | A3 上线（提前 D2）：REST `GET /api/conversations`、`GET /api/conversations/:id/messages` 与 WS `msg.send` / `msg.ack` / `msg.new` 就绪状态改为“已上线” |
| v1.0 | 2026-12-21 | 引用修正（无协议变更） | 客户端本地表约定并入本文 §6，旧引用 `docs/development.md §5.5` 移除 |
| v1.0 | 2026-12-22 | 状态更新（无协议变更） | A3b/A4/A5 上线：好友 REST（搜索/申请/同意/拒绝/列表/删除）、`POST /api/conversations`、`GET /api/groups`、群成员增删、`POST /api/conversations/:id/read`、WS `msg.read`、`friend.request`、`conversation.new` 就绪状态改为“已上线”；`typing` 仍未实现 |
| v1.0 | 2026-12-22 | 措辞澄清（无协议变更） | §7 明确 seed 历史消息总计 50 条（群 20 条 + 3 个单聊各 10 条），支持扩容且幂等 |
