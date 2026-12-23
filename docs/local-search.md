# D 部分：本地持久化与搜索接入说明（D0~D2）

> 状态：2026-12-23 集成修复 Step 40~41 已完成接线：本地落库接入 C 的发送/ACK/接收/补拉链路，`/search` 路由、首页与聊天页会话内搜索入口、`msgId` 定位高亮均已可用，DAO/控制器/页面单测通过（`sqflite_common_ffi` dev 依赖）。真机断网重开与搜索定位待 D5/D6 验证。  
> 原则：D 只写 `app/lib/data/local/`、`app/lib/data/repositories/local_message_repository.dart`、`app/lib/features/search/`，不修改 B/C 文件（集成修复阶段经用户授权跨目录接线）。

## 1. 已实现文件

| 文件 | 作用 |
|---|---|
| `app/lib/data/local/app_database.dart` | sqflite 打开/建表/迁移；`sonl_local.db` 不入库 |
| `app/lib/data/local/models/local_models.dart` | LocalMessage / LocalConversation / LocalContact / SearchHit |
| `app/lib/data/local/dao/message_dao.dart` | 乐观发送、ACK、失败、批量幂等写入、分页、lastSeq、清空 |
| `app/lib/data/local/dao/conversation_dao.dart` | 会话缓存、未读统计、最后消息摘要 |
| `app/lib/data/local/dao/search_dao.dart` | 关键字转义、消息/联系人/群聊搜索、会话内搜索 |
| `app/lib/data/repositories/local_message_repository.dart` | 对 C 暴露的仓储接口（D 本地模型） |
| `app/lib/features/search/search_controller.dart` | Riverpod 搜索状态与 300ms 防抖控制器 |
| `app/lib/features/search/search_page.dart` | `/search` 页面：分组、高亮、点击定位 |

## 2. 表结构

- `messages_local(client_msg_id PRIMARY KEY, id, conv_id, sender_id, seq, type, content, created_at, status, sync_state)`
- `conversations_local(id PRIMARY KEY, type, name, avatar, owner_id, last_msg_at, created_at, last_seq, unread, last_msg_preview, sync_state)`
- `contacts_local(id PRIMARY KEY, username, nickname, avatar, bio, is_friend, updated_at)`

索引：`(conv_id, seq)`、`created_at DESC`、`sender_id`、`last_msg_at DESC`、`(username, nickname)`。

## 3. B 需要配合的两件事

1. `app/pubspec.yaml` 增加依赖：`sqflite`、`path`、`path_provider`、`flutter_riverpod`、`go_router`、`rive`。
2. 在 `core/router/app_router.dart` 注册搜索页：

```dart
GoRoute(path: '/search', builder: (_, __) => const SearchPage()),
```

搜索页路由参数为可选：

```dart
context.go('/search?convId=<会话ID>&q=<关键字>');
```

如需会话内搜索，B/C 直接传 `SearchPage(convId: convId)` 亦可。

## 4. C 的接入点

聊天页通过 `LocalMessageRepository` 落库，不直接写 SQL：

```dart
final repo = LocalMessageRepository();

// 发送时乐观插入
await repo.insertSending(LocalMessage(
  clientMsgId: uuid,
  convId: convId,
  senderId: myId,
  content: text,
  createdAt: DateTime.now().millisecondsSinceEpoch,
));

// 收到 msg.ack
await repo.markAcked(clientMsgId, id: msgId, seq: seq, createdAt: createdAt);

// 收到 msg.new / 补拉
await repo.upsertFromServer(serverMessages);

// 上滑加载历史
final page = await repo.pageLocal(convId, beforeSeq: oldestSeq, limit: 30);
```

断网重开历史完整：页面只从 `pageLocal` 读取，不依赖网络。  
去重：`client_msg_id` 主键 + `INSERT OR IGNORE`。  
排序：全部按 `seq`，不用 `created_at`。

## 5. 搜索行为

- 输入 300ms 防抖后查询；
- 全局搜索分组：消息 / 联系人 / 群聊；
- 结果按时间倒序，关键字高亮；
- 点击消息跳 `/chat/<convId>?msgId=<msgId>`，由 C 滚动定位；
- 关键字中的 `%`、`_` 已转义，避免通配符误匹配；
- 1 万条消息目标 500ms 内返回（LIKE 查询 + 限制每组 50 条）。

## 6. 联调状态

- [x] B 建好 `app/` 后运行 `flutter pub get` / `analyze`
- [x] B 注册 `/search` 路由并在会话列表放搜索入口（另支持 `/search?q=&convId=` 与聊天页会话内搜索入口）
- [x] C 在 WS ACK / new / 补拉处调用仓储
- [x] 点击消息跳转 `/chat/:convId?msgId=` 并高亮/滚动定位（2026-12-23 单测验证）
- [ ] 真机验证断网重开与搜索定位
