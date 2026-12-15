import 'dart:async';
import 'dart:io';
import 'package:mindpalace/core/debug_log.dart';
import 'ios_extractor.dart';

class LocalProxyServer {
  HttpServer? _server;
  final int _port;
  String? _ytDlpPath;
  void setYtDlpPath(String path) => _ytDlpPath = path;
  final IosStreamExtractor _iosExtractor = IosStreamExtractor();
  final Map<String, String> _manifestCache = {};
  final Map<String, String> _subPlaylistCache = {};

  // Rate limiting: minimum gap between manifest fetches
  static const Duration _minGapBetweenFetches = Duration(seconds: 3);
  DateTime _lastFetchAt = DateTime.fromMillisecondsSinceEpoch(0);

  // Cache: videoId → (url, resolvedAt)
  final Map<String, _CachedStream> _cache = {};
  static const Duration _cacheTTL = Duration(minutes: 30);

  // Deadlock-free serialization queue
  Future<void> _lockQueue = Future.value();

  LocalProxyServer({int port = 0}) : _port = port;

  int get actualPort => _server?.port ?? _port;
  String get baseUrl => 'http://127.0.0.1:$actualPort';

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, _port);
    DebugLog().log('PROXY: Listening on $baseUrl');
    _server!.listen((HttpRequest request) async {
      try {
        await _route(request);
      } catch (e, st) {
        DebugLog().log('PROXY_ERROR: $e\n$st');
        try {
          request.response
            ..statusCode = 500
            ..write('Internal proxy error')
            ..close();
        } catch (_) {}
      }
    });
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }

  Future<void> _route(HttpRequest request) async {
    final path = request.uri.path;

    if (path.startsWith('/stream/')) {
      final videoId = path.substring('/stream/'.length);
      await _handleStream(request, videoId);
    } else if (path.startsWith('/proxy_url/')) {
      final encodedUrl = path.substring('/proxy_url/'.length);
      final url = Uri.decodeComponent(encodedUrl);
      await _proxyUrl(request, url);
    } else if (path == '/health') {
      request.response
        ..statusCode = 200
        ..write('ok')
        ..close();
    } else {
      request.response
        ..statusCode = 404
        ..write('Not found')
        ..close();
    }
  }

  /// Pre-resolve a stream URL in the background (called during prefetch).
  Future<void> prefetch(String videoId) async {
    if (_cache.containsKey(videoId) && _cache[videoId]!._isValid) {
      // Already resolved — but maybe not pre-fetched
      if (!_manifestCache.containsKey(videoId)) {
        await _prefetchManifest(videoId);
      }
      return;
    }
    await _resolveStreamUrl(videoId);
    if (_cache.containsKey(videoId) && _cache[videoId]!._isValid) {
      await _prefetchManifest(videoId);
    }
  }

  Future<void> _prefetchManifest(String videoId) async {
    final url = _cache[videoId]?.url;
    if (url == null) return;
    if (!url.contains('.m3u8') && !url.contains('/hls/')) return;

    try {
      final client = HttpClient();
      final req = await client.getUrl(Uri.parse(url));
      req.headers.set('User-Agent',
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15');
      final res = await req.close();

      if (res.statusCode != 200) {
        client.close(force: true);
        return;
      }

      final manifest = await res.transform(const SystemEncoding().decoder).join();
      client.close(force: true);

      // Rewrite and cache
      final baseUri = Uri.parse(url);
      final lines = manifest.split('\n');
      final rewritten = lines.map((line) {
        final trimmed = line.trim();
        if (trimmed.isEmpty || trimmed.startsWith('#')) return line;
        final resolved = baseUri.resolve(trimmed);
        final encoded = Uri.encodeComponent(resolved.toString());
        return '/proxy_url/$encoded';
      }).join('\n');

      _manifestCache[videoId] = rewritten;

      // Also pre-fetch sub-playlists (the #EXT-X-STREAM-INF targets)
      for (final line in lines) {
        final trimmed = line.trim();
        if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
        final resolved = baseUri.resolve(trimmed);
        if (!_subPlaylistCache.containsKey(resolved.toString())) {
          _prefetchSubPlaylist(resolved.toString());
        }
      }

      DebugLog().log('PROXY: Pre-fetched manifest for $videoId');
    } catch (e) {
      DebugLog().log('PROXY: Prefetch manifest failed for $videoId: $e');
    }
  }

  Future<void> _prefetchSubPlaylist(String url) async {
    try {
      final client = HttpClient();
      final req = await client.getUrl(Uri.parse(url));
      req.headers.set('User-Agent',
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15');
      final res = await req.close();

      if (res.statusCode != 200) {
        client.close(force: true);
        return;
      }

      final body = await res.transform(const SystemEncoding().decoder).join();
      client.close(force: true);

      final baseUri = Uri.parse(url);
      final lines = body.split('\n');
      final rewritten = lines.map((line) {
        final trimmed = line.trim();
        if (trimmed.isEmpty || trimmed.startsWith('#')) return line;
        final resolved = baseUri.resolve(trimmed);
        final encoded = Uri.encodeComponent(resolved.toString());
        return '/proxy_url/$encoded';
      }).join('\n');

      _subPlaylistCache[url] = rewritten;
    } catch (_) {}
  }

  Future<void> _handleStream(HttpRequest request, String videoId) async {
    DebugLog().log('PROXY: >>> Stream request received for $videoId');

    final upstreamUrl = await _resolveStreamUrl(videoId);
    if (upstreamUrl == null) {
      request.response
        ..statusCode = 502
        ..write('Failed to resolve stream for $videoId')
        ..close();
      return;
    }

    // If it's an HLS manifest, proxy the playlist + segments
    if (upstreamUrl.contains('.m3u8') || upstreamUrl.contains('/hls/')) {
      await _proxyHls(request, videoId, upstreamUrl);
    } else {
      // Direct audio (Windows yt-dlp path)
      await _proxyDirect(request, videoId, upstreamUrl);
    }
  }

  Future<void> _proxyHls(HttpRequest request, String videoId, String manifestUrl) async {
    // Serve cached manifest instantly
    if (_manifestCache.containsKey(videoId)) {
      request.response
        ..statusCode = 200
        ..headers.contentType = ContentType('application', 'vnd.apple.mpegurl')
        ..write(_manifestCache[videoId]!)
        ..close();
      return;
    }

    final client = HttpClient();
    final req = await client.getUrl(Uri.parse(manifestUrl));
    req.headers.set('User-Agent',
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15');
    final res = await req.close();

    if (res.statusCode != 200) {
      client.close(force: true);
      request.response
        ..statusCode = 502
        ..write('HLS manifest fetch failed: ${res.statusCode}')
        ..close();
      return;
    }

    final manifest = await res.transform(const SystemEncoding().decoder).join();
    client.close(force: true);

    // Rewrite: any non-comment, non-empty line is a URL (segment or sub-playlist)
    final lines = manifest.split('\n');
    final baseUri = Uri.parse(manifestUrl);
    final rewritten = lines.map((line) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) return line;
      final resolved = baseUri.resolve(trimmed);
      final encoded = Uri.encodeComponent(resolved.toString());
      return '/proxy_url/$encoded';
    }).join('\n');

    request.response
      ..statusCode = 200
      ..headers.contentType = ContentType('application', 'vnd.apple.mpegurl')
      ..write(rewritten)
      ..close();
    _manifestCache[videoId] = rewritten;
  }

  /// Generic URL proxy — handles both sub-playlists and segments.
  Future<void> _proxyUrl(HttpRequest request, String url) async {
    // Serve cached sub-playlist instantly
    if (_subPlaylistCache.containsKey(url)) {
      request.response
        ..statusCode = 200
        ..headers.contentType = ContentType('application', 'vnd.apple.mpegurl')
        ..write(_subPlaylistCache[url]!)
        ..close();
      return;
    }

    final client = HttpClient();
    final req = await client.getUrl(Uri.parse(url));
    req.headers.set('User-Agent',
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15');

    final range = request.headers.value(HttpHeaders.rangeHeader);
    if (range != null) {
      req.headers.set(HttpHeaders.rangeHeader, range);
    }

    final res = await req.close();

    // If it's a playlist, rewrite it recursively
    final contentType = res.headers.contentType?.mimeType ?? '';
    if (contentType.contains('mpegurl') || url.endsWith('.m3u8') || url.contains('/hls/')) {
      final body = await res.transform(const SystemEncoding().decoder).join();
      client.close(force: true);

      final baseUri = Uri.parse(url);
      final lines = body.split('\n');
      final rewritten = lines.map((line) {
        final trimmed = line.trim();
        if (trimmed.isEmpty || trimmed.startsWith('#')) return line;
        final resolved = baseUri.resolve(trimmed);
        final encoded = Uri.encodeComponent(resolved.toString());
        return '/proxy_url/$encoded';
      }).join('\n');

      _subPlaylistCache[url] = rewritten;

      request.response
        ..statusCode = 200
        ..headers.contentType = ContentType('application', 'vnd.apple.mpegurl')
        ..write(rewritten)
        ..close();
      return;
    }

    // It's a segment — stream it back
    request.response
      ..statusCode = res.statusCode
      ..headers.contentType = ContentType('video', 'mp2t');

    try {
      await request.response.addStream(res);
      await request.response.flush();
    } catch (_) {} finally {
      client.close(force: true);
      await request.response.close();
    }
  }

  Future<void> _proxyDirect(HttpRequest request, String videoId, String firstUrl) async {
    final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);

    for (int attempt = 0; attempt < 2; attempt++) {
      final upstreamUrl = (attempt == 0) ? firstUrl : await _resolveStreamUrl(videoId);
      if (upstreamUrl == null) {
        request.response
          ..statusCode = 502
          ..write('Failed to resolve stream for $videoId')
          ..close();
        return;
      }

      DebugLog().log('PROXY: >>> Upstream URL: ${upstreamUrl.substring(0, upstreamUrl.length > 80 ? 80 : upstreamUrl.length)}...');

      final client = HttpClient();
      final upstreamReq = await client.getUrl(Uri.parse(upstreamUrl));

      if (rangeHeader != null) {
        upstreamReq.headers.set(HttpHeaders.rangeHeader, rangeHeader);
      }

      // Platform-aware headers (must match the client that generated the URL)
      if (Platform.isIOS) {
        upstreamReq.headers.set('User-Agent', 'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15');
        upstreamReq.headers.set('Referer', 'https://www.youtube.com/');
      } else {
        upstreamReq.headers.set('User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0.0.0 Safari/537.36');
        upstreamReq.headers.set('Referer', 'https://www.youtube.com/');
        upstreamReq.headers.set('Origin', 'https://www.youtube.com');
      }

      final upstreamRes = await upstreamReq.close();
      DebugLog().log('PROXY: >>> Upstream status: ${upstreamRes.statusCode}');

      if (upstreamRes.statusCode == 403 || upstreamRes.statusCode == 410) {
        DebugLog().log('PROXY: >>> Got ${upstreamRes.statusCode}, re-resolving...');
        client.close(force: true);
        await upstreamRes.drain();
        _cache.remove(videoId);
        continue;
      }

      // Success — forward the stream
      request.response.statusCode = upstreamRes.statusCode;
      _forwardHeaders(upstreamRes, request.response);

      try {
        await request.response.addStream(upstreamRes);
        await request.response.flush();
        DebugLog().log('PROXY: >>> Stream complete for $videoId');
      } catch (e) {
        DebugLog().log('PROXY: Client disconnected for $videoId: $e');
      } finally {
        client.close(force: true);
        await request.response.close();
      }
      return;
    }

    // Both attempts failed
    request.response
      ..statusCode = 502
      ..write('Stream unavailable')
      ..close();
  }

  void _forwardHeaders(HttpClientResponse upstream, HttpResponse response) {
    final contentType = upstream.headers.contentType;
    if (contentType != null) {
      response.headers.contentType = contentType;
    } else {
      response.headers.contentType = ContentType('audio', 'mp4');
    }
    response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');

    final contentLength = upstream.headers.contentLength;
    if (contentLength > 0) {
      response.contentLength = contentLength;
    }

    final contentRange = upstream.headers.value(HttpHeaders.contentRangeHeader);
    if (contentRange != null) {
      response.headers.set(HttpHeaders.contentRangeHeader, contentRange);
    }
  }

  /// Resolve (and cache) the CDN stream URL for a video.
  /// Rate-limited: at most one fetch per [_minGapBetweenFetches].
  Future<String?> _resolveStreamUrl(String videoId) async {
    // Check cache first
    final cached = _cache[videoId];
    if (cached != null && cached._isValid) {
      return cached.url;
    }

    // Chain onto the previous operation (deadlock-free queue)
    final prev = _lockQueue;
    final completer = Completer<void>();
    _lockQueue = completer.future;
    await prev;

    // Re-check after acquiring the lock (another caller may have resolved it)
    final cachedAfterWait = _cache[videoId];
    if (cachedAfterWait != null && cachedAfterWait._isValid) {
      completer.complete();
      return cachedAfterWait.url;
    }

    try {
      // Enforce minimum gap
      final now = DateTime.now();
      final elapsed = now.difference(_lastFetchAt);
      if (elapsed < _minGapBetweenFetches) {
        await Future.delayed(_minGapBetweenFetches - elapsed);
      }
      _lastFetchAt = DateTime.now();

      final url = await _extractUrl(videoId);
      if (url == null || url.isEmpty) {
        DebugLog().log('PROXY: No URL returned for $videoId');
        return null;
      }

      _cache[videoId] = _CachedStream(url: url, resolvedAt: DateTime.now());
      DebugLog().log('PROXY: Resolved stream for $videoId');
      return url;
    } catch (e, st) {
      DebugLog().log('PROXY: Failed to resolve $videoId: $e');
      DebugLog().log('PROXY STACK: $st');
      if (e.toString().contains('403') || e.toString().contains('bot')) {
        _lastFetchAt = DateTime.now().add(const Duration(seconds: 30));
      }
      return null;
    } finally {
      completer.complete();
    }
  }

  Future<String?> _extractUrl(String videoId) async {
    if (Platform.isWindows) {
      return _extractUrlWindows(videoId);
    } else {
      return _extractUrlIos(videoId);
    }
  }

  Future<String?> _extractUrlWindows(String videoId) async {
    if (_ytDlpPath == null || _ytDlpPath!.isEmpty) {
      DebugLog().log('PROXY: yt-dlp path not set');
      return null;
    }

    final url = 'https://www.youtube.com/watch?v=$videoId';

    final result = await Process.run(
      _ytDlpPath!,
      [
        '-f', 'bestaudio',
        '-g',
        '--no-playlist',
        '--socket-timeout', '10',
        url,
      ],
      environment: Platform.environment,
    );

    if (result.exitCode != 0) {
      DebugLog().log('PROXY: yt-dlp stderr: ${result.stderr}');
      return null;
    }

    final stdout = result.stdout.toString().trim();
    final lines = stdout.split('\n').where((l) => l.trim().isNotEmpty).toList();
    if (lines.isEmpty) return null;
    return lines.last;
  }

  Future<String?> _extractUrlIos(String videoId) async {
    try {
      final result = await _iosExtractor.extractAudioUrl(videoId);
      return result;
    } catch (e) {
      DebugLog().log('PROXY: iOS extractor failed: $e');
      return null;
    }
  }

  bool isCached(String videoId) {
    final c = _cache[videoId];
    return c != null && c._isValid;
  }

  /// Return the cached stream URL directly (for iOS HLS playback without proxying).
  String? getCachedUrl(String videoId) {
    final c = _cache[videoId];
    return (c != null && c._isValid) ? c.url : null;
  }
}

class _CachedStream {
  final String url;
  final DateTime resolvedAt;
  _CachedStream({required this.url, required this.resolvedAt});

  bool get _isValid =>
      DateTime.now().difference(resolvedAt) < LocalProxyServer._cacheTTL;
}