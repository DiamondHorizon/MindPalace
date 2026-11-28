import 'youtube_player_controller.dart';

class YoutubePlayerProxyController implements YoutubePlayerController {
  YoutubePlayerController? delegate;

  @override
  Future<void> play() async {
    await delegate?.play();
  }

  @override
  Future<void> pause() async {
    await delegate?.pause();
  }

  @override
  Future<void> seekTo(int seconds) async {
    await delegate?.seekTo(seconds);
  }

  @override
  Future<void> loadVideo(String videoId) async {
    await delegate?.loadVideo(videoId);
  }

  @override
  set onTrackEnded(void Function()? callback) {
    if (delegate != null) {
      delegate!.onTrackEnded = callback;
    }
  }

  @override
  set onPositionChanged(void Function(Duration position, Duration duration)? callback) {
    if (delegate != null) {
      delegate!.onPositionChanged = callback;
    }
  }
}