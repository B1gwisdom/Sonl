import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:rive/rive.dart';

/// Sonl 原创 Rive 动画的通用包装。
///
/// 由 D 部分独占维护，不依赖 B 的 core/widgets，也不修改 C 的聊天页。
/// 业务侧通过 [trigger] 计数变化触发状态机中的 trigger 输入；
/// 资产缺失时降级为静态占位，不阻塞页面。
class SonlRiveView extends StatefulWidget {
  const SonlRiveView({
    super.key,
    required this.asset,
    required this.stateMachine,
    required this.inputName,
    this.trigger = 0,
    this.width = 160,
    this.height = 90,
    this.fit = BoxFit.contain,
    this.semanticLabel,
  });

  final String asset;
  final String stateMachine;
  final String inputName;

  /// 每次自增表示触发一次动画；0 表示只播放待机态。
  final int trigger;

  final double width;
  final double height;
  final BoxFit fit;
  final String? semanticLabel;

  @override
  State<SonlRiveView> createState() => _SonlRiveViewState();
}

class _SonlRiveViewState extends State<SonlRiveView> {
  StateMachineController? _controller;
  SMITrigger? _input;
  int? _lastTrigger;
  bool _assetReady = false;
  bool _assetFailed = false;

  @override
  void initState() {
    super.initState();
    _lastTrigger = widget.trigger;
    _preloadAsset();
  }

  @override
  void didUpdateWidget(covariant SonlRiveView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.asset != oldWidget.asset) {
      _controller = null;
      _input = null;
      _assetReady = false;
      _assetFailed = false;
      _preloadAsset();
    }
    if (widget.trigger != _lastTrigger) {
      _lastTrigger = widget.trigger;
      _fire();
    }
  }

  Future<void> _preloadAsset() async {
    try {
      await rootBundle.load(widget.asset);
      if (mounted) setState(() => _assetReady = true);
    } catch (_) {
      if (mounted) setState(() => _assetFailed = true);
    }
  }

  void _onInit(Artboard artboard) {
    final controller = StateMachineController.fromArtboard(
      artboard,
      widget.stateMachine,
    );
    if (controller == null) {
      // 状态机名不匹配时仍显示静态画面，不让页面崩溃。
      if (mounted) setState(() => _assetFailed = true);
      return;
    }
    artboard.addController(controller);
    final input = controller.findInput<bool>(widget.inputName);
    if (!mounted) return;
    setState(() {
      _controller = controller;
      _input = input is SMITrigger ? input : null;
    });
    if ((_lastTrigger ?? 0) > 0) _fire();
  }

  void _fire() {
    _input?.fire();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Widget _fallback() {
    final theme = Theme.of(context);
    return Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(
        Icons.auto_awesome_rounded,
        color: theme.colorScheme.primary,
        size: widget.height * 0.42,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_assetFailed) return _fallback();
    if (!_assetReady)
      return SizedBox(width: widget.width, height: widget.height);

    return Semantics(
      label: widget.semanticLabel ?? '动画',
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: RiveAnimation.asset(
          widget.asset,
          stateMachines: [widget.stateMachine],
          onInit: _onInit,
          fit: widget.fit,
        ),
      ),
    );
  }
}
