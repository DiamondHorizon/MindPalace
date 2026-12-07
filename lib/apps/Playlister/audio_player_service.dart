import 'dart:async';
import 'package:hive_ce/hive.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt;

class AudioPlayerService {
  static final AudioPlayerService _instance = AudioPlayerService._internal();
  factory AudioPlayerService() => _instance;
  AudioPlayerService._internal();

  static final yt.YoutubeExplode _ytExplode = yt.YoutubeExplode();
  static final Map<String, String> _urlCache = {};
  
  Box? _cacheBox;

  String? _currentVideoId;
  bool _isPlaying = false;

  final StreamController<bool> _isPlayingController = StreamController<bool>.broadcast();
  final StreamController<Duration> _positionController = StreamController<Duration>.broadcast();
  final StreamController<Duration?> _durationController = StreamController<Duration?>.broadcast();

  Stream<bool> get playingStream => _isPlayingController.stream;
  Stream<Duration> get positionStream => _positionController.stream;
  Stream<Duration?> get durationStream => _durationController.stream;

  String? get currentVideoId => _currentVideoId;
  final Set<String> _activePrefetches = {};
  final StreamController<void> _rateLimitController = StreamController<void>.broadcast();
  Stream<void> get onRateLimited => _rateLimitController.stream;

  Future<void> initHive() async {
    if (_cacheBox == null || !_cacheBox!.isOpen) {
      try {
        _cacheBox = await Hive.openBox('stream_url_cache');
      } catch (e) {
        await Hive.deleteBoxFromDisk('stream_url_cache');
        _cacheBox = await Hive.openBox('stream_url_cache');
      }
    }
  }

  bool _isCacheValid(dynamic cachedData) {
    if (cachedData == null) return false;
    if (cachedData is String) return false; 

    if (cachedData is Map) {
      final timestamp = cachedData['timestamp'] as int?;
      if (timestamp == null) return false;
      
      final savedTime = DateTime.fromMillisecondsSinceEpoch(timestamp);
      final difference = DateTime.now().difference(savedTime);
      return difference.inHours < 4;
    }
    
    return false;
  }

  bool isCached(String videoId) {
    if (_urlCache.containsKey(videoId)) return true;
    if (_cacheBox != null && _cacheBox!.containsKey(videoId)) {
      final cachedData = _cacheBox!.get(videoId);
      return _isCacheValid(cachedData);
    }
    return false;
  }

  Future<String?> getStreamUrl(String videoId) async {
    // Check local cache first...
    if (isCached(videoId)) {
      return _urlCache[videoId];
    }

    // Prevent hammering YouTube if rate-limited
    int retries = 2;
    int delayMs = 1000;

    for (int attempt = 0; attempt < retries; attempt++) {
      try {
        // FIXED: Changed _yt to _ytExplode
        final manifest = await _ytExplode.videos.streamsClient.getManifest(videoId);
        final streamInfo = _pickFastestAudioStream(manifest);
        
        final url = streamInfo.url.toString();
        _urlCache[videoId] = url;
        _saveToDiskCache(videoId, url); // Ensure you have your disk saving helper implemented as before
        return url;
      } catch (e) {
        if (e.toString().contains('RequestLimitExceededException') || e.toString().contains('429')) {
          _rateLimitController.add(null);
          print("AUDIO_SERVICE_RATE_LIMIT: Rate limited by YouTube. Backing off for ${delayMs}ms...");
          await Future.delayed(Duration(milliseconds: delayMs));
          delayMs *= 2; // Exponential backoff
        } else {
          print("AUDIO_SERVICE_ERROR: Failed to fetch stream for $videoId: $e");
          rethrow;
        }
      }
    }
    return null;
  }

  Future<void> _saveToDiskCache(String videoId, String url) async {
    await initHive();
    if (_cacheBox != null) {
      await _cacheBox!.put(videoId, {
        'url': url,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });
    }
  }

  static yt.StreamInfo _pickFastestAudioStream(yt.StreamManifest manifest) {
    // 1. Strictly target progressive Muxed MP4 streams (itag 18)
    // With vid='no' set on libmpv, it plays only the audio track instantly and reliably.
    try {
      final itag18 = manifest.muxed.where((s) => s.tag == 18).toList();
      if (itag18.isNotEmpty) {
        return itag18.first;
      }
    } catch (_) {}

    // 2. Fallback to any MP4 muxed stream
    try {
      final mpvStreams = manifest.muxed
          .where((s) => s.container.name.toLowerCase() == 'mp4')
          .toList();
      if (mpvStreams.isNotEmpty) {
        mpvStreams.sort((a, b) => a.bitrate.compareTo(b.bitrate));
        return mpvStreams.first;
      }
    } catch (_) {}

    // 3. Absolute fallback
    return manifest.streams.withHighestBitrate();
  }

  Future<void> prefetchVideo(String videoId) async {
    if (videoId.isEmpty || isCached(videoId) || _activePrefetches.contains(videoId)) return;
    
    _activePrefetches.add(videoId);
    try {
      await getStreamUrl(videoId);
      print("AUDIO_SERVICE_PREFETCH: Cached $videoId");
    } catch (e) {
      print("AUDIO_SERVICE_PREFETCH_SKIPPED: Video $videoId unavailable ($e)");
    } finally {
      _activePrefetches.remove(videoId);
    }
  }

  Future<void> clearCache() async {
    try {
      _urlCache.clear();
      if (_cacheBox != null && _cacheBox!.isOpen) {
        await _cacheBox!.clear();
      } else {
        await Hive.deleteBoxFromDisk('stream_url_cache');
      }
      print("AUDIO_SERVICE: Cache successfully cleared!");
    } catch (e) {
      print("AUDIO_SERVICE_ERROR: Failed to clear cache: $e");
    }
  }

  Future<void> playYouTubeAudio(String videoId) async {
    _currentVideoId = videoId;
    _isPlaying = true;
    _isPlayingController.add(_isPlaying);
  }

  Future<void> pause() async {
    _isPlaying = false;
    _isPlayingController.add(_isPlaying);
  }

  Future<void> resume() async {
    _isPlaying = true;
    _isPlayingController.add(_isPlaying);
  }

  Future<void> seek(Duration position) async {
    _positionController.add(position);
  }

  Future<void> stop() async {
    _currentVideoId = null;
    _isPlaying = false;
    _isPlayingController.add(_isPlaying);
  }

  void dispose() {
    _isPlayingController.close();
    _positionController.close();
    _durationController.close();
  }
}