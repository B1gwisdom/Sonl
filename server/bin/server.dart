import 'dart:io';

import 'package:shelf/shelf_io.dart' as shelf_io;

import 'package:sonl_server/app.dart';
import 'package:sonl_server/config.dart';
import 'package:sonl_server/db/database.dart';

Future<void> main() async {
  final config = ServerConfig.fromEnv();
  final db = openAppDatabase(config.dbPath);
  final app = SonlApp(config: config, db: db);

  final server = await shelf_io.serve(app.handler, config.host, config.port);
  print(
      'Sonl server v${config.version} listening on http://${config.host}:${server.port}');
  print('Health check: http://localhost:${server.port}/api/health');

  Future<void> shutdown(ProcessSignal signal) async {
    print('Shutting down (${signal.toString()})...');
    await app.dispose();
    await server.close(force: true);
    db.close();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(shutdown);
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen(shutdown);
  }
}
