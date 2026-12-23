# Sonl 文档总目录

> 本文件是 `docs/` 下全部 Markdown 文档的唯一全量导航：先看这里，按“讲什么 / 给谁看 / 默认是否必读”找到对应文档，再打开正文。
> 维护约定：在 `docs/` 下新增、移动或废弃 `.md` 时，同步更新本目录；其他文档只保留最小入口指引，不再各自维护全量清单。

## 最常看的 5 篇

| 场景 | 先看 |
|---|---|
| 新人 / Agent 开场 | [`agent-context.md`](agent-context.md)（最小入口、当前状态、任务路由、常用命令） |
| 现在做到哪一步、接下来做什么 | [`steps.md`](steps.md)（总览、待办、归档索引） |
| 对接接口 / WebSocket / 数据模型 | [`protocol.md`](protocol.md)（冻结契约，唯一真相源） |
| 跑项目、目录结构、分工边界与规范 | [`development.md`](development.md)（统一开发文档） |
| 需求范围、评分映射、验收清单 | [`requirements.md`](requirements.md)（需求文档） |

## 1. 入口导航

| 文档 | 讲什么 | 给谁看 | 维护人 | 默认必读 |
|---|---|---|---|---|
| [`index.md`](index.md) | 本文件：全部文档的分类说明、角色/任务速查与维护约定 | 所有人 | 全员 | ✅ |
| [`agent-context.md`](agent-context.md) | Agent / 新人最小入口：现状快照、目录速查、任务 → 最小必读表、常用命令、红线 | Agent、新加入成员 | A | ✅ |
| [`timeline.md`](timeline.md) | 历史跳转页：原时间线已拆到 `plan.md` / `handbook.md`，仅保留防断链 | 查旧链接的人 | — | ❌ |

## 2. 需求与契约

| 文档 | 讲什么 | 给谁看 | 维护人 | 默认必读 |
|---|---|---|---|---|
| [`requirements.md`](requirements.md) | 需求文档：项目目标与范围、评分映射、功能/非功能需求、信息架构与页面清单、团队分工、验收清单 AC-01~AC-30 | 全员（写代码可只读对应章节） | 全员评审 | ❌（按需） |
| [`protocol.md`](protocol.md) | 通信协议与数据模型（v1.0 冻结）：通用约定、JSON 模型、REST 接口、WebSocket 帧、排序/补拉/幂等、SQLite 表结构、seed 约定、变更记录 | A 必读；B/C/D 对接接口必读 | A（改协议须升版本并通知全员） | ❌（按需，对接/改协议时必读） |

## 3. 开发与实现

| 文档 | 讲什么 | 给谁看 | 维护人 | 默认必读 |
|---|---|---|---|---|
| [`development.md`](development.md) | 统一开发文档：项目结构、启动方式、架构与分层、接口边界、编码规范、构建发布、排障、变更记录 | 全员 | 全员（变更需群内说明） | ❌（按需） |
| [`local-search.md`](local-search.md) | D 部分专项说明（D0~D2）：本地 SQLite 表/DAO/仓储、搜索行为、B/C 接入点与当前状态 | D、需要接入本地记录/搜索的 B/C | D | ❌ |
| [`rive/README.md`](rive/README.md) | D 部分专项说明（D3/D4）：4 个原创 Rive 资产与触发契约、原创证据、Flutter 组件用法与集成点 | D、需要调用 Rive 的 B/C | D | ❌ |

## 4. 计划与步骤

| 文档 | 讲什么 | 给谁看 | 维护人 | 默认必读 |
|---|---|---|---|---|
| [`steps.md`](steps.md) | 实施清单总览：步骤总览表、里程碑、分部索引、当前/已完成计划、执行记录、归档索引 | 全员 | 队长 A | ✅ |
| [`steps_server.md`](steps_server.md) | A 部分执行清单（A0~A7 + A3b）：步骤总览、已完成摘要、A6/A7 待办与完成判据 | A、需要对接服务端的人 | A | ❌（按需） |
| [`steps_core.md`](steps_core.md) | B 部分执行清单（B0~B7）：步骤总览、已完成摘要、B6/B7 待办与完成判据 | B、需要了解客户端框架进度的人 | B | ❌（按需） |
| [`steps_chat.md`](steps_chat.md) | C 部分执行清单（C0~C7）：步骤总览、已完成摘要、C5~C7 待办与完成判据 | C、需要了解聊天核心进度的人 | C | ❌（按需） |
| [`steps_extras.md`](steps_extras.md) | D 部分执行清单（D0~D7）：步骤总览、已完成摘要、D4~D7 待办与完成判据 | D、需要了解搜索/Rive/部署/报告进度的人 | D | ❌（按需） |
| [`plan.md`](plan.md) | 逐日排期（D1~D8）：每天目标、时间块、分工、晚集成检查点、风险与兜底 | 全员 | 全员 | ❌（按需，每天看当天卡片） |
| [`handbook.md`](handbook.md) | 协作与演示手册：新手 Git 指南、砍需求顺序、演示脚本、答辩问答与提交检查 | 全员 | 全员 | ❌（按需） |

