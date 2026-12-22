# D 部分工作日志（记录搜索 + Rive + 部署 + 报告）

> 用于工作量评分与答辩佐证。按日期追加，不覆盖。

## 2026-12-21

- 克隆仓库并只读梳理 A/B/C/D 边界：确认 A 独占 `server/`、B 独占 `app/lib/core/` 与主要 features、C 独占 `core/ws` 与 `features/chat/`；D 仅写 `app/lib/data/local/`、`features/search/`、`assets/rive/`、`docs/report.md` 等。
- 读取考查方案文档与 `docs/steps_extras.md`，确认 D 评分覆盖：聊天记录保存与搜索 10、原创 Rive 动画 10、安卓部署 10、综合报告 10。
- 完成 D0~D2 代码：
  - `app_database.dart`：sqflite 建表 v1、三张本地表与索引、卸载可重建；
  - `message_dao.dart` / `conversation_dao.dart` / `search_dao.dart` / `local_models.dart`；
  - `local_message_repository.dart`：对 C 暴露消息落库与搜索接口；
  - `search_page.dart` / `search_controller.dart`：300ms 防抖、分组、高亮、跳转定位。
- 完成 D3/D4 资产与组件：
  - 用本机 OpenRive 0.2.14 的本地编辑接口从 blank 模板创建 4 个工程，导出 `login_success.riv`、`empty_state.riv`、`send_delight.riv`、`bell.riv`；
  - 每个工程含 idle/action 时间线、State Machine、trigger 输入与点击 listener；四个文件均通过 `diagnose_project`；
  - 新增 D 独占组件 `app/lib/rive/sonl_rive_view.dart`，支持计数触发与资源缺失降级。
- 完成部署与报告准备：`docs/deploy.md`、`tool/package.ps1`、`docs/acceptance.md`、`docs/report.md` 初稿、`docs/local-search.md`、`docs/rive/README.md`。
- 所有新增 Dart 文件通过 `dart format` 语法检查；未修改 A/B/C 任何文件。
- 待办：B 建好 `app/` 后补依赖与路由；C 接入本地仓储；真机打包与 FTP 上传需用户确认后执行。

## 2026-12-22

- 用 Rive 官方 Web Runtime 加载四个 `.riv` 做可视化验收，发现 OpenRive 默认字体不含 CJK 字形，内嵌中文文本被渲染成方块，且每个文件因内嵌字体膨胀到约 344 KB。
- 修复：从四个 OpenRive 工程中移除中文文本对象及对应关键帧，图形重新居中，重新导出并复验；四个 `.riv` 体积降至 1.3~2.5 KB，画面干净无乱码，`diagnose_project` 全部 `valid=true`，状态机/触发输入/listener 契约不变。
- 更新 `docs/rive/README.md` 与 `docs/rive/rive-projects.json`，明确「动画纯图形、文案由 UI 层提供」的设计约定；在工作区生成独立预览页 `rive-preview.html` 供直观查看。
