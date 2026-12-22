import 'package:flutter/material.dart';

import '../../core/notifications/in_app_banner.dart';
import '../../core/notifications/local_notifier.dart';
import 'chat_message.dart';
import 'chat_page.dart';
import 'group_member.dart';
import 'group_repository.dart';
import 'notifiers/chat_inbox.dart';
import 'notifiers/message_notice.dart';
import 'widgets/unread_badge.dart';

/// C4 独立演示入口，使用本地消息和模拟通知。
class InboxDemoPage extends StatefulWidget {
  const InboxDemoPage({super.key});

  @override
  State<InboxDemoPage> createState() => _InboxDemoPageState();
}

class _InboxDemoPageState extends State<InboxDemoPage> {
  final _navigator = GlobalKey<NavigatorState>();
  final _backend = MockLocalNotificationBackend();
  late final _inbox = ChatInbox(localNotifier: LocalNotifier(_backend));
  late final _demoGroup = createDemoGroup();
  bool _groupVisible = true;
  int _sequence = 0;
  String? _feedback;

  String _name(String id) => id == 'study-group' ? '学习群' : '小明';

  void _receive(String id, [int count = 1]) {
    if (id == 'study-group' && !_groupVisible) return;
    for (var i = 0; i < count; i++) {
      final serial = ++_sequence;
      final sender = id == 'study-group' ? '小满' : '小明';
      _inbox.receive(
        MessageNotice(
          convId: id,
          conversationName: _name(id),
          senderName: sender,
          isGroup: id == 'study-group',
          message: ChatMessage(
            id: 'demo-incoming-$serial',
            content: '你好，这是第 $serial 条模拟消息。',
            createdAt: DateTime.now(),
            isMine: false,
            senderId: sender,
            senderNickname: sender,
          ),
        ),
      );
    }
  }

  Future<void> _open(String id) async {
    if (id != 'xiaoming' && id != 'study-group') return;
    if (id == 'study-group' && !_groupVisible) return;
    if (!_inbox.isForeground) _inbox.setForeground(true);
    final previous = _inbox.unread.viewingConversation;
    _inbox.setViewing(id);
    final result = await _navigator.currentState!.push<String>(
      MaterialPageRoute(
        builder: (_) {
          ChatGroup? group;
          GroupRepository? repository;
          if (id == 'study-group') {
            group = ChatGroup(
              id: id,
              name: _name(id),
              currentUserId: _demoGroup.group.currentUserId,
              members: _demoGroup.group.members,
            );
            repository = MockGroupRepository(group, const [
              GroupMember(id: 'peer-1', nickname: '云朵二号'),
              GroupMember(id: 'peer-2', nickname: '小满'),
              GroupMember(id: 'peer-3', nickname: '桃桃'),
              GroupMember(id: 'peer-4', nickname: '星星'),
            ]);
          }
          return ChatPage(
            convId: id,
            peerNickname: _name(id),
            group: group,
            groupRepository: repository,
            inbox: _inbox,
            onSimulateIncoming: () => _receive(id),
            onSimulateOther: id == 'xiaoming'
                ? () => _receive('study-group', 3)
                : null,
          );
        },
      ),
    );
    if (!mounted) return;
    if (id == 'study-group' && result == id) _groupVisible = false;
    _inbox.setViewing(previous);
    setState(() {});
  }

  Future<void> _permission() async {
    final allowed = await _inbox.localNotifier.requestPermission();
    if (mounted) setState(() => _feedback = allowed ? '模拟通知已开启' : '模拟通知权限未开启');
  }

  @override
  void dispose() {
    _inbox.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return InboxBannerHost(
      inbox: _inbox,
      onOpenConversation: _open,
      child: Navigator(
        key: _navigator,
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('未读消息演示')),
            body: AnimatedBuilder(
              animation: _inbox,
              builder: (context, _) => ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    '未读总数 ${_inbox.unread.total}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  for (final id in [
                    'xiaoming',
                    if (_groupVisible) 'study-group',
                  ])
                    Card(
                      child: ListTile(
                        title: Text(_name(id)),
                        trailing: UnreadBadge(
                          count: _inbox.unread.count(id),
                          child: const Icon(Icons.chat_bubble_outline),
                        ),
                        onTap: () => _open(id),
                      ),
                    ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => _receive('xiaoming'),
                    child: const Text('模拟小明发消息'),
                  ),
                  OutlinedButton(
                    onPressed: _groupVisible
                        ? () => _receive('study-group', 3)
                        : null,
                    child: const Text('模拟学习群收到 3 条'),
                  ),
                  OutlinedButton(
                    onPressed: _permission,
                    child: const Text('开启模拟系统通知'),
                  ),
                  SwitchListTile(
                    title: const Text('模拟 App 在后台'),
                    value: !_inbox.isForeground,
                    onChanged: (value) => _inbox.setForeground(!value),
                  ),
                  OutlinedButton(
                    onPressed: _backend.lastNotification == null
                        ? null
                        : _backend.tapLast,
                    child: const Text('点击模拟系统通知'),
                  ),
                  if (_feedback != null) Text(_feedback!),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
