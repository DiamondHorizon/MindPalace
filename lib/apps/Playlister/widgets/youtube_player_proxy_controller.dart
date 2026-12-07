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

  Future<void> setVolume(double volume) async {
    await delegate?.setVolume(volume);
  }

  Future<void> setPlaybackRate(double rate) async {
    await delegate?.setPlaybackRate(rate);
  }

  Future<void> setLooping(bool isLooping) async {
    await delegate?.setLooping(isLooping);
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