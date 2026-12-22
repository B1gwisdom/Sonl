# Sonl 项目实施清单（总览）

> 课程：SW1005 Flutter 移动应用开发（2026-2027 第一学期期末考查）
> 演示：12/28、12/29 课堂（S104）；提交：12/27（周日）前，报告 + `flutter clean` 后源码包 → FTP `172.16.3.242` / `upload_2907` / `SW1005/教学班/`
> 团队：4 人（A 服务端与通信 / B 框架与账号 / C 聊天核心 / D 记录搜索+Rive+部署+报告）
> 历史明细：D1/D2 见 `docs/archive/steps-2026-12-21.md`；方案 B、D3 与 A 部分已完成明细见 `docs/archive/steps-2026-12-22.md`；逐日任务见 `docs/plan.md`。
> 维护规则：本文件只保留总览、待办与归档索引；**已完成步骤明细默认不加载**，仅在需要查历史时按需查阅 `docs/archive/`。

## 文档体系

| 文档 | 用途 | 维护人 |
|---|---|---|
| `docs/agent-context.md` | Agent/新人最小入口：当前状态、任务路由表、常用命令 | A |
| `docs/steps.md`（本文件） | 总览、里程碑、分部索引、当前计划 | 队长 A |
| `docs/steps_server.md` | A 部分可执行步骤（A0 ~ A7，含已完成摘要） | A |
| `docs/steps_core.md` | B 部分可执行步骤（B0 ~ B7） | B |
| `docs/steps_chat.md` | C 部分可执行步骤（C0 ~ C7） | C |
| `docs/steps_extras.md` | D 部分可执行步骤（D0 ~ D7） | D |
| `docs/requirements.md` | 需求文档：评分映射、功能/非功能需求、分工、验收清单 | 全员评审 |
| `docs/development.md` | 统一开发文档：结构、启动、边界、规范、发布、排障 | 全员 |
| `docs/protocol.md` | 通信协议与数据模型（冻结，唯一真相源） | A |
| `docs/plan.md` | 逐日排期（D1~D8）：每日目标、时间块、分工、晚集成检查点、兜底 | 全员 |
| `docs/handbook.md` | 协作与演示手册：新手 Git 指南、砍需求顺序、演示脚本、答辩问答 | 全员 |
| `docs/archive/` | 已完成清单与历史记录归档（默认不加载，按需查） | — |
| `docs/timeline.md` | 旧时间线入口（跳转到 `docs/plan.md` / `docs/handbook.md`） | — |

> 本文件只保留总览与索引，不重复各步细节；每一步的“目标 / 涉及文件 / 完成判据”看对应分部文件或归档，逐日任务与评分进度看 `docs/plan.md`。

## 当前入口

- 今天/接下来做什么：`docs/plan.md` 对应日期卡片
- 未完成步骤：`docs/steps_server.md`（A6、A7）与 `steps_core/chat/extras.md`
- Agent 任务入口：`docs/agent-context.md`
- 已完成明细归档（**默认不读**，仅查历史时按需打开）：
  - `docs/archive/steps-2026-12-21.md`：D1/D2、A0~A3 明细
  - `docs/archive/steps-2026-12-22.md`：方案 B（Step 11~17）、D3 A 部分（Step 18~23）、D3 收尾修复（Step 24~28）、A 部分已完成步骤明细

## 步骤总览

| Step | 对应阶段 | 内容 | 状态 |
|---|---|---|---|
| 0~4 | M0~M1 | 文档体系与协议冻结 + 服务端 A0~A3（账号/WS/单聊） | ✅ 2026-12-21 |
| 5 | M1 | 客户端骨架 + 登录 + 列表页（B0 ~ B5、C0 ~ C2） | ⏳ 待开始 |
| 6 | M2 | 群聊 + 未读提示 + 本地记录搜索（A4 ~ A5、C3 ~ C5、D0 ~ D2） | ⏳ 待开始 |
| 7 | M2 | 原创 Rive 资产与集成（D3 ~ D4） | ⏳ 待开始 |
| 8 | M3 | 局域网部署 + 真机 APK（A6、D5） | ⏳ 待开始 |
| 9 | M3 | 交互打磨、验收自测（C6 ~ C7、D6、A7） | ⏳ 待开始 |
| 10 | M4 | 报告、打包、FTP 提交与彩排（D7） | ⏳ 待开始 |
| 29 | D3 集成 | 合并 B/C/D 三个 PR 到本地 main | ✅ 2026-12-23 |
| 30 | D3 集成 | 基线验证并评估与预期一致性 | ✅ 2026-12-23 |
| 31 | DOC | 追加本次会话记忆（待授权） | ✅ 2026-12-23 |

## 已完成批次（已归档）

| Step | 对应阶段 | 内容 | 状态 |
|---|---|---|---|
| 11~17 | DOC | Agent 上下文优化（方案 B） | ✅ 2026-12-21（已归档） |
| 18~23 | D3 | A 部分：好友 REST / 群聊 / 已读 / seed | ✅ 2026-12-22（已归档） |
| 24~28 | D3 修复 | WS 重连 / 群主判断 / 格式化 / 文档同步 | ✅ 2026-12-22（已归档） |

> 以上批次的目标、涉及文件、完成判据与执行记录见 `docs/archive/steps-2026-12-22.md`；A0~A5 + A3b 的 `steps_server.md` 明细也已并入该归档。

## 分部步骤索引

