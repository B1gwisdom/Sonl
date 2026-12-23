# Sonl Agent 上下文入口

> 先读本文件，再按「任务 → 最小必读」只读所需章节，勿通读全部文档。进度看 `docs/steps.md` 与 `memory/index.md`；规则见 `AGENTS.md`。

## 现状快照（2026-12-23）

- 技术栈：Flutter 客户端 `app/` + Dart shelf 服务端 `server/`；4 人分工：A 服务端 / B 框架账号 / C 聊天 / D 搜索+Rive+部署+报告。
- 仓库：本地 `main` 已合并 B/C/D 三个 PR 并完成 D1~D3 范围集成修复（Step 32~42，2026-12-23；本地提交领先 `origin/main`，未推送）；`docs/steps.md` 记录完整计划与执行记录。
- 客户端 `app/`：B0~B5 + B7 初版（登录/注册/自动登录/路由守卫、三 Tab、会话/好友/群/申请/建群、搜索入口）、C0~C4 初版（真实 WS 客户端/重连、单聊/群聊收发与失败重试、群详情 REST、未读角标/应用内横幅/本地通知）、D0~D3（本地 SQLite 落库同步、搜索页 `/search` 分组高亮与 `msgId` 定位、4 个 Rive 资产编译通过）；`flutter test` 75 项通过，`flutter analyze` 0 error。
- 未做（留后续）：B6 个人/编辑资料/设置页、B7 完整打磨、C5 P2（输入中/已读展示）、C6/C7、D4 Rive 四处集成、D5 安卓打包与真机验证、D6 验收、D7 报告、A6/A7。
- 服务端 A0~A5 + A3b 已上线：账号鉴权、WS 网关/心跳（同账号重连不误广播离线 `presence`）、单聊/群聊 `msg.send→ack/new`、`msg.read`、好友 REST（搜索/申请/同意/拒绝/列表/删除）+ `friend.request`、建群/成员管理（仅群主本人退群转移群主）+ `conversation.new`、会话/消息分页与 `afterSeq` 补拉 REST；seed 为 3 账号互为好友 + 3 单聊 + 1 三人群 + 50 条历史（`SONL_SEED_MESSAGE_COUNT` 可扩容）；`dart analyze` 0 issue、`dart test` 80 项通过、`dart format` 通过。
- 上下文加载：默认只读本文件 + `memory/index.md` + `docs/steps.md`（当前待办）；完整文档目录见 `docs/index.md`；**已完成步骤明细在 `docs/archive/`，默认不读**，仅在查历史细节时按需查阅。
- 协议 `docs/protocol.md` 已冻结（未实现的仅 `typing`）；逐日任务见 `docs/plan.md`。

## 目录速查

- `server/`：Dart 服务端（A 独占）——`bin/`、`lib/{rest,ws,services,models,db,middleware,http}/`、`test/`、`tool/seed.dart`。
- `app/`：Flutter 客户端（B/C/D，分层见 `docs/development.md` §2/§6；`lib/core/{theme,router,network,storage,widgets,ws,notifications}`、`lib/features/{splash,auth,home,contacts,groups,chat,search}`、`lib/data/{models,repositories,local}`、`lib/rive/`）。
- `docs/`：全部项目文档——完整分类与说明见唯一全量目录 `docs/index.md`；`protocol.md` 为唯一真相源；归档默认不加载。
- 根目录：`README.md`、`LICENSE`、`AGENTS.md`（本地规则，已 gitignore）、`memory/`（本地记忆）、`app/`、`server/`。

## 任务 → 最小必读

| 任务 | 先读 | 再按需 |
|---|---|---|
| 任何开场 | 本文件 + `memory/index.md` | `docs/index.md`（按任务查文档）、当日 `memory/YYYY-MM-DD.md` |
| 服务端接口/WS | `docs/protocol.md` §1~§4 + 相关 `server/` 代码 | 协议 §5~§6、`docs/development.md` §4.3 |
| 改协议/模型 | `docs/protocol.md` 全文 | A 升版本并通知全员 |
| 客户端框架/UI | `docs/development.md` §2/§4.2/§6/§7 + `docs/steps_core.md` | `docs/requirements.md` §5 |
| 聊天核心 | `docs/protocol.md` §4 + `docs/steps_chat.md` | `docs/development.md` §4.2 |
| 搜索/Rive/安卓/报告 | `docs/steps_extras.md` + `docs/development.md` §8 | `docs/requirements.md` §9 |
| 排期/今日任务 | `docs/plan.md` 当天卡片 + `docs/steps.md` | `docs/handbook.md` |
| 历史细节（按需） | `docs/archive/`（默认不加载） | `memory/archive/` |

## 常用命令

```powershell
cd server
dart pub get; dart analyze; dart test
dart run bin/server.dart        # 0.0.0.0:8080，默认 DB data/sonl.db
dart run tool/seed.dart         # 幂等 seed：demo1/2/3，口令 123456
curl.exe --noproxy "*" http://127.0.0.1:8080/api/health
```

- 本机验证用 `curl.exe --noproxy "*"` 访问 `127.0.0.1`；客户端命令见 `docs/development.md` §3。

## 红线

- 协议冻结：契约以 `docs/protocol.md` 为准，修改只能由 A 升版本。
- 目录独占：A `server/`；B `app/lib/core/{theme,router,network,storage,widgets}` 等；C `app/lib/core/ws`、`notifications`、`features/chat`；D `app/lib/data/local`、`features/search`、`assets/rive`、`android`、`docs/report.md`。
- 改任何文件前先方案 + `docs/steps.md` + 等确认；禁止未经告知执行 adb；`memory/` 规则见 `AGENTS.md`。
- 可信度：代码与测试 > `docs/protocol.md` > `steps_*.md` > 排期/历史。
- 已完成步骤明细已归档，不默认读入上下文；只在用户要求或排查历史时查阅 `docs/archive/`。
