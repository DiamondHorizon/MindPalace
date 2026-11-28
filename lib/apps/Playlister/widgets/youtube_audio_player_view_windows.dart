import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt;
import 'youtube_player_controller.dart';

class YoutubeAudioPlayerViewWindows extends StatefulWidget {
  final String videoId;
  final YoutubePlayerController controller;

  const YoutubeAudioPlayerViewWindows({
    super.key,
    required this.videoId,
    required this.controller,
  });

  @override
  State<YoutubeAudioPlayerViewWindows> createState() =>
      _YoutubeAudioPlayerViewWindowsState();
}

class _YoutubeAudioPlayerViewWindowsState
    extends State<YoutubeAudioPlayerViewWindows>
    implements YoutubePlayerController {

  static final yt.YoutubeExplode _ytExplode = yt.YoutubeExplode();
  static final Map<String, String> _urlCache = {};

  late final Player _player;
  
  bool _isLoading = true;
  String? _errorMessage;

  void Function()? _onTrackEndedCallback;
  void Function(Duration position, Duration duration)? _onPositionChangedCallback;

  @override
  void initState() {
    super.initState();
    (widget.controller as dynamic).delegate = this;

    _player = Player();

    // STEP 4A: Configure libmpv to start immediately without deep file probing
    if (_player.platform is NativePlayer) {
      final native = _player.platform as NativePlayer;
      native.setProperty('vid', 'no');
      native.setProperty('demuxer-lavf-probesize', '32768'); // Probe only 32KB instead of 5MB
      native.setProperty('demuxer-lavf-analyzeduration', '0.5'); // Analyze max 0.5s
      native.setProperty('cache-secs', '5'); // Start playing as soon as 5s are buffered
    }

    _player.stream.completed.listen((isCompleted) {
      if (isCompleted) {
        _onTrackEndedCallback?.call();
      }
    });

    _player.stream.position.listen((position) {
      final duration = _player.state.duration;
      _onPositionChangedCallback?.call(position, duration);
    });

    _player.stream.error.listen((error) {
      print("MEDIA_KIT_ERROR_STREAM: $error");
      if (mounted) {
        setState(() {
          _errorMessage = 'Playback error: $error';
          _isLoading = false;
        });
      }
    });

    _initializeAndPlayStream(widget.videoId);
  }

  @override
  set onTrackEnded(void Function()? callback) {
    _onTrackEndedCallback = callback;
  }

  @override
  set onPositionChanged(void Function(Duration position, Duration duration)? callback) {
    _onPositionChangedCallback = callback;
  }

  @override
  void didUpdateWidget(covariant YoutubeAudioPlayerViewWindows oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoId != widget.videoId) {
      loadVideo(widget.videoId);
    }
  }

  // Helper to pick the smallest muxed stream (360p) which keeps full AAC audio quality at a fraction of the bandwidth
  static yt.StreamInfo _pickFastestMuxedStream(yt.StreamManifest manifest) {
    final sorted = manifest.muxed.sortByBitrate(); // Ascending: lowest bitrate first
    return sorted.isNotEmpty ? sorted.first : manifest.muxed.withHighestBitrate();
  }

  static Future<void> prefetchVideo(String videoId) async {
    if (videoId.isEmpty || _urlCache.containsKey(videoId)) return;
    try {
      var manifest = await _ytExplode.videos.streamsClient.getManifest(videoId);
      var streamInfo = _pickFastestMuxedStream(manifest);
      _urlCache[videoId] = streamInfo.url.toString();
    } catch (e) {
      print("BACKGROUND_PREFETCH_ERROR: $e");
    }
  }

  Future<void> _initializeAndPlayStream(String videoId) async {
    if (videoId.isEmpty) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final stopwatch = Stopwatch()..start();
      String streamUrl;

      if (_urlCache.containsKey(videoId)) {
        streamUrl = _urlCache[videoId]!;
        print("TIMER: Cache hit in ${stopwatch.elapsedMilliseconds}ms");
      } else {
        var manifest = await _ytExplode.videos.streamsClient.getManifest(videoId);
        print("TIMER: Manifest fetched in ${stopwatch.elapsedMilliseconds}ms");
        var streamInfo = _pickFastestMuxedStream(manifest);
        streamUrl = streamInfo.url.toString();
        _urlCache[videoId] = streamUrl;
      }

      await _player.open(Media(streamUrl));
      print("TIMER: media_kit opened in ${stopwatch.elapsedMilliseconds}ms");
      await _player.play();

      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e, stackTrace) {
      print("YOUTUBE_EXPLODE_ERROR: Failed to load stream: $e");
      print(stackTrace);
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load audio stream.';
        });
      }
    }
  }

  @override
  Future<void> play() async => await _player.play();

  @override
  Future<void> pause() async => await _player.pause();

  @override
  Future<void> seekTo(int seconds) async => await _player.seek(Duration(seconds: seconds));

  @override
  Future<void> loadVideo(String videoId) async => await _initializeAndPlayStream(videoId);

  @override
  dispose() {
    try {
      (widget.controller as dynamic).delegate = null;
    } catch (_) {}
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        color: Colors.black,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (_isLoading)
              const CircularProgressIndicator(color: Colors.cyanAccent)
            else if (_errorMessage != null)
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                  textAlign: TextAlign.center,
                ),
              )
            else
              const Center(
                child: Icon(Icons.music_note, color: Colors.white54, size: 64),
              ),
          ],
        ),
      ),
    );
  }
}