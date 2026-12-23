# D 部分：记录搜索 + Rive + 部署 + 报告 — 执行清单

> 负责人：D
> 目标：让消息"留得住、搜得到"，让动画"看得见、有交互"，让项目"装得上、交得出"。
> 技术栈：sqflite + Rive Editor（`.riv`）+ Flutter Rive runtime + Android release 打包
> 覆盖评分：记录搜索 10 分、Rive 10 分、安卓部署 10 分、报告 10 分。

> **阅读指引**：仅负责 D 部分时读本文件 + `docs/requirements.md` §9（AC 清单）与 `docs/development.md` §8；Rive/安卓/报告细节按 Step 查。

## 步骤总览

| Step | 对应阶段 | 内容 | 状态 |
|---|---|---|---|
| D0 | M1 | 本地库 schema 与 DAO | ✅ 2026-12-23（已与 B 工程联调，ffi 单测通过） |
| D1 | M2 | 聊天记录持久化与同步 | ✅ 2026-12-23（已接入 C 发送/ACK/接收/补拉链路） |
| D2 | M2 | 会话内搜索与全局搜索 | ✅ 2026-12-23（`/search` 已接路由与入口，支持 `msgId` 定位高亮） |
| D3 | M2 | 原创 Rive 资产制作 | ✅ 2026-12-21（4 个 `.riv` 已导出并诊断通过，`rive ^0.13.0` 编译通过） |
| D4 | M3 | Rive 集成与状态机驱动 | ⏳ 组件已就绪，待 B/C 调用 |
| D5 | M3 | 安卓真机打包与部署 | ⏳ 待 app 工程与真机 |
| D6 | M4 | 验收自测与缺陷收敛 | ⏳ 待开始 |
| D7 | M4 | 报告撰写、打包与提交 | ⏳ 待开始 |

---

## D0 本地库 schema 与 DAO

- 目标：sqflite 建表（会话、消息、用户缓存），提供 DAO 与迁移策略。
- 涉及文件：`app/lib/data/local/app_database.dart`、`dao/conversation_dao.dart`、`dao/message_dao.dart`。
- 完成判据：首次启动自动建表；版本升级走 `onUpgrade`；DAO 覆盖插入/批量插入/按会话分页/未读统计。
- 依赖：B0 工程骨架。
- 评分项：记录 10、AC-20。

## D1 聊天记录持久化与同步

- 目标：收发的每条消息落库；按 `clientMsgId` 去重、按 `seq` 排序；重连补拉写入。
- 涉及文件：`app/lib/data/repositories/local_message_repository.dart`、`data/local/dao/message_dao.dart`。
- 完成判据：断网重开历史完整；同一消息不重复；上滑分页从本地读，不依赖网络；清空会话可二次确认。
- 依赖：D0、C2。
- 评分项：记录 10、AC-20、AC-21。

## D2 会话内搜索与全局搜索

- 目标：搜索页（`/search`）分组展示消息/联系人/群，关键字高亮，点击定位。
- 涉及文件：`app/lib/features/search/search_page.dart`、`search_controller.dart`、`data/local/dao/search_dao.dart`。
- 完成判据：输入即搜（300ms 防抖）；结果高亮关键字；点击跳到会话并定位到消息；1 万条内 500ms 出结果。
- 依赖：D1、B5（列表入口）。
- 评分项：记录 10、AC-21、AC-22。

## D3 原创 Rive 资产制作

- 目标：用 Rive Editor 自制 4 个动画：登录成功、空状态、发送惊喜、通知铃铛。
- 涉及文件：`app/assets/rive/`（`login_success.riv`、`empty_state.riv`、`send_delight.riv`、`bell.riv`）、`docs/rive/`（工程截图、设计说明）。
- 完成判据：4 个 `.riv` 可在 Rive 编辑器预览；每个含 State Machine 与至少 1 个输入；保留分层截图与制作记录作为原创证据。
- 依赖：无（可与编码并行，尽早开始）。
- 评分项：Rive 10（原创 5）、AC-23。

## D4 Rive 集成与状态机驱动

- 目标：`RiveAnimation` 接入，登录成功/发送成功/铃铛/空态由业务状态触发；失败降级。
- 涉及文件：`app/lib/core/widgets/rive_*.dart`、`features/auth/login_page.dart`（接入点）、`features/chat/`（接入点）。
- 完成判据：登录成功播一次；发送消息触发心形迸发；铃铛点击有反馈；资源缺失时显示静态图不崩溃。
- 依赖：D3、B4/C1。
- 评分项：Rive 10（效果 5）、AC-24、AC-25。

## D5 安卓真机打包与部署

- 目标：release APK，签名配置，API 地址可切换，真机完整链路跑通。
- 涉及文件：`app/android/app/build.gradle.kts`、`app/android/key.properties`（不入库）、`docs/deploy.md`。
- 完成判据：APK 真机安装启动；登录→私聊→群聊→搜索全通；`--dart-define=API_BASE=http://<IP>:8080` 生效；包体 ≤80MB。
- 依赖：A6、C3、D2。
- 评分项：安卓部署 10、AC-26、AC-27、AC-28。

## D6 验收自测与缺陷收敛

- 目标：按 `docs/requirements.md` 第 9 节 AC-01 ~ AC-30 逐项自测，登记缺陷并跟踪。
- 涉及文件：`docs/acceptance.md`（自测记录）。
- 完成判据：P0 项全绿；遗留问题有明确说明；阻断性 bug 为零。
- 依赖：D1 ~ D5。
- 评分项：整体交付质量。

## D7 报告撰写、打包与提交

- 目标：综合报告（实现与核心功能点 5 分 + 个人总结反思 5 分），`flutter clean` 后压缩上传。
- 涉及文件：`docs/report.md`、`tool/package.ps1`、提交压缩包。
- 完成判据：报告含架构图、协议说明、功能截图、Rive 原创证据、每人反思；压缩包解压可运行；已上传 FTP 并核对路径。
- 依赖：D6。
- 评分项：报告 10、交付合规。
