import 'proxy/proxy_initializer.dart';
import 'global_audio_player_manager.dart';

class AudioPlayerService {
  static final AudioPlayerService _instance = AudioPlayerService._internal();
  factory AudioPlayerService() => _instance;
  AudioPlayerService._internal();

  /// Returns the localhost URL that media_kit should open.
  String getStreamUrl(String videoId) => ProxyManager().streamUrlFor(videoId);

  /// Pre-resolve the stream in the background (rate-limited by the proxy).
  Future<void> prefetchVideo(String videoId) async {
    try {
      await ProxyManager().server.prefetch(videoId);
    } catch (e) {
      // The error will show in the proxy's print, but also set it here
      GlobalAudioPlayerManager().lastError = "Prefetch failed: $e";
    }
  }

  /// Check if the URL is already cached (fast path, no network).
  bool isCached(String videoId) => ProxyManager().server.isCached(videoId);

  Future<void> clearCache() async {
    // Proxy handles its own cache lifecycle; this is a no-op for now.
    // You could add a /clear-cache endpoint if needed.
  }
}