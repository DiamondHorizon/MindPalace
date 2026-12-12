import 'local_proxy_server.dart';

class ProxyManager {
  static final ProxyManager _instance = ProxyManager._internal();
  factory ProxyManager() => _instance;
  ProxyManager._internal();

  LocalProxyServer? _server;

  LocalProxyServer get server {
    if (_server == null) {
      throw StateError('Proxy not started. Call init() first.');
    }
    return _server!;
  }

  bool get isRunning => _server != null;

  Future<void> init() async {
    if (_server != null) return;
    _server = LocalProxyServer();
    await _server!.start();
  }

  Future<void> dispose() async {
    await _server?.stop();
    _server = null;
  }

  /// Build the stream URL for media_kit to open.
  String streamUrlFor(String videoId) =>
      '${server.baseUrl}/stream/$videoId';
}