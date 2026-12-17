import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:hive_ce/hive.dart';
import 'package:media_kit/media_kit.dart';

import 'audio_player_service.dart';
import 'music_audio_handler.dart';
import '../../core/debug_log.dart';
import 'proxy/proxy_initializer.dart';

class GlobalAudioPlayerManager extends ChangeNotifier {
  static final GlobalAudioPlayerManager _instance = GlobalAudioPlayerManager._internal();
  factory GlobalAudioPlayerManager() => _instance;

  late final Player _player;

  String? currentVideoId;
  String? currentSongTitle;
  String? currentArtistName;
  String? currentThumbnailUrl;
  List<dynamic> currentPlaylistTracks = [];
  dynamic currentPlaylistKey;
  int currentIndex = 0;
  Duration currentPosition = Duration.zero;
  Duration currentDuration = Duration.zero;
  DateTime? _lastTrackStartTime;
  int _loadGeneration = 0;
  bool isPlaying = false;
  bool isTrackLoading = false;
  bool _isLooping = false;
  int _lastSavedSecond = -1;
  int? pendingSeekSeconds;
  String? _lastOpenedVideoId;
  DateTime? _lastOpenedAt;
  bool _isAdvancingTrack = false;
  bool _isLoopingPlaylist = true;
  bool get isLoopingPlaylist => _isLoopingPlaylist;
  bool _isBlindMode = false;
  bool get isBlindMode => _isBlindMode;
  bool _userPaused = false;
  bool get isUserPaused => _userPaused;
  bool _prefetchFullNextTrack = false;
  bool get prefetchFullNextTrack => _prefetchFullNextTrack;
  bool _skipUnavailableTrack = false;

  MusicAudioHandler? _audioHandler;
  MusicAudioHandler? get audioHandler => _audioHandler;

  GlobalAudioPlayerManager._internal() {
    _initPlayer();
  }

  void _initPlayer() {
    _player = Player();

    if (_player.platform is NativePlayer) {
      final native = _player.platform as NativePlayer;
      native.setProperty('vid', 'no');
      native.setProperty('demuxer-lavf-probesize', '32768');
      native.setProperty('demuxer-lavf-analyzeduration', '0.5');
      native.setProperty('demuxer-readahead-secs', '2');
      native.setProperty('cache', 'yes');
      native.setProperty('cache-secs', '300');
    }

    _player.stream.playing.listen((playing) {
      DebugLog().log('PLAYER_STATE: playing=$playing');
      isPlaying = playing;
      notifyListeners();
      _audioHandler?.syncPlaybackState(
        isPlaying: isPlaying,
        position: _isBlindMode ? Duration.zero : currentPosition,
      );
    });

    _player.stream.completed.listen((isCompleted) {
      if (!isCompleted) return;
      if (_isLooping) {
        _player.seek(Duration.zero);
        _player.play();
      } else {
        _onTrackEnded();
      }
    });

    _player.stream.position.listen((position) {
      currentPosition = position;
      if (_player.state.duration > Duration.zero) {
        if (currentDuration != _player.state.duration) {
          currentDuration = _player.state.duration;
          if (!_isBlindMode) {
            _audioHandler?.updateDuration(currentDuration);
          }
        }
      }
      final int sec = position.inSeconds;
      if (currentPlaylistKey != null && sec > 0 && (sec - _lastSavedSecond).abs() >= 3) {
        _lastSavedSecond = sec;
        _writeProgressToHive(sec);
      }

      // Only send real position to lock screen when NOT in blind mode
      if (!_isBlindMode) {
        if (sec % 1 == 0 && _audioHandler != null) {
          _audioHandler!.syncPlaybackState(
            isPlaying: isPlaying,
            position: currentPosition,
          );
        }
      }

      notifyListeners();
    });

    _player.stream.error.listen((error) async {
      DebugLog().log('PLAYER_ERROR_STREAM: $error');

      if (currentVideoId == null || _userPaused) return;

      final id = currentVideoId!;
      final pos = currentPosition.inSeconds;

      DebugLog().log('RECOVERY: retrying current track $id');

      pendingSeekSeconds = pos;

      await Future.delayed(
        const Duration(milliseconds: 500),
      );

      // Don't recover a track if the user has already changed songs.
      if (currentVideoId != id || _userPaused) return;

      _skipUnavailableTrack = false;

      await loadVideo(id);

      if (currentVideoId != id || _userPaused) return;

      // If recovery failed, advance to the next track.
      if (_skipUnavailableTrack && !_isAdvancingTrack) {
        DebugLog().log(
          'RECOVERY: Failed to recover $id, advancing playlist',
        );

        pendingSeekSeconds = null;

        final nextIndex = currentIndex + 1;

        if (nextIndex < currentPlaylistTracks.length) {
          await _advanceToTrack(nextIndex);
        } else if (_isLoopingPlaylist &&
            currentPlaylistTracks.isNotEmpty) {
          await _advanceToTrack(0);
        }
      }
    });
  }