| 部分 | 步骤文件 | 步骤数 | 对应评分 |
|---|---|---|---|
| A 服务端与通信 | `docs/steps_server.md` | 9（A0~A7 + A3b） | 及时通信 10、支撑私聊群聊与部署 |
| B 框架与账号 | `docs/steps_core.md` | 8（B0~B7） | 页面 10、样式 10 |
| C 聊天核心 | `docs/steps_chat.md` | 8（C0~C7） | 私聊群聊与提示 10 |
| D 记录搜索+Rive+部署+报告 | `docs/steps_extras.md` | 8（D0~D7） | 记录搜索 10、Rive 10、安卓 10、报告 10 |

## 里程碑（12/21 – 12/27）

> 逐日任务、分工、集成检查点与兜底见 `docs/plan.md`（D1~D8）。

| 日期 | 阶段 | 目标 |
|---|---|---|
| 12/21（一） | M0 | 选型、需求、契约冻结、文档体系；A0~A3 已提前完成 |
| 12/22（二） | M1 | 客户端骨架、注册登录、会话列表、单聊实时收发打通（B/C/D） |
| 12/23（三） | M2 | 建群、群广播、未读角标、应用内提示、好友 REST、记录搜索 |
| 12/24（四） | M2 | 本地库 + 搜索页、Rive 4 处集成、竖向切片 |
| 12/25（五） | M3 | release APK 真机跑通完整链路，服务端局域网可用 |
| 12/26（六） | M3 | 样式统一、异常路径、AC 清单全绿、20:00 封版 |
| 12/27（日） | M4 | 报告定稿、`flutter clean` 打包、FTP 上传、演示彩排 |

---

## 当前计划（待确认）

> 背景：已查到 3 个来自伙伴 fork 的开放 PR，均以 `cbe95bd` 为 base、与本地 `main` 无文件重叠、GitHub 标记 `mergeable=true`：
> - PR #1（B，`xiaoxinyyds6:feat/B-shell`）：Flutter 工程骨架 + 主题（B0~B1），仅新增 `app/` 与改 `docs/steps_core.md`。
> - PR #2（C，`B1gwisdom:member-c-chat`）：聊天页/群聊/未读通知（C0~C4），新增 `app/lib/core/notifications`、`app/lib/features/chat` 与 4 个测试；未改 pubspec/入口/路由。
> - PR #3（D，`zhoushangbing:feat/D-search-rive`）：本地库/搜索页/Rive 资产/部署与报告文档（D0~D4 部分），新增 `app/lib/data/local`、`app/lib/features/search`、`app/lib/rive`、`app/assets/rive`、`docs/*`、`tool/package.ps1` 并改 `docs/steps_extras.md`；未改 pubspec/入口/路由。
>
> 预检风险（验证时确认）：B 的 `app/pubspec.yaml` 要求 Dart `^3.13.7`，本机 Dart 为 3.13.2；C 需要 `flutter_local_notifications`，D 需要 `sqflite`/`path`/`path_provider`/`rive` 并注册 `assets/rive/`，两者均未加入 pubspec；三个模块均未接入 `main.dart`/`app.dart`/路由。

| Step | 目标 | 涉及文件 | 完成判据 |
|---|---|---|---|
| 29 | 按 B → C → D 顺序合并 PR #1/#2/#3 到本地 `main`，不推送远端 | 三个 PR 涉及的文件（`app/**`、`docs/steps_core.md`、`docs/steps_extras.md`、`docs/*`、`tool/package.ps1`）、`docs/steps.md` 状态列；记忆文件留到 Step 31 | 产生 3 个独立 merge commit（`--no-ff`），工作区干净；若冲突立即停止并汇报 |
| 30 | 做只读基线验证并评估“当前代码是否符合预期”：静态检查依赖/入口/路由/协议与预期缺口；在不改动仓库源码的前提下（必要时用临时副本）尝试 `flutter pub get`/`analyze`/`test` 并记录结果 | 只读检查仓库；临时副本仅放 `C:\Users\Administrator\AppData\Local\Temp\opencode\` | 输出验证结果与缺口清单（依赖、SDK 约束、路由/入口接入、模块完成度、文档状态一致性），给出结论与后续建议；不擅自修复 |
| 31 | 仅在用户同意后，按既有方式追加本次会话记忆并同步 `index.md` 当前状态/日期指针；不重构已有内容（除非用户明确要求优化） | `memory/2026-12-22.md`（追加）、`memory/index.md`（追加当日指针与同步状态）、`docs/steps.md` 状态列 | 记忆记录实际合并/验证结果；若用户未授权则跳过并保留状态说明 |

---

## 执行记录

- 2026-12-21：D1/D2（Step 3、4.1~4.4.5，含 A0~A3）完成 → 明细见 `docs/archive/steps-2026-12-21.md`。
- 2026-12-21：Agent 上下文优化（Step 11~17）完成 → 明细见 `docs/archive/steps-2026-12-22.md`。
- 2026-12-22：D3 A 部分（Step 18~23）完成；`dart analyze` 0 issue，`dart test` 78 项通过。
- 2026-12-22：D3 收尾修复（Step 24~28）完成；`dart analyze` 0 issue，`dart test` 80 项通过，`dart format` 通过。
- 2026-12-22：`docs/steps.md` 与 `docs/steps_server.md` 精简，已完成明细归档至 `docs/archive/steps-2026-12-22.md`。
- 2026-12-23：查询并合并 B/C/D 三个开放 PR（`dfd24fb`/`836f655`/`000e206`），完成只读与临时副本基线验证并追加记忆；未推送远端，集成缺口与后续方案见执行记录及 `memory/2026-12-23.md`。
