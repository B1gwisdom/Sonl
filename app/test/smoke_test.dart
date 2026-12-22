import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/app.dart';

void main() {
  testWidgets('占位首页渲染 Sonl 与环境地址', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: SonlApp()));

    expect(find.text('Sonl'), findsWidgets);
    expect(find.textContaining('API_BASE'), findsOneWidget);
    expect(find.textContaining('WS_BASE'), findsOneWidget);
  });
}
