import 'dart:async';

class AudioPlayerService {
  static final AudioPlayerService _instance = AudioPlayerService._internal();
  factory AudioPlayerService() => _instance;
  AudioPlayerService._internal();

  String? _currentVideoId;
  bool _isPlaying = false;

  final StreamController<bool> _isPlayingController = StreamController<bool>.broadcast();
  final StreamController<Duration> _positionController = StreamController<Duration>.broadcast();
  final StreamController<Duration?> _durationController = StreamController<Duration?>.broadcast();

  Stream<bool> get playingStream => _isPlayingController.stream;
  Stream<Duration> get positionStream => _positionController.stream;
  Stream<Duration?> get durationStream => _durationController.stream;

  String? get currentVideoId => _currentVideoId;

  Future<void> playYouTubeAudio(String videoId) async {
    print('DEBUG [AudioPlayerService]: Requesting playback for videoId: $videoId');
    _currentVideoId = videoId;
    _isPlaying = true;
    _isPlayingController.add(_isPlaying);
  }

  Future<void> pause() async {
    print('DEBUG [AudioPlayerService]: Pausing playback');
    _isPlaying = false;
    _isPlayingController.add(_isPlaying);
  }

  Future<void> resume() async {
    print('DEBUG [AudioPlayerService]: Resuming playback');
    _isPlaying = true;
    _isPlayingController.add(_isPlaying);
  }

  Future<void> seek(Duration position) async {
    print('DEBUG [AudioPlayerService]: Seeking to $position');
    _positionController.add(position);
  }

  Future<void> stop() async {
    print('DEBUG [AudioPlayerService]: Stopping player');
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