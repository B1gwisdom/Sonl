# Sonl 原创 Rive 动画制作说明（D3/D4）

> 制作时间：2026-12-21  
> 工具：本机 OpenRive 0.2.14（本地编辑器 + MCP 编程接口）  
> 原则：四个工程均从 blank 模板新建，图形、时间线、状态机、触发条件全部自定义；未使用 OpenRive 自带示例动画。

## 1. 资产与触发契约

| 文件 | 场景 | 状态机 | 触发输入（trigger） | 说明 |
|---|---|---|---|---|
| `app/assets/rive/login_success.riv` | 登录成功 | `LoginSM` | `play` | 粉色徽章 + 对勾弹入、光晕扩散 |
| `app/assets/rive/empty_state.riv` | 会话/搜索空态 | `EmptySM` | `poke` | 聊天气泡漂浮、三点呼吸，点击轻弹 |
| `app/assets/rive/send_delight.riv` | 发送消息成功 | `SendSM` | `burst` | 五角星轻摆、四角星迸发、中心弹跳 |
| `app/assets/rive/bell.riv` | 通知铃铛 | `BellSM` | `ring` | 铃身摇摆、红点脉冲，点击放大反馈 |

> 设计约定：`.riv` 内只放纯图形动画，不内嵌中文字体/文案，避免 OpenRive 默认字体缺 CJK 字形导致方块乱码，也便于多语言与 UI 解耦。文案由 Flutter/页面层在动画旁展示。

每个文件都包含：

- 一个 `idle` 循环时间线，用于常驻待机表现；
- 一个 `action` 一次性时间线，用于交互反馈；
- 一个 State Machine（Entry → idle → action → idle）；
- 一个与 data-binding property 同名的经典 `trigger` 输入，兼容 `rive` Flutter 包的 `StateMachineController.findInput`；
- 一个画板级 `click` listener，可在预览中直接点击触发。

状态机输入名与资产文件名即为 Flutter 侧集成契约，B/C 只需按下列路径触发，不需要改 D 的资产。

## 2. 原创证据

- `rive-projects.json`：记录每个工程的 OpenRive 工程 ID、编辑器 URL、状态机/属性/时间线清单和诊断结果。
- 四个 `.riv` 均已通过 `diagnose_project`：`valid=true`，`roundTripsByteIdentically=true`。
- `inspect_riv` 可复核：每个文件 1 个 artboard、2 条时间线、1 个状态机、1 个 trigger 输入、1 个 data-binding trigger 属性、1 个 listener。
- 工程仍保留在 OpenRive 本地数据库，可按 `rive-projects.json` 中的 `editor_url` 打开继续编辑。

## 3. Flutter 集成（D4）

D 提供独立组件 `app/lib/rive/sonl_rive_view.dart`，不占用 B 的 `core/widgets` 和 C 的 `features/chat`：

```dart
SonlRiveView(
  asset: 'assets/rive/login_success.riv',
  stateMachine: 'LoginSM',
  inputName: 'play',
  width: 160,
  height: 90,
  trigger: loginSuccessTrigger, // 状态变化时 +1
)
```

接入点建议（由 B/C 在自己文件里引入，D 不修改）：

| 场景 | 接入方 | 触发时机 |
|---|---|---|
| 登录成功 | B：`features/auth/login_page.dart` | 登录接口返回成功、跳转首页前 |
| 空状态 | B：`core/widgets` 空态组件 / 搜索页 | 列表数据为空 |
| 发送惊喜 | C：`features/chat/` 发送成功回调 | `msg.ack` 到达且状态置 sent |
| 通知铃铛 | C：通知横幅/角标组件 | 收到 `msg.new` 或点击铃铛 |

资源缺失时组件显示静态粉色占位图标，不阻塞页面（FR-6.4）。

## 4. 需要在 pubspec 注册的资源

`app/pubspec.yaml` 由 B 维护；D 不修改。集成修复 Step 32（2026-12-23）已在 `flutter: assets:` 中注册：

```yaml
- assets/rive/
```

依赖：`rive: ^0.13.0`（本组件与 0.13.x 的 `StateMachineController` / `SMITrigger` / `RiveAnimation` API 兼容；0.14.x 已移除这些旧 API，本项目固定 0.13.x）。Step 32 已验证组件在 `rive ^0.13.0` 下可编译（`flutter analyze` 0 error），四处业务接入留待 D4。