  void _onTrackEnded() {
    DebugLog().log(
      'TRACK_ENDED: advancing=$_isAdvancingTrack idx=$currentIndex '
      'len=${currentPlaylistTracks.length} loopPlaylist=$_isLoopingPlaylist',
    );
    if (_isAdvancingTrack) return;
    if (_lastTrackStartTime != null &&
        DateTime.now().difference(_lastTrackStartTime!) < const Duration(seconds: 1)) {
      return;
    }

    if (currentPlaylistTracks.isNotEmpty &&
        currentIndex < currentPlaylistTracks.length - 1) {
      _advanceToTrack(currentIndex + 1);
    } else if (_isLoopingPlaylist && currentPlaylistTracks.isNotEmpty) {
      _advanceToTrack(0);
    } else {
      isPlaying = false;
      _userPaused = true;
      currentPosition = Duration.zero;
      notifyListeners();
      _audioHandler?.syncPlaybackState(
        isPlaying: false,
        position: Duration.zero,
      );
    }
  }

  Future<void> _advanceToTrack(int targetIndex) async {
    if (_isAdvancingTrack) return;

    _isAdvancingTrack = true;

    try {
      int index = targetIndex;
      int attempts = 0;

      while (attempts < currentPlaylistTracks.length) {
        _skipUnavailableTrack = false;

        await playTrackAt(index);

        if (!_skipUnavailableTrack) {
          return;
        }

        DebugLog().log(
          'AUTO_ADVANCE: Track $index unavailable, trying next'
        );

        attempts++;

        index++;

        if (index >= currentPlaylistTracks.length) {
          if (!_isLoopingPlaylist) {
            return;
          }

          index = 0;
        }
      }

      DebugLog().log('AUTO_ADVANCE: No playable tracks found');

    } finally {
      _isAdvancingTrack = false;
    }
  }

  void attachAudioHandler(AudioHandler handler) {
    if (handler is MusicAudioHandler) {
      _audioHandler = handler;
      _audioHandler!.onPlay = () => resume();
      _audioHandler!.onPause = () => pause();
      _audioHandler!.onSkipNext = () => skipNext();
      _audioHandler!.onSkipPrevious = () => skipPrevious();
      _audioHandler!.onSeek = (pos) async {
        currentPosition = pos;
        await seekTo(pos.inSeconds);
        await saveCurrentProgress();
        _audioHandler?.syncPlaybackState(
          isPlaying: isPlaying,
          position: currentPosition,
        );
      };
    }
  }

  Future<void> loadVideo(String videoId, {int? generation}) async {
    if (videoId.isEmpty) return;

    final int expectedGen = generation ?? ++_loadGeneration;
    if (generation == null) {
      final now = DateTime.now();
      if (_lastOpenedVideoId == videoId &&
          _lastOpenedAt != null &&
          now.difference(_lastOpenedAt!) < const Duration(seconds: 2)) {
        return;
      }
      _lastOpenedVideoId = videoId;
      _lastOpenedAt = now;
    }

    try {
      DebugLog().log('LOAD_VIDEO: Resolving $videoId for playback');
      await AudioPlayerService().resolveForPlayback(videoId);
      if (_loadGeneration != expectedGen) return;

      if (!AudioPlayerService().isCached(videoId)) {
        DebugLog().log('LOAD_VIDEO: Not cached yet for $videoId, retrying prefetch once...');
        await Future.delayed(const Duration(milliseconds: 1200));
        if (_loadGeneration != expectedGen) return;
        await AudioPlayerService().resolveForPlayback(videoId);
        if (_loadGeneration != expectedGen) return;
      }

      if (!AudioPlayerService().isCached(videoId)) {
        DebugLog().log('LOAD_VIDEO: Stream unavailable for $videoId, skipping');
        _skipUnavailableTrack = true;
        markTrackStarted(videoId);
        return;
      }

      final streamUrl = AudioPlayerService().getStreamUrl(videoId);
      DebugLog().log('LOAD_VIDEO: Opening $streamUrl');
      await _player.open(Media(streamUrl), play: !_userPaused);   
      DebugLog().log('LOAD_VIDEO: Opened successfully');
      if (_loadGeneration != expectedGen) return;

      final int? seekSec = pendingSeekSeconds;
      if (seekSec != null && seekSec > 0) {
        pendingSeekSeconds = null;
        await Future.delayed(const Duration(milliseconds: 250));
        if (_loadGeneration != expectedGen) return;
        await _player.seek(Duration(seconds: seekSec));
      }

      markTrackStarted(videoId);
    } catch (e, st) {
      DebugLog().log("PLAYER_ERROR: Failed to load stream: $e");
      print(st);
      markTrackStarted(videoId);
    }
  }