## 5. 交付与验收

| 文档 | 讲什么 | 给谁看 | 维护人 | 默认必读 |
|---|---|---|---|---|
| [`deploy.md`](deploy.md) | D5 安卓真机打包与部署：环境、服务端启动、客户端构建、安装验证、演示组网、提交打包步骤 | D、A、负责打包提交的人 | D | ❌ |
| [`acceptance.md`](acceptance.md) | D6 验收自测记录：AC-01~AC-30 状态与证据、遗留问题登记 | 全员（验收/封版时看） | D 汇总 | ❌ |
| [`report.md`](report.md) | D7 课程综合报告：项目概述、架构、协议、功能实现、Rive、安卓部署、分工、总结、资料清单（初稿，含待填项） | D 汇总，全员供稿 | D 汇总，全员供稿 | ❌ |
| [`worklog_D.md`](worklog_D.md) | D 部分工作日志：按日期记录 D 的实际改动与佐证，用于工作量评分与答辩 | D、答辩佐证查阅者 | D | ❌ |

## 6. 归档（默认不加载）

> 已完成步骤明细与历史执行记录，默认不读入上下文；仅在查历史细节或用户要求时按需查阅。当前状态以 `steps.md` 与 `memory/index.md` 为准。

| 文档 | 讲什么 | 给谁看 | 维护人 | 默认必读 |
|---|---|---|---|---|
| [`archive/steps-2026-12-21.md`](archive/steps-2026-12-21.md) | 2026-12-21 归档：D1/D2 执行清单与记录（含 A0~A3 明细） | 查历史细节的人 | — | ❌ |
| [`archive/steps-2026-12-22.md`](archive/steps-2026-12-22.md) | 2026-12-22 归档：Agent 上下文优化（方案 B）、D3 A 部分、D3 收尾修复、A 部分已完成步骤明细与原执行记录 | 查历史细节的人 | — | ❌ |

## 7. 按角色 / 任务速查

| 我要做什么 | 先读 | 再按需 |
|---|---|---|
| 新人 / Agent 开场 | `agent-context.md` + `steps.md`（另按 `AGENTS.md` 读 `memory/index.md` 与当日日文件） | 本目录 |
| 写服务端接口 / WS | `protocol.md` §1~§4 + `server/` 对应代码 | `protocol.md` §5~§6、`development.md` §4.3 |
| 修改协议 / 数据模型 | `protocol.md` 全文 | 通知 A 升版本并同步全员 |
| 客户端框架 / 页面 / UI | `development.md` §2/§4.2/§6/§7 + `steps_core.md` | `requirements.md` §5 |
| 聊天核心 / WS 客户端 | `protocol.md` §4 + `steps_chat.md` | `development.md` §4.2 |
| 本地记录 / 搜索 / Rive / 安卓 / 报告 | `steps_extras.md` + `development.md` §8 | `local-search.md`、`rive/README.md`、`deploy.md`、`report.md` |
| 今天做什么 / 排期 | `plan.md` 当天卡片 + `steps.md` | `handbook.md` |
| 验收 / 封版 / 提交 / 答辩 | `acceptance.md` + `handbook.md` | `deploy.md`、`requirements.md` §9 |
| 查历史细节 | `archive/` 对应日期文件 | `memory/archive/` |

## 8. 加载与维护约定

- **默认加载**：`agent-context.md` + `steps.md`（另按 `AGENTS.md` 读 `memory/index.md` 与当日日文件）。
- **按需加载**：本目录中标注 ❌ 的文档，按第 7 节任务路由只读相关章节，不要通读全部。
- **归档不默认加载**：`archive/` 仅在排查历史或用户要求时打开。
- **可信度优先级**：代码与测试 > `protocol.md` > `steps_*.md` > 排期 / 历史文档。
- **文档变更**：新增 / 移动 / 废弃文档时更新本目录；`docs/require.docx` 为课程考查方案原件（非 Markdown，不在本表逐条展开）。
