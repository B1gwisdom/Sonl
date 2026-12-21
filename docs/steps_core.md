# B 部分：客户端框架与账号 — 执行清单

> 负责人：B
> 目标：搭出全队共用的 Flutter 工程底座（主题、组件、网络、路由），并交付账号相关页面与好友/会话/群列表页。
> 技术栈：Flutter 3.x + Riverpod + go_router + dio + shared_preferences
> 覆盖评分：页面 10 分、样式 10 分（主责）。

> **阅读指引**：仅负责 B 部分时读本文件 + `docs/development.md` §2/§4.2/§6；跨部分接口见 `docs/protocol.md`；查当前任务看「步骤总览」。

## 步骤总览

| Step | 对应阶段 | 内容 | 状态 |
|---|---|---|---|
| B0 | M0 | Flutter 工程骨架与依赖 | ⏳ 待开始 |
| B1 | M0 | 主题设计系统与视觉规范 | ⏳ 待开始 |
| B2 | M0 | 通用组件库（≥8 个） | ⏳ 待开始 |
| B3 | M1 | 网络层与仓储接口 | ⏳ 待开始 |
| B4 | M1 | 登录、注册、自动登录 | ⏳ 待开始 |
| B5 | M1 | 会话列表、好友列表、群列表页 | ⏳ 待开始 |
| B6 | M2 | 个人页、编辑资料、设置页 | ⏳ 待开始 |
| B7 | M3 | 路由守卫、空态与深色模式 | ⏳ 待开始 |

---

## B0 Flutter 工程骨架与依赖

- 目标：`app/` 可运行，目录分层、lint、依赖与 `--dart-define` 配置就位。
- 涉及文件：`app/pubspec.yaml`、`app/analysis_options.yaml`、`app/lib/main.dart`、`app/lib/core/config/env.dart`。
- 完成判据：`flutter run` 出现占位首页；`flutter analyze` 无 error；`API_BASE` 可通过 `--dart-define` 覆盖。
- 依赖：无（可与 A0 并行）。
- 评分项：工程规范、安卓部署 10（前提）。

## B1 主题设计系统与视觉规范

- 目标：集中定义色板、字号、圆角、间距、阴影，落地粉色系视觉。
- 涉及文件：`app/lib/core/theme/colors.dart`、`typography.dart`、`app_theme.dart`、`decorations.dart`。
- 完成判据：主色/浅粉背景/白卡片/24dp 圆角与模板一致；页面无硬编码 `Color(0x...)`；`ThemeExtension` 暴露自定义令牌。
- 依赖：B0。
- 评分项：样式 10、AC-05。

## B2 通用组件库（≥8 个）

- 目标：封装可复用组件，避免各页面各写一套。
- 涉及文件：`app/lib/core/widgets/`（`primary_button.dart`、`app_text_field.dart`、`user_avatar.dart`、`unread_badge.dart`、`empty_state.dart`、`cloud_header.dart`、`section_title.dart`、`loading_view.dart`）。
- 完成判据：8 个组件均有示例页或单测；组件接受主题令牌而非写死样式；云朵装饰头图可在多页复用。
- 依赖：B1。
- 评分项：样式 10、AC-06。

## B3 网络层与仓储接口

- 目标：dio 封装、Token 注入、统一错误模型、仓储抽象（便于 mock）。
- 涉及文件：`app/lib/core/network/api_client.dart`、`error_mapper.dart`、`app/lib/data/repositories/*.dart`。
- 完成判据：401 自动跳登录；网络异常转为可读提示；仓储接口齐全（auth/user/friend/conversation），C/D 可直接调用。
- 依赖：A1 契约（可先按 `docs/protocol.md` mock）。
- 评分项：页面 10、可维护性。

## B4 登录、注册、自动登录

- 目标：三页流程闭环，Token 持久化，启动判断登录态。
- 涉及文件：`app/lib/features/auth/`、`app/lib/core/storage/token_store.dart`、`app/lib/features/splash/`。
- 完成判据：注册→登录→首页；错误口令有提示；杀进程重开保持登录；退出后无法回退进入首页。
- 依赖：B3、A1。
- 评分项：页面 10、AC-01。

## B5 会话列表、好友列表、群列表页

- 目标：底部三 Tab 主框架 + 三个列表页，含搜索入口与未读角标位。
- 涉及文件：`app/lib/features/home/`、`features/contacts/`、`features/groups/`、`core/router/app_router.dart`。
- 完成判据：列表按最后消息时间倒序；好友页显示在线状态；群页显示群名与成员数；点击进入对应会话/详情；下拉刷新可用。
- 依赖：B2、B3。
- 评分项：页面 10、AC-02、AC-03、AC-04。

## B6 个人页、编辑资料、设置页

- 目标：展示与修改个人资料，设置项集中管理。
- 涉及文件：`app/lib/features/profile/`、`features/settings/`。
- 完成判据：修改昵称/签名后列表与聊天页同步；设置页含提示音、深色模式、退出、关于。
- 依赖：B4。
- 评分项：页面 10、AC-01。

## B7 路由守卫、空态与深色模式

- 目标：鉴权重定向、页面占位态齐全、深色主题可用。
- 涉及文件：`app/lib/core/router/`、`core/theme/app_theme.dart`、各页 `*_empty.dart`。
- 完成判据：未登录访问深链跳登录；每页有空/加载/错误三态；深色模式下文字对比度达标。
- 依赖：B4、B5。
- 评分项：样式 10、AC-07、AC-08、AC-09。
