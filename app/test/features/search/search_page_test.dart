import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sonl/data/local/dao/search_dao.dart';
import 'package:sonl/data/local/models/local_models.dart';
import 'package:sonl/features/chat/chat_message.dart';
import 'package:sonl/features/chat/chat_page.dart';
import 'package:sonl/features/search/search_controller.dart';
import 'package:sonl/features/search/search_page.dart';

class _FakeSearchDao implements SearchDao {
  List<SearchHit> hits = const [];

  @override
  Future<List<SearchHit>> search(String keyword, {int limitPerGroup = 50}) async {
    return hits;
  }

  @override
  Future<List<SearchHit>> searchMessages(
    String keyword, {
    required String convId,
    int limit = 100,
  }) async {
    return hits;
  }

  @override
  Future<void> upsertContacts(List<LocalContact> contacts) async {}
}

Widget _app(_FakeSearchDao dao, {String initialLocation = '/search'}) {
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/search',
        builder: (_, state) => SearchPage(
          initialQuery: state.uri.queryParameters['q'] ?? '',
          convId: state.uri.queryParameters['convId'],
        ),
      ),
      GoRoute(
        path: '/chat/:convId',
        builder: (_, state) => Scaffold(
          body: Text(
            'chat:${state.pathParameters['convId']}:'
            '${state.uri.queryParameters['msgId'] ?? ''}',
          ),
        ),
      ),
      GoRoute(
        path: '/contacts',
        builder: (_, _) => const Scaffold(body: Text('contacts-page')),
      ),
    ],
  );
  return ProviderScope(
    overrides: [searchDaoProvider.overrideWithValue(dao)],
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  testWidgets('搜索结果分组高亮，点击消息跳转并携带 msgId', (tester) async {
    final dao = _FakeSearchDao()
      ..hits = const [
        SearchHit(
          kind: SearchHitKind.message,
          title: '小明',
          snippet: '今天去图书馆吗',
          convId: 'conv_1',
          messageId: 'msg_1',
          refId: 'client_1',
        ),
        SearchHit(
          kind: SearchHitKind.contact,
          title: '小明',
          snippet: '@demo2',
          refId: 'usr_2',
        ),
        SearchHit(
          kind: SearchHitKind.group,
          title: '图书馆小组',
          convId: 'conv_group',
          refId: 'conv_group',
        ),
      ];

    await tester.pumpWidget(_app(dao, initialLocation: '/search?q=%E5%9B%BE'));
    await tester.pumpAndSettle();

    expect(find.text('消息'), findsOneWidget);
    expect(find.text('联系人'), findsOneWidget);
    expect(find.text('群聊'), findsOneWidget);
    // 命中关键字在 RichText 中高亮。
    final richTexts = tester
        .widgetList<RichText>(find.byType(RichText))
        .toList();
    final hasHighlight = richTexts.any(
      (text) => text.text.toPlainText().contains('图书馆'),
    );
    expect(hasHighlight, isTrue);

    await tester.tap(find.text('今天去图书馆吗', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('chat:conv_1:msg_1'), findsOneWidget);
  });

  testWidgets('输入关键字 300ms 防抖后才展示结果，清空后回到引导态', (tester) async {
    final dao = _FakeSearchDao()
      ..hits = const [
        SearchHit(
          kind: SearchHitKind.message,
          title: '小明',
          snippet: '图书馆见',
          convId: 'conv_1',
          messageId: 'm1',
        ),
      ];

    await tester.pumpWidget(_app(dao));
    expect(find.text('输入关键字开始搜索'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '图书');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('图书馆见', findRichText: true), findsNothing);

    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('图书馆见', findRichText: true), findsOneWidget);

    await tester.tap(find.byIcon(Icons.clear));
    await tester.pumpAndSettle();
    expect(find.text('输入关键字开始搜索'), findsOneWidget);
  });

  testWidgets('聊天页高亮定位消息并提供会话内搜索入口', (tester) async {
    var searched = false;
    final messages = [
      ChatMessage(
        id: 'm1',
        serverId: 'm1',
        clientMsgId: 'c1',
        content: '第一条消息',
        isMine: false,
        createdAt: DateTime.fromMillisecondsSinceEpoch(1000),
      ),
      ChatMessage(
        id: 'm2',
        serverId: 'm2',
        clientMsgId: 'c2',
        content: '被定位的消息',
        isMine: true,
        createdAt: DateTime.fromMillisecondsSinceEpoch(2000),
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(
          convId: 'conv_1',
          initialMessages: messages,
          highlightMessageId: 'm2',
          onSearch: () => searched = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final highlight = find.byWidgetPredicate(
      (widget) =>
          widget is Container &&
          widget.decoration is BoxDecoration &&
          (widget.decoration! as BoxDecoration).border != null,
    );
    expect(highlight, findsOneWidget);

    await tester.tap(find.byTooltip('搜索聊天记录'));
    expect(searched, isTrue);
  });
}
