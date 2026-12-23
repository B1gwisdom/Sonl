import 'package:flutter/material.dart';

import '../../core/widgets/empty_state.dart';

/// 联系人 Tab 占位（Step 36 接入好友列表与申请）。
class ContactsPage extends StatelessWidget {
  const ContactsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.people_alt_outlined,
      title: '联系人即将上线',
      description: '好友列表、添加好友与好友申请将在下一步接入',
    );
  }
}
