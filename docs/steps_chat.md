# C 部分：聊天核心交互 — 执行清单

> 负责人：C
> 目标：把服务端的实时能力变成可用的聊天体验：会话页、单聊/群聊、发送状态、未读提示、输入中与已读。
> 技术栈：Flutter + Riverpod（StateNotifier/AsyncNotifier）+ web_socket_channel + flutter_local_notifications
> 覆盖评分：私聊群聊与消息提示 10 分、及时通信（客户端侧）。

> **阅读指引**：仅负责 C 部分时读本文件 + `docs/protocol.md` §4 + `docs/development.md` §4.2；查当前任务看「步骤总览」。

## 步骤总览

| Step | 对应阶段 | 内容 | 状态 |
|---|---|---|---|
| C0 | M0 | WebSocket 客户端封装 | ✅ 2026-12-23（`core/ws/`，auth/心跳/指数退避/状态徽标） |
| C1 | M1 | 聊天页骨架与消息气泡 | ✅ 2026-12-23（真实历史 + WS 连接横幅） |
| C2 | M1 | 单聊收发与乐观更新 | ✅ 2026-12-23（`WsChatTransport` + 失败重试 + `afterSeq` 补拉） |
| C3 | M2 | 群聊与群详情 | ✅ 2026-12-23（发送者昵称/头像，群详情接 REST） |
| C4 | M2 | 未读角标与应用内提示 | ✅ 2026-12-23（初版：全局 WS 收件箱 + 横幅跳转 + 本地通知；真机通知待验） |
| C5 | M2 | 输入中、在线状态、已读 | ⏳ P2 后置（`typing` 不做；已读上报已接 REST） |
| C6 | M3 | 长列表性能与异常路径 | ⏳ 待开始 |
| C7 | M4 | 交互打磨与演示走查 | ⏳ 待开始 |

---

## C0 WebSocket 客户端封装

- 目标：单例 WS 服务，负责连接、鉴权帧、心跳、指数退避重连、帧分发到 Riverpod。
- 涉及文件：`app/lib/core/ws/ws_client.dart`、`ws_state.dart`、`frame_parser.dart`、`ws_providers.dart`。
- 完成判据：登录后自动连接并收到 `auth.ok`；断网后 1/2/4/8s 重连成功；连接状态在 UI 可见（顶部提示条）；帧按类型分发到对应 Notifier。
- 依赖：A2 帧协议、B3 网络层。
- 评分项：及时通信 10、AC-10、AC-12、AC-13。

## C1 聊天页骨架与消息气泡

- 目标：`/chat/:convId` 页面结构、消息列表、时间分组、输入栏、发送按钮。
- 涉及文件：`app/lib/features/chat/chat_page.dart`、`widgets/message_bubble.dart`、`widgets/chat_input_bar.dart`、`widgets/time_divider.dart`。
- 完成判据：自己/对方气泡左右区分；同分钟消息合并；跨天显示日期；输入栏随键盘上移不遮挡。
- 依赖：B2 组件、B7 路由。
- 评分项：页面 10、样式 10、AC-19。

## C2 单聊收发与乐观更新

- 目标：发送即插入本地（sending）→ ACK 置成功 → 失败可重发；接收端实时追加并滚动到底。
- 涉及文件：`app/lib/features/chat/chat_controller.dart`、`data/repositories/message_repository.dart`（接口由 B 提供）。
- 完成判据：双端 300ms 内显示；失败消息有红色感叹号与重发菜单；重复 ACK 不产生重复气泡。
- 依赖：C0、C1、A3。
- 评分项：私聊群聊 10、及时通信 10、AC-11、AC-14。

## C3 群聊与群详情

- 目标：群消息展示发送者昵称/头像；群详情页含成员网格、邀请、退群。
- 涉及文件：`app/lib/features/chat/widgets/group_message_bubble.dart`、`features/groups/group_detail_page.dart`。
- 完成判据：群内消息显示发送者；邀请后新成员立即可见；退群后回到列表且会话消失。
- 依赖：C2、A4。
- 评分项：私聊群聊 10、AC-15。

## C4 未读角标与应用内提示

- 目标：未读计数、角标清零、应用内横幅、后台系统通知。
- 涉及文件：`app/lib/features/chat/notifiers/unread_notifier.dart`、`core/widgets/in_app_banner.dart`、`core/notifications/local_notifier.dart`。
- 完成判据：非当前会话来消息弹横幅并可跳转；进入会话角标归零；后台收到消息出系统通知；通知权限被拒时降级为角标。
- 依赖：C2、B2。
- 评分项：消息提示 10、AC-16、AC-17、AC-18。

## C5 输入中、在线状态、已读

- 目标：`typing` 与 `presence` 帧的收发与展示；单聊已读标记。
- 涉及文件：`app/lib/features/chat/widgets/typing_indicator.dart`、`core/ws/handlers/presence_handler.dart`。
- 完成判据：对方输入时顶部显示"正在输入…"并在 3s 后消失；好友列表在线点实时变化；已读回执随 `msg.read` 更新。
- 依赖：C2、A5。
- 评分项：私聊群聊 10（体验加成）。

## C6 长列表性能与异常路径

- 目标：消息列表虚拟化、图片缓存、断网/空态/加载失败处理。
- 涉及文件：`app/lib/features/chat/chat_page.dart`、`widgets/message_list.dart`。
- 完成判据：1000 条消息滚动无明显掉帧；上滑分页无重复；断网时输入栏提示离线且允许排队发送。
- 依赖：C2、D1（本地库）。
- 评分项：AC-19、NFR-01。

## C7 交互打磨与演示走查

- 目标：统一微交互（按钮反馈、发送动画、滚动回弹），配合 D 做 Rive 触发点。
- 涉及文件：`app/lib/features/chat/`。
- 完成判据：发送成功有轻量动效；连续快速发送不卡顿；演示脚本走查一遍无阻断。
- 依赖：C1 ~ C6。
- 评分项：交互流畅、答辩印象。