  Future<void> play() async => _player.play();
  Future<void> pause() async {
    _userPaused = true;
    await _player.pause();
    isPlaying = false;
    await saveCurrentProgress();
    notifyListeners();
    _audioHandler?.syncPlaybackState(
      isPlaying: false,
      position: _isBlindMode ? Duration.zero : currentPosition,
    );
  }

  Future<void> resume() async {
    _userPaused = false;
    await _player.play();
    isPlaying = true;
    notifyListeners();
    _audioHandler?.syncPlaybackState(
      isPlaying: true,
      position: _isBlindMode ? Duration.zero : currentPosition,
    );
  }

  Future<void> togglePlayPause() async {
    if (_userPaused) {
      await resume();
    } else {
      await pause();
    }
  }

  Future<void> seekTo(int seconds) async {
    try {
      await _player.seek(Duration(seconds: seconds));
    } catch (e) {
      DebugLog().log("SEEK_ERROR: $e");
    }
  }

  Future<void> setVolume(double volume) async => _player.setVolume(volume);

  Future<void> setPlaybackRate(double rate) async => _player.setRate(rate);

  Future<void> setLooping(bool looping) async {
    _isLooping = looping;
    await _player.setPlaylistMode(
      looping ? PlaylistMode.single : PlaylistMode.none,
    );
  }

