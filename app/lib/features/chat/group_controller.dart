import 'package:flutter/foundation.dart';

import 'group_member.dart';
import 'group_repository.dart';

/// 群详情和聊天页共享同一份群成员状态。
class GroupController extends ChangeNotifier {
  GroupController({required ChatGroup group, required this.repository})
    : _group = group;

  ChatGroup _group;
  final GroupRepository repository;
  bool _disposed = false;

  ChatGroup get group => _group;

  Future<List<GroupMember>> availableFriends() async {
    final friends = await repository.listFriends();
    final members = _group.members.map((member) => member.id).toSet();
    return friends.where((member) => !members.contains(member.id)).toList();
  }

  Future<void> invite(List<String> ids) async {
    final group = await repository.invite(_group.id, ids);
    if (_disposed) return;
    _group = group;
    notifyListeners();
  }

  Future<void> leave() => repository.leave(_group.id, _group.currentUserId);

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
