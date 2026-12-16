import 'package:audio_service/audio_service.dart';

class MusicAudioHandler extends BaseAudioHandler with SeekHandler {
  void Function()? onPlay;
  void Function()? onPause;
  void Function()? onSkipNext;
  void Function()? onSkipPrevious;
  void Function()? onStop;
  Future<void> Function(Duration position)? onSeek;

  void syncNowPlaying({
    required String id,
    required String title,
    required String artist,
    String thumbnailUrl = '',
    Duration? duration,
  }) {
    mediaItem.add(
      MediaItem(
        id: id,
        title: title,
        artist: artist,
        album: 'Playlister',
        duration: duration,
        artUri: thumbnailUrl.isNotEmpty ? Uri.tryParse(thumbnailUrl) : null,
      ),
    );
  }

  void syncPlaybackState({
    required bool isPlaying,
    required Duration position,
    Duration? bufferedPosition,
    double speed = 1.0,
    bool isLoading = false,
  }) {
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          isPlaying ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.play,
          MediaAction.pause,
          MediaAction.skipToNext,
          MediaAction.skipToPrevious,
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
          MediaAction.stop,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState:
            isLoading ? AudioProcessingState.loading : AudioProcessingState.ready,
        playing: isPlaying,
        updatePosition: position,
        bufferedPosition: bufferedPosition ?? position,
        speed: speed,
      ),
    );
  }

  @override
  Future<void> play() async {
    onPlay?.call();
  }

  @override
  Future<void> pause() async {
    onPause?.call();
  }

  @override
  Future<void> skipToNext() async {
    onSkipNext?.call();
  }

  @override
  Future<void> skipToPrevious() async {
    onSkipPrevious?.call();
  }

  @override
  Future<void> seek(Duration position) async {
    if (onSeek != null) {
      await onSeek!.call(position);
    }
  }

  @override
  Future<void> stop() async {
    onStop?.call();
    await super.stop();
  }

  void updateDuration(Duration duration) {
    final item = mediaItem.value;
    if (item != null && item.duration != duration) {
      mediaItem.add(item.copyWith(duration: duration));
    }
  }
}