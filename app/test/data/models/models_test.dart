import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/data/models/conversation.dart';
import 'package:sonl/data/models/friend_request.dart';
import 'package:sonl/data/models/message.dart';
import 'package:sonl/data/models/user.dart';

void main() {
  test('User 与 UserSearchItem 解析', () {
    final user = User.fromJson({
      'id': 'usr_1',
      'username': 'demo1',
      'nickname': '云朵一号',
      'avatar': null,
      'bio': null,
      'online': true,
      'lastSeenAt': 123,
      'createdAt': 100,
    });
    expect(user.displayName, '云朵一号');
    expect(user.online, isTrue);
    expect(user.lastSeenAt, 123);

    final item = UserSearchItem.fromJson({
      'id': 'usr_2',
      'username': 'demo2',
      'nickname': '云朵二号',
      'createdAt': 100,
      'isFriend': true,
    });
    expect(item.isFriend, isTrue);
    expect(item.user.username, 'demo2');
  });

  test('Conversation 解析群聊与单聊标题', () {
    final group = Conversation.fromJson({
      'id': 'conv_1',
      'type': 'group',
      'name': '周末小分队',
      'ownerId': 'usr_1',
      'memberIds': ['usr_1', 'usr_2'],
      'members': [
        {'id': 'usr_1', 'username': 'demo1', 'nickname': '云朵一号', 'createdAt': 1},
      ],
      'peer': null,
      'lastMessage': {
        'id': 'msg_1',
        'convId': 'conv_1',
        'senderId': 'usr_2',
        'seq': 3,
        'type': 'text',
        'content': '你好',
        'clientMsgId': 'c-1',
        'createdAt': 999,
      },
      'lastSeq': 3,
      'unread': 2,
      'lastMsgAt': 999,
      'createdAt': 100,
    });
    expect(group.isGroup, isTrue);
    expect(group.title, '周末小分队');
    expect(group.lastMessage?.content, '你好');
    expect(group.members.single.nickname, '云朵一号');

    final single = Conversation.fromJson({
      'id': 'conv_2',
      'type': 'single',
      'name': null,
      'memberIds': ['usr_1', 'usr_2'],
      'members': <Object>[],
      'peer': {
        'id': 'usr_2',
        'username': 'demo2',
        'nickname': '云朵二号',
        'createdAt': 1,
      },
      'lastMessage': null,
      'lastSeq': 0,
      'unread': 0,
      'lastMsgAt': 100,
      'createdAt': 100,
    });
    expect(single.title, '云朵二号');
    expect(single.displayAvatar, isNull);
  });

  test('FriendRequestList 解析 incoming/outgoing', () {
    final list = FriendRequestList.fromJson({
      'incoming': [
        {
          'id': 'fr_1',
          'fromId': 'usr_2',
          'toId': 'usr_1',
          'status': 'pending',
          'message': '我是小明',
          'createdAt': 10,
          'fromUser': {
            'id': 'usr_2',
            'username': 'demo2',
            'nickname': '小明',
            'createdAt': 1,
          },
        },
      ],
      'outgoing': <Object>[],
    });
    expect(list.incoming.single.isPending, isTrue);
    expect(list.incoming.single.fromUser?.nickname, '小明');
    expect(list.outgoing, isEmpty);
  });

  test('Message 解析可空 clientMsgId', () {
    final msg = Message.fromJson({
      'id': 'msg_1',
      'convId': 'conv_1',
      'senderId': 'usr_1',
      'seq': 4,
      'type': 'system',
      'content': '欢迎',
      'clientMsgId': null,
      'createdAt': 12,
    });
    expect(msg.seq, 4);
    expect(msg.clientMsgId, isNull);
  });
}
