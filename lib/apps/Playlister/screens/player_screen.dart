import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hive_ce/hive.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../global_audio_player_manager.dart';
import '../audio_player_service.dart';

class PlayerScreen extends StatefulWidget {
  final String initialSongTitle;
  final String initialArtistName;
  final String initialThumbnailUrl;
  final String initialVideoId;
  final List<dynamic> playlistTracks;
  final dynamic playlistKey;
  final int? initialSeekSeconds;

  const PlayerScreen({
    super.key,
    required this.initialSongTitle,
    required this.initialArtistName,
    required this.initialThumbnailUrl,
    required this.initialVideoId,
    required this.playlistTracks,
    this.playlistKey,
    this.initialSeekSeconds,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> with WidgetsBindingObserver {
  GlobalAudioPlayerManager get _manager => GlobalAudioPlayerManager();
  final AudioPlayerService _audioService = AudioPlayerService();

  bool _didInitPlayback = false;
  bool _isLooping = false;
  bool _isLoading = true;
  bool _isBlindMode = false;
  bool _isAppForegrounded = true;
  bool _isRoadTripMode = false;
  Timer? _stuckPlaybackTimer;

  double _volume = 100.0;
  double _playbackRate = 1.0;

  Box? _settingsBox;
  int _loadGeneration = 0;
  final FocusNode _keyboardFocusNode = FocusNode();

  int get currentIndex => _manager.currentIndex;
  double? _seekPosition;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _manager.addListener(_syncWakelock);

    int startIndex = 0;
    if (widget.playlistTracks.isNotEmpty) {
      final found = widget.playlistTracks.indexWhere((t) => (t as Map?)?['id'] == widget.initialVideoId);
      startIndex = found == -1 ? 0 : found;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_keyboardFocusNode.hasFocus) {
        _keyboardFocusNode.requestFocus();
      }
    });

    final bool alreadyPlayingSameTrack =
        _manager.currentVideoId == widget.initialVideoId &&
        widget.initialVideoId.isNotEmpty &&
        (widget.initialSeekSeconds == null || widget.initialSeekSeconds == 0);

    if (!alreadyPlayingSameTrack) {
      _manager.currentPlaylistTracks = widget.playlistTracks;
      if (widget.playlistKey != null) {
        _manager.currentPlaylistKey = widget.playlistKey;
      }
      _manager.currentIndex = startIndex;
      _manager.currentVideoId = widget.initialVideoId;
      _manager.currentSongTitle = widget.initialSongTitle;
      _manager.currentArtistName = widget.initialArtistName;
      _manager.currentThumbnailUrl = widget.initialThumbnailUrl;
      _isLoading = true;
    } else {
      _isLoading = false;
    }

    _loadSavedPreferences().then((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _didInitPlayback) return;
        _didInitPlayback = true;
        if (widget.initialSeekSeconds != null && widget.initialSeekSeconds! > 0) {
          _playTrackAt(startIndex, startSeconds: widget.initialSeekSeconds!);
        } else if (!alreadyPlayingSameTrack && widget.initialVideoId.isNotEmpty) {
          _playTrackAt(startIndex, startSeconds: 0);
        }
      });
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _manager.removeListener(_syncWakelock);
    _stuckPlaybackTimer?.cancel();
    _keyboardFocusNode.dispose();
    unawaited(WakelockPlus.disable());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppForegrounded = state == AppLifecycleState.resumed;
    _syncWakelock();
  }

  void _syncWakelock() {
    final bool shouldKeepAwake = _isAppForegrounded && _manager.isPlaying;
    unawaited(WakelockPlus.toggle(enable: shouldKeepAwake));
  }

  Future<void> _loadSavedPreferences() async {
    try {
      _settingsBox = Hive.isBoxOpen('player_settings')
          ? Hive.box('player_settings')
          : await Hive.openBox('player_settings');

      final double loadedVolume = (_settingsBox?.get('volume', defaultValue: 100.0) as num?)?.toDouble() ?? 100.0;
      final double loadedRate = (_settingsBox?.get('playback_rate', defaultValue: 1.0) as num?)?.toDouble() ?? 1.0;
      final bool loadedLoop = _settingsBox?.get('is_looping', defaultValue: false) as bool? ?? false;
      final bool loadedBlindMode = _settingsBox?.get('blind_mode', defaultValue: false) as bool? ?? false;
      final bool loadedRoadTripMode = _settingsBox?.get('prefetch_full_next_track', defaultValue: false) as bool? ?? false;

      if (!mounted) return;
      if (loadedVolume != _volume ||
          loadedRate != _playbackRate ||
          loadedLoop != _isLooping ||
          loadedBlindMode != _isBlindMode ||
          loadedRoadTripMode != _isRoadTripMode) {
        setState(() {
          _volume = loadedVolume;
          _playbackRate = loadedRate;
          _isLooping = loadedLoop;
          _isBlindMode = loadedBlindMode;
          _isRoadTripMode = loadedRoadTripMode;
        });
      }

      _manager.setBlindMode(loadedBlindMode);
      _manager.setPrefetchFullNextTrack(loadedRoadTripMode);
      await _manager.loadPlaylistLoopSetting();
      await _manager.setVolume(_volume);
      await _manager.setPlaybackRate(_playbackRate);
      await _manager.setLooping(_isLooping);
    } catch (e) {
      print("SETTINGS_LOAD_ERROR: $e");
    }
  }

  Future<void> _playTrackAt(int index, {int startSeconds = 0}) async {
    final tracks = _manager.currentPlaylistTracks.isNotEmpty
        ? _manager.currentPlaylistTracks
        : widget.playlistTracks;
    if (tracks.isEmpty || index < 0 || index >= tracks.length) return;

    final int currentGen = ++_loadGeneration;
    _stuckPlaybackTimer?.cancel();

    final track = tracks[index] as Map?;
    final String videoId = track?['id'] as String? ?? '';

    if (mounted) {
      setState(() {
        _isLoading = true;
      });
    }

    _stuckPlaybackTimer = Timer(const Duration(seconds: 15), () {
      if (mounted && _isLoading && _loadGeneration == currentGen) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Stream is taking longer than expected. Tap play to retry.'),
            duration: Duration(seconds: 3),
          ),
        );
      }
    });

    await _manager.playTrackAt(
      index,
      startSeconds: startSeconds,
      tracks: tracks,
      playlistKey: widget.playlistKey ?? _manager.currentPlaylistKey,
      fallbackArtist: widget.initialArtistName,
      fallbackThumbnail: widget.initialThumbnailUrl,
    );

    if (_isBlindMode) {
      _manager.audioHandler?.syncNowPlaying(
        id: videoId,
        title: 'Name That Tune — Blind Mode',
        artist: 'Hidden Artist',
        thumbnailUrl: '',
      );
    }
    
    if (_manager.currentDuration > Duration.zero) {
      _manager.audioHandler?.updateDuration(_manager.currentDuration);
    }

    if (_loadGeneration != currentGen || !mounted) return;

    await _manager.setVolume(_volume);
    await _manager.setPlaybackRate(_playbackRate);
    await _manager.setLooping(_isLooping);

    final key = widget.playlistKey ?? _manager.currentPlaylistKey;
    if (key != null && _settingsBox != null && _settingsBox!.isOpen && videoId.isNotEmpty) {
      await _settingsBox?.put('last_video_id_$key', videoId);
    }
  }

  Future<void> _togglePlayPause() async {
    await _manager.togglePlayPause();
  }

  Future<void> _toggleLoop() async {
    final newLoopState = !_isLooping;
    setState(() {
      _isLooping = newLoopState;
    });
    await _manager.setLooping(newLoopState);
    await _settingsBox?.put('is_looping', newLoopState);
  }

  Future<void> _toggleBlindMode() async {
    final nextBlindState = !_isBlindMode;
    setState(() {
      _isBlindMode = nextBlindState;
    });
    await _settingsBox?.put('blind_mode', nextBlindState);

    _manager.setBlindMode(nextBlindState);

    // Update lock screen
    final tracks = _manager.currentPlaylistTracks.isNotEmpty
        ? _manager.currentPlaylistTracks
        : widget.playlistTracks;
    final activeIndex = _manager.currentIndex;
    final Map? track = (tracks.isNotEmpty && activeIndex >= 0 && activeIndex < tracks.length)
        ? tracks[activeIndex] as Map? : null;

    final String realTitle = track?['title'] as String? ?? _manager.currentSongTitle ?? '';
    final String realArtist = track?['artist'] as String? ?? _manager.currentArtistName ?? '';
    final String thumbUrl = track?['thumbnailUrl'] as String? ?? _manager.currentThumbnailUrl ?? '';
    final String videoId = track?['id'] as String? ?? _manager.currentVideoId ?? '';

    _manager.audioHandler?.syncNowPlaying(
      id: videoId,
      title: nextBlindState ? 'Name That Tune — Blind Mode' : realTitle,
      artist: nextBlindState ? 'Hidden Artist' : realArtist,
      thumbnailUrl: nextBlindState ? '' : thumbUrl,
    );

    if (!nextBlindState && _manager.currentDuration > Duration.zero) {
      _manager.audioHandler?.updateDuration(_manager.currentDuration);
    }
  }

  Future<void> _toggleRoadTripMode() async {
    final nextRoadTripState = !_isRoadTripMode;
    setState(() {
      _isRoadTripMode = nextRoadTripState;
    });
    _manager.setPrefetchFullNextTrack(nextRoadTripState);
    await _settingsBox?.put('prefetch_full_next_track', nextRoadTripState);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nextRoadTripState
              ? 'Road Trip Mode on: Prefetching full next track'
              : 'Road Trip Mode off: Standard prefetching',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }
  
  void _copyYoutubeLink(String videoId) {
    final url = 'https://www.youtube.com/watch?v=$videoId';
    Clipboard.setData(ClipboardData(text: url));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('YouTube link copied to clipboard!'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _adjustVolumeBy(double delta) async {
    final nextVolume = (_volume + delta).clamp(0.0, 100.0);
    if (nextVolume == _volume) return;
    setState(() {
      _volume = nextVolume;
    });
    await _manager.setVolume(nextVolume);
    await _settingsBox?.put('volume', nextVolume);
  }

  Future<void> _handleSkipNext() async {
    if (_manager.currentIndex < _manager.currentPlaylistTracks.length - 1) {
      await _manager.skipNext();
    } else if (_manager.isLoopingPlaylist && _manager.currentPlaylistTracks.isNotEmpty) {
      await _manager.playTrackAt(0);
    }
  }

  Future<void> _handleSkipPrevious() async {
    if (_manager.currentIndex > 0) {
      await _manager.skipPrevious();
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space) {
      if (event is KeyDownEvent) {
        unawaited(_togglePlayPause());
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      if (event is KeyDownEvent) {
        unawaited(_handleSkipNext());
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      if (event is KeyDownEvent) {
        unawaited(_handleSkipPrevious());
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      unawaited(_adjustVolumeBy(5.0));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      unawaited(_adjustVolumeBy(-5.0));
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void _showQueueBottomSheet() {
    final tracks = _manager.currentPlaylistTracks.isNotEmpty
        ? _manager.currentPlaylistTracks
        : widget.playlistTracks;
    final ScrollController scrollController = ScrollController();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scrollController.hasClients && currentIndex > 0) {
        final targetOffset =
            (currentIndex * 60.0).clamp(0.0, scrollController.position.maxScrollExtent);
        scrollController.jumpTo(targetOffset);
      }
    });

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 20),
          height: MediaQuery.of(context).size.height * 0.6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Playback Queue',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '${tracks.length} tracks',
                      style: TextStyle(color: Colors.grey.shade400, fontSize: 14),
                    ),
                  ],
                ),
              ),
              const Divider(color: Colors.white24),
              Expanded(
                child: tracks.isEmpty
                    ? const Center(child: Text('Queue is empty', style: TextStyle(color: Colors.grey)))
                    : ListView.builder(
                        controller: scrollController,
                        itemCount: tracks.length,
                        itemBuilder: (context, index) {
                          final track = tracks[index] as Map?;
                          if (track == null) return const SizedBox.shrink();

                          final isCurrent = index == currentIndex;
                          final videoId = track['id'] as String? ?? '';
                          final isCached = videoId.isNotEmpty && _audioService.isCached(videoId);
                          final title = track['title'] as String? ?? 'Unknown Title';
                          final artist = track['artist'] as String? ?? 'Unknown Artist';
                          final thumbUrl = track['thumbnailUrl'] as String? ?? '';

                          return ListTile(
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: Image.network(
                                thumbUrl,
                                width: 44,
                                height: 44,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  width: 44,
                                  height: 44,
                                  color: Colors.grey.shade900,
                                  child: const Icon(Icons.music_note, color: Colors.white54, size: 20),
                                ),
                              ),
                            ),
                            title: Text(
                              title,
                              style: TextStyle(
                                color: isCurrent ? Colors.cyanAccent : Colors.white,
                                fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              artist,
                              style: const TextStyle(color: Colors.grey, fontSize: 13),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Tooltip(
                                  message: isCached ? 'Stream URL cached' : 'Not cached yet',
                                  child: Icon(
                                    isCached ? Icons.offline_bolt : Icons.cloud_queue,
                                    color: isCached ? Colors.greenAccent : Colors.white24,
                                    size: 18,
                                  ),
                                ),
                                if (isCurrent) ...[
                                  const SizedBox(width: 8),
                                  const Icon(Icons.equalizer, color: Colors.cyanAccent),
                                ],
                              ],
                            ),
                            onTap: () {
                              Navigator.pop(context);
                              _playTrackAt(index);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    ).whenComplete(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        scrollController.dispose();
      });
    });
  }

  void _showAddToPlaylistDialog(Map currentTrack) async {
    Box? playlistsBox;
    try {
      playlistsBox = Hive.isBoxOpen('playlsiter_playlists')
          ? Hive.box('playlsiter_playlists')
          : await Hive.openBox('playlsiter_playlists');
    } catch (_) {}

    if (!mounted || playlistsBox == null) return;

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E1E1E),
          title: const Text('Add to Playlist', style: TextStyle(color: Colors.white)),
          content: SizedBox(
            width: double.maxFinite,
            child: playlistsBox!.isEmpty
                ? const Text('No other playlists found.', style: TextStyle(color: Colors.grey))
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: playlistsBox.length,
                    itemBuilder: (context, index) {
                      final key = playlistsBox!.keyAt(index);
                      final playlist = playlistsBox.getAt(index) as Map?;
                      if (playlist == null) return const SizedBox.shrink();

                      final title = playlist['title'] as String? ?? 'Playlist';

                      return ListTile(
                        title: Text(title, style: const TextStyle(color: Colors.white)),
                        trailing: const Icon(Icons.add_rounded, color: Colors.cyanAccent),
                        onTap: () {
                          final tracks = List.from(playlist['tracks'] as List? ?? []);
                          tracks.add(currentTrack);

                          playlistsBox!.put(key, {
                            'id': playlist['id'],
                            'title': title,
                            'tracks': tracks,
                            'youtubeUrl': playlist['youtubeUrl'],
                            'updatedAt': DateTime.now().toIso8601String(),
                          });

                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Added to "$title"')),
                          );
                        },
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
          ],
        );
      },
    );
  }

  String _formatTime(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: ListenableBuilder(
        listenable: _manager,
        builder: (context, _) {
          final tracks = _manager.currentPlaylistTracks.isNotEmpty
              ? _manager.currentPlaylistTracks
              : widget.playlistTracks;
          final activeId = _manager.currentVideoId ?? widget.initialVideoId;
          final activeIndex = _manager.currentIndex;
          final bool userPaused = _manager.isUserPaused;
          final bool showLoading = _manager.isTrackLoading || _isLoading;

          final Map currentTrack = (tracks.isNotEmpty && activeIndex >= 0 && activeIndex < tracks.length)
              ? (tracks[activeIndex] as Map? ?? {})
              : {
                  'id': activeId,
                  'title': _manager.currentSongTitle ?? widget.initialSongTitle,
                  'artist': _manager.currentArtistName ?? widget.initialArtistName,
                  'thumbnailUrl': _manager.currentThumbnailUrl ?? widget.initialThumbnailUrl,
                };

          final String thumbnailUrl =
              (currentTrack['thumbnailUrl'] as String?) ?? _manager.currentThumbnailUrl ?? widget.initialThumbnailUrl;
          final String displayTitle =
              (currentTrack['title'] as String?) ?? _manager.currentSongTitle ?? 'Unknown Title';
          final String displayArtist =
              (currentTrack['artist'] as String?) ?? _manager.currentArtistName ?? widget.initialArtistName;

          return Focus(
            focusNode: _keyboardFocusNode,
            autofocus: true,
            onKeyEvent: _handleKeyEvent,
            child: Scaffold(
              backgroundColor: const Color(0xFF000000),
              appBar: AppBar(
                backgroundColor: Colors.transparent,
                elevation: 0,
                leading: IconButton(
                  icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white, size: 30),
                  onPressed: () => Navigator.pop(context),
                ),
                title: const Text(
                  'Now Playing',
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                ),
                centerTitle: true,
                actions: [
                  IconButton(
                    tooltip: _isRoadTripMode
                        ? 'Road trip mode: On (Full next track)'
                        : 'Road trip mode: Off (Standard prefetch)',
                    icon: Icon(
                      Icons.directions_car,
                      color: _isRoadTripMode ? Colors.cyanAccent : Colors.white70,
                    ),
                    onPressed: _toggleRoadTripMode,
                  ),
                  IconButton(
                    tooltip: _isBlindMode ? 'Blind mode: On' : 'Blind mode: Off',
                    icon: Icon(
                      _isBlindMode ? Icons.visibility_off : Icons.visibility,
                      color: _isBlindMode ? Colors.cyanAccent : Colors.white70,
                    ),
                    onPressed: _toggleBlindMode,
                  ),
                  IconButton(
                    tooltip: _manager.isLoopingPlaylist ? 'Playlist loop: On' : 'Playlist loop: Off',
                    icon: Icon(
                      Icons.repeat,
                      color: _manager.isLoopingPlaylist ? Colors.cyan : Colors.grey,
                    ),
                    onPressed: () => _manager.toggleLoopingPlaylist(),
                  ),
                  IconButton(
                    icon: const Icon(Icons.queue_music, color: Colors.cyanAccent),
                    tooltip: 'View Queue',
                    onPressed: _showQueueBottomSheet,
                  ),
                  IconButton(
                    icon: const Icon(Icons.link, color: Colors.white70),
                    tooltip: 'Copy YouTube Link',
                    onPressed: () => _copyYoutubeLink((currentTrack['id'] as String?) ?? activeId),
                  ),
                  IconButton(
                    icon: const Icon(Icons.playlist_add, color: Colors.cyanAccent),
                    tooltip: 'Add to Playlist',
                    onPressed: () => _showAddToPlaylistDialog(currentTrack),
                  ),
                  PopupMenuButton<double>(
                    icon: Text('${_playbackRate}x', style: const TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.bold)),
                    onSelected: (rate) async {
                      setState(() => _playbackRate = rate);
                      await _manager.setPlaybackRate(rate);
                      await _settingsBox?.put('playback_rate', rate);
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(value: 0.5, child: Text('0.5x')),
                      const PopupMenuItem(value: 0.8, child: Text('0.8x')),
                      const PopupMenuItem(value: 1.0, child: Text('Normal (1.0x)')),
                      const PopupMenuItem(value: 1.25, child: Text('1.25x')),
                      const PopupMenuItem(value: 1.5, child: Text('1.5x')),
                      const PopupMenuItem(value: 2.0, child: Text('2.0x')),
                    ],
                  ),
                ],
              ),
              body: Column(
                children: [
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 240,
                    width: 240,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 240,
                          height: 240,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade900,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: _isBlindMode
                              ? const Center(
                                  child: Icon(
                                    Icons.help_outline,
                                    color: Colors.cyanAccent,
                                    size: 72,
                                  ),
                                )
                              : ClipRRect(
                                  borderRadius: BorderRadius.circular(16),
                                  child: Image.network(
                                    thumbnailUrl,
                                    fit: BoxFit.cover,
                                    width: 240,
                                    height: 240,
                                    errorBuilder: (context, error, stackTrace) => const Center(
                                      child: Icon(Icons.music_note, color: Colors.white54, size: 64),
                                    ),
                                  ),
                                ),
                        ),
                        ExcludeSemantics(
                          child: IgnorePointer(
                            ignoring: !showLoading,
                            child: Opacity(
                              opacity: showLoading ? 1.0 : 0.0,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: const Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.cyanAccent,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _isBlindMode ? 'Name That Tune — Blind Mode' : displayTitle,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _isBlindMode ? 'Hidden Artist' : displayArtist,
                            style: const TextStyle(color: Colors.white54, fontSize: 16),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 20),
                          ExcludeSemantics(
                            child: Builder(
                              builder: (context) {
                                final pos = _manager.currentPosition;
                                final dur = _manager.currentDuration;
                                final double maxSeconds = dur.inSeconds.toDouble() > 0 ? dur.inSeconds.toDouble() : 1.0;

                                // Clear loading state once playback actually starts
                                if (_isLoading && !_manager.isTrackLoading && pos > Duration.zero) {
                                  WidgetsBinding.instance.addPostFrameCallback((_) {
                                    if (mounted) {
                                      _stuckPlaybackTimer?.cancel();
                                      setState(() => _isLoading = false);
                                    }
                                  });
                                }

                                return Column(
                                  children: [
                                    ExcludeSemantics(
                                      child: SliderTheme(
                                        data: SliderTheme.of(context).copyWith(
                                          activeTrackColor: Colors.white,
                                          inactiveTrackColor: Colors.white24,
                                          thumbColor: Colors.white,
                                          trackHeight: 4,
                                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                                        ),
                                        child: Slider(
                                          value: _seekPosition ??
                                              _manager.currentPosition.inSeconds.toDouble().clamp(0.0, maxSeconds),
                                          min: 0.0,
                                          max: maxSeconds,
                                          onChanged: (value) {
                                            setState(() => _seekPosition = value);
                                          },
                                          onChangeEnd: (value) async {
                                            setState(() => _seekPosition = null);
                                            final targetSeconds = value.toInt().clamp(0, maxSeconds.toInt());
                                            await _manager.seekTo(targetSeconds);
                                          },
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          ExcludeSemantics(
                                            child: Text(
                                              _isBlindMode ? '--:--' : _formatTime(pos),
                                              style: const TextStyle(color: Colors.white54, fontSize: 12),
                                            ),
                                          ),
                                          ExcludeSemantics(
                                            child: Text(
                                              _isBlindMode ? '--:--' : _formatTime(dur),
                                              style: const TextStyle(color: Colors.white54, fontSize: 12),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              const Icon(Icons.volume_down, color: Colors.white54, size: 20),
                              Expanded(
                                child: ExcludeSemantics(
                                  child: Slider(
                                    value: _volume,
                                    min: 0.0,
                                    max: 100.0,
                                    activeColor: Colors.cyanAccent,
                                    inactiveColor: Colors.white24,
                                    onChanged: (val) async {
                                      setState(() => _volume = val);
                                      await _manager.setVolume(val);
                                    },
                                    onChangeEnd: (val) async {
                                      await _settingsBox?.put('volume', val);
                                    },
                                  ),
                                ),
                              ),
                              const Icon(Icons.volume_up, color: Colors.white54, size: 20),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                icon: Icon(
                                  Icons.repeat,
                                  color: _isLooping ? Colors.cyanAccent : Colors.white54,
                                  size: 28,
                                ),
                                onPressed: _toggleLoop,
                              ),
                              const SizedBox(width: 16),
                              IconButton(
                                icon: const Icon(Icons.skip_previous, color: Colors.white, size: 36),
                                onPressed: activeIndex > 0 ? () => _playTrackAt(activeIndex - 1) : null,
                              ),
                              const SizedBox(width: 20),
                              Container(
                                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                                child: IconButton(
                                  icon: Icon(userPaused ? Icons.play_arrow : Icons.pause, color: Colors.black, size: 36),
                                  onPressed: _togglePlayPause,
                                ),
                              ),
                              const SizedBox(width: 20),
                              IconButton(
                                icon: const Icon(Icons.skip_next, color: Colors.white, size: 36),
                                onPressed: tracks.isNotEmpty && activeIndex < tracks.length - 1
                                    ? () => _playTrackAt(activeIndex + 1)
                                    : null,
                              ),
                              const SizedBox(width: 44),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}