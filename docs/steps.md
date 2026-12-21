# Sonl 项目实施清单（总览）

> 课程：SW1005 Flutter 移动应用开发（2026-2027 第一学期期末考查）
> 演示：12/28、12/29 课堂（S104）；提交：12/27（周日）前，报告 + `flutter clean` 后源码包 → FTP `172.16.3.242` / `upload_2907` / `SW1005/教学班/`
> 团队：4 人（A 服务端与通信 / B 框架与账号 / C 聊天核心 / D 记录搜索+Rive+部署+报告）
> 历史明细：D1/D2 已完成执行清单与执行记录见 `docs/archive/steps-2026-12-21.md`；逐日任务见 `docs/plan.md`。

## 文档体系

| 文档 | 用途 | 维护人 |
|---|---|---|
| `docs/agent-context.md` | Agent/新人最小入口：当前状态、任务路由表、常用命令 | A |
| `docs/steps.md`（本文件） | 总览、里程碑、分部索引、当前计划 | 队长 A |
| `docs/steps_server.md` | A 部分可执行步骤（A0 ~ A7） | A |
| `docs/steps_core.md` | B 部分可执行步骤（B0 ~ B7） | B |
| `docs/steps_chat.md` | C 部分可执行步骤（C0 ~ C7） | C |
| `docs/steps_extras.md` | D 部分可执行步骤（D0 ~ D7） | D |
| `docs/requirements.md` | 需求文档：评分映射、功能/非功能需求、分工、验收清单 | 全员评审 |
| `docs/development.md` | 统一开发文档：结构、启动、边界、规范、发布、排障 | 全员 |
| `docs/protocol.md` | 通信协议与数据模型（冻结，唯一真相源） | A |
| `docs/plan.md` | 逐日排期（D1~D8）：每日目标、时间块、分工、晚集成检查点、兜底 | 全员 |
| `docs/handbook.md` | 协作与演示手册：新手 Git 指南、砍需求顺序、演示脚本、答辩问答 | 全员 |
| `docs/archive/` | 已完成清单与历史记录归档 | — |
| `docs/timeline.md` | 旧时间线入口（跳转到 `docs/plan.md` / `docs/handbook.md`） | — |

> 本文件只保留总览与索引，不重复各步细节；每一步的"目标 / 涉及文件 / 完成判据"看对应分部文件。逐日任务与评分进度看 `docs/plan.md`。

## 当前入口

- 今天/接下来做什么：`docs/plan.md` 对应日期卡片
- 未完成步骤：`docs/steps_server.md`（A4、A5、A3b、A6、A7）与 `steps_core/chat/extras.md`
- 已完成 D1/D2 明细：`docs/archive/steps-2026-12-21.md`
- Agent 任务入口：`docs/agent-context.md`

## 步骤总览

| Step | 对应阶段 | 内容 | 状态 |
|---|---|---|---|
| 0 | M0 | 选型确认与文档体系建立 | ✅ 2026-12-21 |
| 1 | M0 | 需求文档 `docs/requirements.md` | ✅ 2026-12-21 |
| 2 | M0 | 统一开发文档 + 契约草案 | ✅ 2026-12-21（草案 v0.1） |
| 3 | M0 | 冻结协议与数据模型（拆出 `docs/protocol.md`） | ✅ 2026-12-21（待发群已读） |
| 4 | M1 | 服务端账号 + WS 单聊链路（A0 ~ A3） | ✅ 2026-12-21（A0~A3 已上线） |
| 5 | M1 | 客户端骨架 + 登录 + 列表页（B0 ~ B5、C0 ~ C2） | ⏳ 待开始 |
| 6 | M2 | 群聊 + 未读提示 + 本地记录搜索（A4 ~ A5、C3 ~ C5、D0 ~ D2） | ⏳ 待开始 |
| 7 | M2 | 原创 Rive 资产与集成（D3 ~ D4） | ⏳ 待开始 |
| 8 | M3 | 局域网部署 + 真机 APK（A6、D5） | ⏳ 待开始 |
| 9 | M3 | 交互打磨、验收自测（C6 ~ C7、D6、A7） | ⏳ 待开始 |
| 10 | M4 | 报告、打包、FTP 提交与彩排（D7） | ⏳ 待开始 |

## 分部步骤索引

| 部分 | 步骤文件 | 步骤数 | 对应评分 |
|---|---|---|---|
| A 服务端与通信 | `docs/steps_server.md` | 8（A0~A7） | 及时通信 10、支撑私聊群聊与部署 |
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

## Agent 上下文优化（方案 B，2026-12-21）

> 目标：让 Agent 用更少上下文理解项目；不删除团队需要的文档内容，只做分层、去重、归档与入口指引。
> 来源：用户确认方案 B。Step 11~17 已完成。

### 步骤总览

| Step | 对应阶段 | 内容 | 状态 |
|---|---|---|---|
| 11 | DOC | 拆分时间线为 plan 与 handbook | ✅ 2026-12-21 |
| 12 | DOC | 归档已完成 steps 明细并精简总览 | ✅ 2026-12-21 |
| 13 | DOC | 去重 development §5 并更新文档地图 | ✅ 2026-12-21 |
| 14 | DOC | 新增 Agent 项目入口 agent-context | ✅ 2026-12-21 |
| 15 | DOC | 调整 AGENTS 上下文与记忆加载规则 | ✅ 2026-12-21 |
| 16 | DOC | 为需求协议分步文档加阅读指引 | ✅ 2026-12-21 |
| 17 | DOC | 全量校验、统计与记忆归档记录 | ✅ 2026-12-21 |

