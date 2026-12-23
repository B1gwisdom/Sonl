import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/colors.dart';
import '../../core/theme/decorations.dart';
import '../../core/widgets/unread_badge.dart';
import '../../core/ws/ws_client.dart';
import '../auth/auth_controller.dart';
import '../contacts/contacts_page.dart';
import '../groups/groups_page.dart';
import 'conversation_list_page.dart';

/// 主框架：底部三 Tab（消息 / 联系人 / 群聊），统一顶栏与退出登录。
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  late int _index = widget.initialIndex;

  static const _titles = ['消息', '联系人', '群聊'];

  @override
  void didUpdateWidget(covariant HomeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialIndex != widget.initialIndex) {
      _index = widget.initialIndex;
    }
  }

  void _logout() {
    ref.read(authControllerProvider.notifier).logout();
  }

  @override
  Widget build(BuildContext context) {
    final wsClient = ref.watch(wsClientProvider);
    final inbox = ref.watch(chatInboxProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_index]),
        actions: [
          ListenableBuilder(
            listenable: wsClient,
            builder: (context, _) => _ConnectionBadge(state: wsClient.state),
          ),
          if (_index == 0)
            IconButton(
              tooltip: '搜索',
              onPressed: () => context.push('/search'),
              icon: const Icon(Icons.search_rounded),
            ),
          IconButton(
            tooltip: '退出登录',
            onPressed: _logout,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: IndexedStack(
          index: _index,
          children: const [
            ConversationListPage(),
            ContactsPage(),
            GroupsPage(),
          ],
        ),
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: inbox,
        builder: (context, _) {
          final unreadTotal = inbox.unread.total;
          return NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (value) => setState(() => _index = value),
            destinations: [
              NavigationDestination(
                icon: AppUnreadBadge(
                  count: unreadTotal,
                  child: const Icon(Icons.chat_bubble_outline_rounded),
                ),
                selectedIcon: AppUnreadBadge(
                  count: unreadTotal,
                  child: const Icon(Icons.chat_bubble_rounded),
                ),
                label: '消息',
              ),
              const NavigationDestination(
                icon: Icon(Icons.people_alt_outlined),
                selectedIcon: Icon(Icons.people_alt_rounded),
                label: '联系人',
              ),
              const NavigationDestination(
                icon: Icon(Icons.group_outlined),
                selectedIcon: Icon(Icons.group_rounded),
                label: '群聊',
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 顶栏实时连接状态指示：已连接 / 连接中 / 重连中 / 未认证 / 离线。
class _ConnectionBadge extends StatelessWidget {
  const _ConnectionBadge({required this.state});

  final WsClientState state;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (state.status) {
      WsConnectionStatus.connected => ('已连接', AppColors.success),
      WsConnectionStatus.connecting => ('连接中', AppColors.warning),
      WsConnectionStatus.reconnecting => ('重连中', AppColors.warning),
      WsConnectionStatus.unauthorized => ('未认证', AppColors.danger),
      WsConnectionStatus.disconnected => ('离线', AppColors.danger),
    };
    final tooltip = state.status == WsConnectionStatus.reconnecting
        ? '$label（第 ${state.attempt} 次）'
        : label;
    return Tooltip(
      message: tooltip,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(label, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}
