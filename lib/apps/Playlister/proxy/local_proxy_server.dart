import 'dart:async';
import 'dart:io';
import 'ios_extractor.dart';

class LocalProxyServer {
  HttpServer? _server;
  final int _port;
  String? _ytDlpPath;
  void setYtDlpPath(String path) => _ytDlpPath = path;
  final IosStreamExtractor _iosExtractor = IosStreamExtractor();

  // Rate limiting: minimum gap between manifest fetches
  static const Duration _minGapBetweenFetches = Duration(seconds: 3);
  DateTime _lastFetchAt = DateTime.fromMillisecondsSinceEpoch(0);

  // Cache: videoId → (url, resolvedAt)
  final Map<String, _CachedStream> _cache = {};
  static const Duration _cacheTTL = Duration(minutes: 30);
  Future<void> _lockQueue = Future.value();

  LocalProxyServer({int port = 0}) : _port = port;

  int get actualPort => _server?.port ?? _port;
  String get baseUrl => 'http://127.0.0.1:$actualPort';

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, _port);
    print('PROXY: Listening on $baseUrl');
    _server!.listen((HttpRequest request) async {
      try {
        await _route(request);
      } catch (e, st) {
        print('PROXY_ERROR: $e\n$st');
        try {
          request.response
            ..statusCode = 500
            ..write('Internal proxy error')
            ..close();
        } catch (_) {
          // Response was already closed (client disconnected) — ignore
        }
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
    if (_cache.containsKey(videoId) && _cache[videoId]!._isValid) return;
    await _resolveStreamUrl(videoId);
  }

  Future<void> _handleStream(HttpRequest request, String videoId) async {
    print('PROXY: >>> Stream request received for $videoId');

    final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);

    final upstreamUrl = await _resolveStreamUrl(videoId);
    if (upstreamUrl == null) {
      print('PROXY: >>> Failed to resolve for $videoId');
      request.response
        ..statusCode = 502
        ..write('Failed to resolve stream for $videoId')
        ..close();
      return;
    }

    print('PROXY: >>> Upstream URL: ${upstreamUrl.substring(0, upstreamUrl.length > 80 ? 80 : upstreamUrl.length)}...');

    final client = HttpClient();
    client.userAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
        'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0.0.0 Safari/537.36';
    final upstreamReq = await client.getUrl(Uri.parse(upstreamUrl));

    if (rangeHeader != null) {
      upstreamReq.headers.set(HttpHeaders.rangeHeader, rangeHeader);
    }

    upstreamReq.headers.set('Referer', 'https://www.youtube.com/');
    upstreamReq.headers.set('Origin', 'https://www.youtube.com'); 

    final upstreamRes = await upstreamReq.close();
    print('PROXY: >>> Upstream status: ${upstreamRes.statusCode}');

    request.response.statusCode = upstreamRes.statusCode;
    _forwardHeaders(upstreamRes, request.response);

    try {
      await request.response.addStream(upstreamRes);
      await request.response.flush();
      print('PROXY: >>> Stream complete for $videoId');
    } catch (e) {
      print('PROXY: Client disconnected for $videoId: $e');
    } finally {
      client.close(force: true);
      await request.response.close();
    }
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

  Future<String?> _resolveStreamUrl(String videoId) async {
    final cached = _cache[videoId];
    if (cached != null && cached._isValid) {
      return cached.url;
    }

    // Chain onto the previous operation (deadlock-free queue)
    final prev = _lockQueue;
    final completer = Completer<void>();
    _lockQueue = completer.future;
    await prev;

    try {
      // Enforce minimum gap
      final now = DateTime.now();
      final elapsed = now.difference(_lastFetchAt);
      if (elapsed < _minGapBetweenFetches) {
        await Future.delayed(_minGapBetweenFetches - elapsed);
      }
      _lastFetchAt = DateTime.now();

      final url = await _extractUrlWithYtDlp(videoId);
      if (url == null || url.isEmpty) {
        print('PROXY: yt-dlp returned no URL for $videoId');
        return null;
      }

      _cache[videoId] = _CachedStream(url: url, resolvedAt: DateTime.now());
      print('PROXY: Resolved stream for $videoId');
      return url;
    } catch (e, st) {
      print('PROXY: Failed to resolve $videoId: $e');
      print('PROXY STACK: $st');
      if (e.toString().contains('403') || e.toString().contains('bot')) {
        _lastFetchAt = DateTime.now().add(const Duration(seconds: 30));
      }
      return null;
    } finally {
      completer.complete();
    }
  }

  Future<String?> _extractUrlWithYtDlp(String videoId) async {
    if (Platform.isWindows) {
      return _extractUrlWindows(videoId);
    } else {
      return _extractUrlIos(videoId);
    }
  }

  Future<String?> _extractUrlWindows(String videoId) async {
    if (_ytDlpPath == null || _ytDlpPath!.isEmpty) {
      print('PROXY: yt-dlp path not set');
      return null;
    }

    final url = 'https://www.youtube.com/watch?v=$videoId';

    final result = await Process.run(
      _ytDlpPath!,
      [
        '-f', 'bestaudio',
        '-g',                          // --get-url: print the URL and exit
        '--no-playlist',
        '--socket-timeout', '10',
        url,
      ],
      environment: Platform.environment,
    );

    if (result.exitCode != 0) {
      print('PROXY: yt-dlp stderr: ${result.stderr}');
      return null;
    }

    final stdout = result.stdout.toString().trim();
    // yt-dlp -g prints one URL per line; take the last one (bestaudio)
    final lines = stdout.split('\n').where((l) => l.trim().isNotEmpty).toList();
    if (lines.isEmpty) return null;
    return lines.last;
  }

  Future<String?> _extractUrlIos(String videoId) async {
    // Calls the native Swift plugin (see Step 3)
    try {
      final result = await _iosExtractor.extractAudioUrl(videoId);
      return result;
    } catch (e) {
      print('PROXY: iOS extractor failed: $e');
      return null;
    }
  }

  bool isCached(String videoId) {
    final c = _cache[videoId];
    return c != null && c._isValid;
  }
}

class _CachedStream {
  final String url;
  final DateTime resolvedAt;
  _CachedStream({required this.url, required this.resolvedAt});

  bool get _isValid =>
      DateTime.now().difference(resolvedAt) < LocalProxyServer._cacheTTL;
}