### Step 11 — 拆分时间线为 plan 与 handbook

- 做什么：新建 `docs/plan.md`（排期/每日卡片/评分矩阵/固定动作）与 `docs/handbook.md`（Git 手册/砍需求/演示答辩/提交检查）；`docs/timeline.md` 改为跳转页；更新 README/steps/steps_server 引用。
- 涉及文件：`docs/plan.md`、`docs/handbook.md`、`docs/timeline.md`、`README.md`、`docs/steps.md`、`docs/steps_server.md`。
- 完成判据：原时间线内容迁移无丢失；引用指向新路径；plan 可按天定位，handbook 覆盖协作/演示内容。

### Step 12 — 归档已完成 steps 明细并精简总览

- 做什么：新建 `docs/archive/steps-2026-12-21.md` 迁入 D1/D2 执行清单明细与执行记录；`docs/steps.md` 精简为文档体系、总览、分部索引、里程碑、当前入口、优化计划与归档链接。
- 涉及文件：`docs/archive/steps-2026-12-21.md`（新增）、`docs/steps.md`。
- 完成判据：D1/D2 历史明细全部可在归档查到；两份总览表状态完整；`docs/steps.md` 体积较 21.0KB 明显下降。

### Step 13 — 去重 development §5 并更新文档地图

- 做什么：`docs/development.md` §5 契约正文改为指向 `docs/protocol.md` 的入口；客户端本地表约定移入 `docs/protocol.md` §6 并修正旧引用；文档地图补 `agent-context`/`plan`/`handbook`/`archive`；版本升 v0.3 并记录变更。
- 涉及文件：`docs/development.md`、`docs/protocol.md`。
- 完成判据：§5 不再含协议完整副本；全库无指向 `docs/development.md §5.5` 的引用；版本与变更记录已更新。

### Step 14 — 新增 Agent 项目入口 agent-context

- 做什么：新建 `docs/agent-context.md`（现状快照、目录速查、任务 → 最小必读表、常用命令、红线，≤3KB）；`README.md` 仓库结构与文档导航补入口。
- 涉及文件：`docs/agent-context.md`（新增）、`README.md`。
- 完成判据：文件存在且 ≤3KB；能按任务定位最小阅读路径；当前状态准确。

### Step 15 — 调整 AGENTS 上下文与记忆加载规则

- 做什么：`AGENTS.md` 增加“项目上下文入口”；记忆加载改为 `index.md` + 当天日文件，其他日期/归档仅按需读取；新增“日文件：归档与压缩”（3 天前过期归档；当天超 300 行或 20KB 需先征得同意再折叠）。
- 涉及文件：`AGENTS.md`。
- 完成判据：入口与加载规则明确；ADB 约束、先方案后确认、记忆优化默认否等原有规则保持不变。

### Step 16 — 为需求协议分步文档加阅读指引

- 做什么：在 `docs/requirements.md`、`docs/protocol.md` 及 `steps_server/core/chat/extras.md` 顶部元信息后各加 3~5 行“阅读指引”（何时读、最小读法）。
- 涉及文件：`docs/requirements.md`、`docs/protocol.md`、`docs/steps_server.md`、`docs/steps_core.md`、`docs/steps_chat.md`、`docs/steps_extras.md`。
- 完成判据：6 份文档均含阅读指引；原有章节结构与内容未删改。

### Step 17 — 全量校验、统计与记忆归档记录

- 做什么：校验本地文档链接与残留引用；统计优化前后字符/估算 token；追加本次会话记录到 `memory/2026-12-21.md` 并同步 `memory/index.md`；不执行 git commit/push。
- 涉及文件：`memory/2026-12-21.md`、`memory/index.md`。
- 完成判据：本地 Markdown 链接检查全部通过；给出前后对比数据；记忆已追加且索引已更新。

---

## 执行记录

- 2026-12-21：D1/D2 已完成步骤明细与执行记录归档至 `docs/archive/steps-2026-12-21.md`。
- 2026-12-21：方案 B（Step 11~17）全部完成：
  - Step 11：新增 `docs/plan.md`、`docs/handbook.md`；`docs/timeline.md` 27.0KB → 0.4KB 跳转页。
  - Step 12：归档 `docs/archive/steps-2026-12-21.md`；`docs/steps.md` 21.0KB → 约 9KB。
  - Step 13：`docs/development.md` §5 去重并升 v0.3；客户端本地表约定并入 `docs/protocol.md` §6。
  - Step 14：新增 `docs/agent-context.md`（3.0KB），README 导航补入口。
  - Step 15：`AGENTS.md` 增上下文入口与记忆归档/压缩规则，加载改为 index + 当天 + 按需。
  - Step 16：requirements / protocol / 四份 steps 顶部加阅读指引。
  - Step 17：本地 Markdown 链接全部有效；统计与记忆记录完成。
