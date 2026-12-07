abstract class YoutubePlayerController {
  Future<void> play();
  Future<void> pause();
  Future<void> seekTo(int seconds);
  Future<void> loadVideo(String videoId);
  Future<void> setVolume(double volume);
  Future<void> setPlaybackRate(double rate);
  Future<void> setLooping(bool isLooping);

  // Required setters for track completion and position updates
  set onTrackEnded(void Function()? callback);
  set onPositionChanged(void Function(Duration position, Duration duration)? callback);
}