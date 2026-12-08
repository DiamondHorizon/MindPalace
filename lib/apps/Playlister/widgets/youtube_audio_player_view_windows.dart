import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'youtube_player_controller.dart';
import '../audio_player_service.dart';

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

  late final Player _player;
  bool _isLooping = false;

  void Function()? _onTrackEndedCallback;
  void Function(Duration position, Duration duration)? _onPositionChangedCallback;

  @override
  void initState() {
    super.initState();
    (widget.controller as dynamic).delegate = this;

    _player = Player();

    if (_player.platform is NativePlayer) {
      final native = _player.platform as NativePlayer;
      native.setProperty('vid', 'no');
      native.setProperty('demuxer-lavf-probesize', '32768');
      native.setProperty('demuxer-lavf-analyzeduration', '0.5');
      native.setProperty('cache', 'yes');
      native.setProperty('cache-secs', '300');
    }

    _player.stream.completed.listen((isCompleted) {
      if (isCompleted) {
        final position = _player.state.position;
        final duration = _player.state.duration;
        if (duration > Duration.zero && position >= duration - const Duration(seconds: 2)) {
          if (_isLooping) {
            _player.seek(Duration.zero);
            _player.play();
          } else {
            _onTrackEndedCallback?.call();
          }
        }
      }
    });

    _player.stream.position.listen((position) {
      final duration = _player.state.duration;
      _onPositionChangedCallback?.call(position, duration);
    });

    _player.stream.duration.listen((duration) {
      final position = _player.state.position;
      _onPositionChangedCallback?.call(position, duration);
    });

    _player.stream.error.listen((error) {
      print("MEDIA_KIT_ERROR_STREAM: $error");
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

  Future<void> _initializeAndPlayStream(String videoId) async {
    if (videoId.isEmpty) return;

    try {
      final String? streamUrl = await AudioPlayerService().getStreamUrl(videoId);
      
      if (streamUrl == null || streamUrl.isEmpty) {
        print("YOUTUBE_DIAGNOSTIC_ERROR: Could not retrieve a valid stream URL for $videoId");
        return;
      }

      if (!mounted) return;

      await _player.open(Media(streamUrl), play: true);
      await _player.play();
    } catch (e, stackTrace) {
      print("YOUTUBE_DIAGNOSTIC_ERROR: Failed to load stream: $e");
      print(stackTrace);
    }
  }

  @override
  Future<void> play() async => await _player.play();

  @override
  Future<void> pause() async => await _player.pause();

  @override
  Future<void> seekTo(int seconds) async {
    try {
      await _player.seek(Duration(seconds: seconds));
    } catch (e) {
      print("SEEK_ERROR: Failed to seek to position: $e");
    }
  }

  @override
  Future<void> loadVideo(String videoId) async => await _initializeAndPlayStream(videoId);

  @override
  Future<void> setVolume(double volume) async {
    await _player.setVolume(volume);
  }

  @override
  Future<void> setPlaybackRate(double rate) async {
    await _player.setRate(rate);
  }

  @override
  Future<void> setLooping(bool isLooping) async {
    try {
      setState(() {
        _isLooping = isLooping;
      });
      await _player.setPlaylistMode(isLooping ? PlaylistMode.single : PlaylistMode.none);
    } catch (e) {
      print("SET_LOOPING_ERROR: $e");
    }
  }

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
    return const SizedBox.shrink();
  }
}