  void setPrefetchFullNextTrack(bool enabled) {
    _prefetchFullNextTrack = enabled;
    if (enabled) {
      _prefetchFullNextTrackSegments();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      notifyListeners();
    });
  }

  void setBlindMode(bool enabled) {
    _isBlindMode = enabled;
    if (enabled) {
      // Reset lock screen to 0:00 / no duration
      _audioHandler?.syncPlaybackState(
        isPlaying: isPlaying,
        position: Duration.zero,
      );
      _audioHandler?.updateDuration(Duration.zero);
    }
  }

  bool get isLooping => _isLooping;

  Future<void> loadPlaylistLoopSetting() async {
    final box = await _openSettingsBox();
    if (box == null || !box.isOpen) return;
    _isLoopingPlaylist = box.get('loop_playlist', defaultValue: true) as bool? ?? true;
    notifyListeners();
  }

  Future<void> setLoopingPlaylist(bool enabled) async {
    _isLoopingPlaylist = enabled;
    notifyListeners();
    final box = await _openSettingsBox();
    if (box != null && box.isOpen) {
      await box.put('loop_playlist', enabled);
    }
  }

  Future<void> toggleLoopingPlaylist() async {
    await setLoopingPlaylist(!_isLoopingPlaylist);
  }

  void markTrackStarted(String videoId) {
    if (currentVideoId == videoId && isTrackLoading) {
      isTrackLoading = false;
      notifyListeners();
    }
    if (currentVideoId == videoId) {
      _prefetchUpcomingTracks(windowSize: 4);
    }
  }

  Future<void> playTrackAt(
    int index, {
    int startSeconds = 0,
    List<dynamic>? tracks,
    dynamic playlistKey,
    String fallbackArtist = 'Unknown Artist',
    String fallbackThumbnail = '',
  }) async {
    _lastSavedSecond = startSeconds;
    pendingSeekSeconds = startSeconds > 0 ? startSeconds : null;
    final queue = tracks ?? currentPlaylistTracks;
    if (queue.isEmpty || index < 0 || index >= queue.length) return;

    final gen = ++_loadGeneration;
    _lastTrackStartTime = DateTime.now();

    final track = queue[index] as Map?;
    final String videoId = track?['id'] as String? ?? '';
    final String title = track?['title'] as String? ?? 'Unknown Title';
    final String artist = track?['artist'] as String? ?? fallbackArtist;
    final String thumbUrl = track?['thumbnailUrl'] as String? ?? fallbackThumbnail;

    currentPlaylistTracks = List<dynamic>.from(queue);
    if (playlistKey != null) {
      currentPlaylistKey = playlistKey;
    }
    currentIndex = index;
    currentVideoId = videoId;
    currentSongTitle = title;
    currentArtistName = artist;
    currentThumbnailUrl = thumbUrl;
    isPlaying = !_userPaused;
    isTrackLoading = true;
    currentPosition = Duration(seconds: startSeconds);

    notifyListeners();

    if (currentPlaylistKey != null) {
      await saveQueueSnapshot(
        playlistKey: currentPlaylistKey,
        tracks: currentPlaylistTracks,
        index: currentIndex,
        videoId: videoId,
        positionSeconds: startSeconds,
      );
    }

    _audioHandler?.syncNowPlaying(
      id: videoId,
      title: title,
      artist: artist,
      thumbnailUrl: thumbUrl,
    );
    _audioHandler?.syncPlaybackState(
      isPlaying: !_userPaused,
      position: _isBlindMode ? Duration.zero : currentPosition,
      isLoading: true,
    );

    _lastOpenedVideoId = videoId;
    _lastOpenedAt = DateTime.now();

    if (videoId.isEmpty || _loadGeneration != gen) return;

    await loadVideo(videoId, generation: gen);
    if (_loadGeneration != gen) return;
  }

  Future<void> skipNext() async {
    if (currentPlaylistTracks.isNotEmpty &&
        currentIndex < currentPlaylistTracks.length - 1) {
      await playTrackAt(currentIndex + 1);
    }
  }

  Future<void> skipPrevious() async {
    if (currentIndex > 0) {
      await playTrackAt(currentIndex - 1);
    }
  }

  void _prefetchUpcomingTracks({int windowSize = 4}) {
    if (currentPlaylistTracks.isEmpty) return;
    final audioService = AudioPlayerService();

    for (int i = 1; i <= windowSize; i++) {
      final targetIndex = currentIndex + i;
      if (targetIndex >= currentPlaylistTracks.length) break;
      final track = currentPlaylistTracks[targetIndex] as Map?;
      final nextVideoId = track?['id']?.toString() ?? '';
      if (nextVideoId.isEmpty || audioService.isCached(nextVideoId)) continue;
      unawaited(audioService.prefetchVideo(nextVideoId));
    }

    if (_prefetchFullNextTrack) {
      _prefetchFullNextTrackSegments();
    }
  }

  void _prefetchFullNextTrackSegments() {
    if (currentPlaylistTracks.isEmpty) return;

    int nextIndex = currentIndex + 1;
    if (nextIndex >= currentPlaylistTracks.length) {
      if (!_isLoopingPlaylist) return;
      nextIndex = 0;
    }

    final track = currentPlaylistTracks[nextIndex] as Map?;
    final nextVideoId = track?['id']?.toString() ?? '';
    if (nextVideoId.isEmpty) return;

    unawaited(ProxyManager().server.prefetchFullTrack(nextVideoId));
  }

  // ─── Progress persistence ─────────────────────────────────────────────

  Future<Box?> _openSettingsBox() async {
    try {
      return Hive.isBoxOpen('player_settings')
          ? Hive.box('player_settings')
          : await Hive.openBox('player_settings');
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeProgressToHive(int seconds) async {
    final box = await _openSettingsBox();
    if (box == null || !box.isOpen || currentPlaylistKey == null) return;
    if (currentVideoId != null && currentVideoId!.isNotEmpty) {
      await box.put('last_video_id_$currentPlaylistKey', currentVideoId);
    }
    await box.put('last_position_$currentPlaylistKey', seconds);
    await box.put('saved_index_$currentPlaylistKey', currentIndex);
  }

  Future<void> saveQueueSnapshot({
    required dynamic playlistKey,
    required List<dynamic> tracks,
    required int index,
    String? videoId,
    int? positionSeconds,
  }) async {
    final box = await _openSettingsBox();
    if (box == null || !box.isOpen || playlistKey == null) return;

    final serializedTracks = tracks
        .whereType<Map>()
        .map((t) => Map<String, dynamic>.from(t))
        .toList();

    await box.put('saved_queue_$playlistKey', serializedTracks);
    await box.put('saved_index_$playlistKey', index);
    if (videoId != null && videoId.isNotEmpty) {
      await box.put('last_video_id_$playlistKey', videoId);
    }
    if (positionSeconds != null && positionSeconds > 0) {
      await box.put('last_position_$playlistKey', positionSeconds);
    }
  }

  Future<void> saveCurrentProgress() async {
    if (currentPlaylistKey == null) return;
    await saveQueueSnapshot(
      playlistKey: currentPlaylistKey,
      tracks: currentPlaylistTracks,
      index: currentIndex,
      videoId: currentVideoId,
      positionSeconds: currentPosition.inSeconds,
    );
  }

  @override
  void dispose() {
    super.dispose();
    _player.dispose();
  }
}