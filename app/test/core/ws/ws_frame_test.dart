import 'package:flutter_test/flutter_test.dart';
import 'package:sonl/core/ws/ws_frame.dart';

void main() {
  test('解析合法帧并保留 id/ts/d', () {
    final frame = WsFrame.tryParse(
      '{"t":"msg.ack","id":"r1","ts":1700000000000,'
      '"d":{"seq":3,"clientMsgId":"c1"}}',
    );
    expect(frame, isNotNull);
    expect(frame!.type, 'msg.ack');
    expect(frame.id, 'r1');
    expect(frame.ts, 1700000000000);
    expect(frame.data['seq'], 3);
    expect(frame.data['clientMsgId'], 'c1');
  });

  test('缺少 d 时回退为空 map，支持直接传入 Map', () {
    final frame = WsFrame.tryParse(<String, dynamic>{'t': 'pong', 'ts': 1});
    expect(frame, isNotNull);
    expect(frame!.data, isEmpty);
    expect(frame.ts, 1);
  });

  test('非法 JSON、非对象或缺少 t 返回 null', () {
    expect(WsFrame.tryParse('not-json'), isNull);
    expect(WsFrame.tryParse('[1,2]'), isNull);
    expect(WsFrame.tryParse('{"d":{}}'), isNull);
    expect(WsFrame.tryParse(<String, dynamic>{'t': ''}), isNull);
    expect(WsFrame.tryParse(42), isNull);
  });

  test('编码输出 t/id/ts/d 信封', () {
    const frame = WsFrame(
      type: 'ping',
      id: 'r2',
      ts: 99,
      data: <String, dynamic>{'ts': 99},
    );
    expect(frame.toJson(), <String, dynamic>{
      't': 'ping',
      'id': 'r2',
      'ts': 99,
      'd': <String, dynamic>{'ts': 99},
    });
    expect(frame.encode(), contains('"t":"ping"'));
  });
}
