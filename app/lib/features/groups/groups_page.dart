import 'package:flutter/material.dart';

import '../../core/widgets/empty_state.dart';

/// 群聊 Tab 占位（Step 36 接入群列表与建群）。
class GroupsPage extends StatelessWidget {
  const GroupsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.group_outlined,
      title: '群聊即将上线',
      description: '群列表与创建群聊将在下一步接入',
    );
  }
}
