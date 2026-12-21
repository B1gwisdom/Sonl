import 'dart:io';

/// 服务端运行配置，全部可由环境变量覆盖，便于本机/局域网/测试切换。
class ServerConfig {
  const ServerConfig({
    this.host = '0.0.0.0',
    this.port = 8080,
    this.dbPath = 'data/sonl.db',
    this.jwtSecret = 'sonl-dev-secret-change-me-in-production',
    this.jwtTtl = const Duration(days: 7),
    this.version = '1.0.0',
  });

  factory ServerConfig.fromEnv() {
    final env = Platform.environment;
    final rawPort = int.tryParse(env['SONL_PORT'] ?? '');
    return ServerConfig(
      host: env['SONL_HOST'] ?? '0.0.0.0',
      port:
          (rawPort != null && rawPort > 0 && rawPort < 65536) ? rawPort : 8080,
      dbPath: env['SONL_DB_PATH'] ?? 'data/sonl.db',
      jwtSecret:
          env['SONL_JWT_SECRET'] ?? 'sonl-dev-secret-change-me-in-production',
      version: '1.0.0',
    );
  }

  final String host;
  final int port;
  final String dbPath;
  final String jwtSecret;
  final Duration jwtTtl;
  final String version;
}
