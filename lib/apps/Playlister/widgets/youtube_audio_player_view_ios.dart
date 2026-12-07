import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'youtube_player_controller.dart';

class YoutubeAudioPlayerViewIOS extends StatefulWidget {
  final String videoId;
  final YoutubePlayerController controller;

  const YoutubeAudioPlayerViewIOS({
    super.key,
    required this.videoId,
    required this.controller,
  });

  @override
  State<YoutubeAudioPlayerViewIOS> createState() =>
      _YoutubeAudioPlayerViewIOSState();
}

class _YoutubeAudioPlayerViewIOSState
    extends State<YoutubeAudioPlayerViewIOS>
    implements YoutubePlayerController {

  late final WebViewController _controller;
  
  void Function()? _onTrackEndedCallback;
  void Function(Duration position, Duration duration)? _onPositionChangedCallback;

  // Track loop state locally to handle looping via JS logic if needed
  bool _isLooping = false;

  @override
  void initState() {
    super.initState();

    (widget.controller as dynamic).delegate = this;

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        'FlutterChannel',
        onMessageReceived: (JavaScriptMessage message) {
          if (message.message == 'TRACK_ENDED') {
            print("IOS_WEBVIEW: Track finished playing.");
            if (_isLooping) {
              // If looping is enabled, replay current video
              play();
            } else {
              _onTrackEndedCallback?.call();
            }
          } else if (message.message.startsWith('POS:')) {
            final parts = message.message.split(':');
            if (parts.length == 3) {
              final currentSec = double.tryParse(parts[1]) ?? 0.0;
              final totalSec = double.tryParse(parts[2]) ?? 0.0;
              _onPositionChangedCallback?.call(
                Duration(seconds: currentSec.toInt()),
                Duration(seconds: totalSec.toInt()),
              );
            }
          }
        },
      );

    _load(widget.videoId);
  }

  @override
  set onTrackEnded(void Function()? callback) {
    _onTrackEndedCallback = callback;
  }

  @override
  set onPositionChanged(void Function(Duration position, Duration duration)? callback) {
    _onPositionChangedCallback = callback;
  }

  void _load(String videoId) {
    _controller.loadHtmlString(_html(videoId));
  }

  String _html(String id) {
    return '''
<html>
<body style="margin:0;background:black">
<div id="player" style="width:100%;height:100%;"></div>

<script src="https://www.youtube.com/iframe_api"></script>

<script>
var player;
var progressInterval;

function onYouTubeIframeAPIReady() {
  player = new YT.Player('player', {
    videoId: '$id',
    playerVars: {
      autoplay: 1,
      controls: 0,
      playsinline: 1
    },
    events: {
      'onStateChange': onPlayerStateChange
    }
  });
}

function onPlayerStateChange(event) {
  if (event.data === 0) {
    clearInterval(progressInterval);
    FlutterChannel.postMessage('TRACK_ENDED');
  }
  else if (event.data === 1) {
    if (progressInterval) clearInterval(progressInterval);
    progressInterval = setInterval(function() {
      if (player && typeof player.getCurrentTime === 'function') {
        var current = player.getCurrentTime();
        var duration = player.getDuration();
        FlutterChannel.postMessage('POS:' + current + ':' + duration);
      }
    }, 1000);
  } else {
    if (progressInterval) clearInterval(progressInterval);
  }
}
</script>

</body>
</html>
''';
  }

  @override
  Future<void> play() async {
    await _controller.runJavaScript('if(player && player.playVideo) player.playVideo();');
  }

  @override
  Future<void> pause() async {
    await _controller.runJavaScript('if(player && player.pauseVideo) player.pauseVideo();');
  }

  @override
  Future<void> seekTo(int seconds) async {
    await _controller.runJavaScript('if(player && player.seekTo) player.seekTo($seconds, true);');
  }

  @override
  Future<void> loadVideo(String videoId) async {
    await _controller.runJavaScript("if(player && player.loadVideoById) player.loadVideoById('$videoId');");
  }

  @override
  Future<void> setVolume(double volume) async {
    // YouTube iframe API expects volume from 0 to 100
    final vol = volume.clamp(0.0, 100.0);
    await _controller.runJavaScript('if(player && player.setVolume) player.setVolume($vol);');
  }

  @override
  Future<void> setPlaybackRate(double rate) async {
    await _controller.runJavaScript('if(player && player.setPlaybackRate) player.setPlaybackRate($rate);');
  }

  @override
  Future<void> setLooping(bool isLooping) async {
    _isLooping = isLooping;
  }

  @override
  void dispose() {
    try {
      (widget.controller as dynamic).delegate = null;
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WebViewWidget(
      controller: _controller,
    );
  }
}