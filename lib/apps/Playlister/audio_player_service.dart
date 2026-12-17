import 'proxy/proxy_initializer.dart';

class AudioPlayerService {
  static final AudioPlayerService _instance = AudioPlayerService._internal();
  factory AudioPlayerService() => _instance;
  AudioPlayerService._internal();

  /// Returns the localhost URL that media_kit should open.
  String getStreamUrl(String videoId) => ProxyManager().streamUrlFor(videoId);

  /// Pre-resolve the stream in the background (rate-limited by the proxy).
  Future<void> prefetchVideo(String videoId) async {
    await ProxyManager().server.prefetch(videoId);
  }

  Future<String> getDirectStreamUrl(String videoId) async {
    await ProxyManager().server.prefetch(videoId);
    final url = ProxyManager().server.getCachedUrl(videoId);
    if (url == null) throw Exception('Failed to resolve stream for $videoId');
    return url;
  }

  /// Check if the URL is already cached (fast path, no network).
  bool isCached(String videoId) => ProxyManager().server.isCached(videoId);

  Future<void> clearCache() async {
    // Proxy handles its own cache lifecycle; this is a no-op for now.
    // You could add a /clear-cache endpoint if needed.
  }

  Future<bool> resolveForPlayback(String videoId) async {
    return await ProxyManager().server.resolveForPlayback(videoId);
  }
}