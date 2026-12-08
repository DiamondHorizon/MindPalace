import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hive_ce/hive.dart';
import '../widgets/youtube_player_proxy_controller.dart';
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
  YoutubePlayerProxyController get _playerController => GlobalAudioPlayerManager().controller;
  final AudioPlayerService _audioService = AudioPlayerService();
  
  bool _isPlaying = true;
  bool _isLooping = false;
  bool _isLoading = true; 
  bool _isRateLimited = false; 
  Timer? _rateLimitResetTimer;
  Timer? _stuckPlaybackTimer;

  double _volume = 100.0;
  double _playbackRate = 1.0;

  late int currentIndex;
  late String activeVideoId;
  Box? _settingsBox;

  Duration _position = Duration.zero;
  Duration _duration = const Duration(minutes: 3);
  bool _hasInitialSeekApplied = false;
  int _loadGeneration = 0; 
  StreamSubscription? _rateLimitSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    activeVideoId = widget.initialVideoId;
    GlobalAudioPlayerManager().currentVideoId = activeVideoId;

    if (widget.playlistTracks.isNotEmpty) {
      currentIndex = widget.playlistTracks.indexWhere((t) => (t as Map)['id'] == widget.initialVideoId);
      if (currentIndex == -1) currentIndex = 0;
    } else {
      currentIndex = 0;
    }

    _rateLimitSub = _audioService.onRateLimited.listen((_) {
      if (mounted) {
        setState(() {
          _isRateLimited = true;
        });
        
        _rateLimitResetTimer?.cancel();
        _rateLimitResetTimer = Timer(const Duration(seconds: 5), () {
          if (mounted) {
            setState(() {
              _isRateLimited = false;
            });
          }
        });
      }
    });

    _loadSavedPreferences().then((_) {
      if (!mounted) return;
      _refillPrefetchWindow();
      // Ensure initial track and seek position play immediately upon opening
      if (widget.initialSeekSeconds != null && widget.initialSeekSeconds! > 0) {
        _playTrackAt(currentIndex, startSeconds: widget.initialSeekSeconds!);
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _playerController.onTrackEnded = () {
        if (widget.playlistTracks.isNotEmpty && currentIndex < widget.playlistTracks.length - 1) {
          _playTrackAt(currentIndex + 1);
        }
      };

      _playerController.onPositionChanged = (position, duration) {
        if (mounted) {
          setState(() {
            _position = position;
            if (_isLoading && position > const Duration(milliseconds: 100)) {
              _isLoading = false;
              _stuckPlaybackTimer?.cancel();
            }
            if (duration > Duration.zero) {
              _duration = duration;
            }
          });

          // Only save position if actively playing past zero
          if (widget.playlistKey != null && _settingsBox != null && _settingsBox!.isOpen && position.inSeconds > 0) {
            _settingsBox?.put('last_video_id_${widget.playlistKey}', activeVideoId);
            _settingsBox?.put('last_position_${widget.playlistKey}', position.inSeconds);
          }
        }
      };
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      if (!_isPlaying) {
        _playerController.play();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _rateLimitSub?.cancel();
    _rateLimitResetTimer?.cancel();
    _stuckPlaybackTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadSavedPreferences() async {
    try {
      _settingsBox = Hive.isBoxOpen('player_settings') 
          ? Hive.box('player_settings') 
          : await Hive.openBox('player_settings');
          
      setState(() {
        _volume = (_settingsBox?.get('volume', defaultValue: 100.0) as num?)?.toDouble() ?? 100.0;
        _playbackRate = (_settingsBox?.get('playback_rate', defaultValue: 1.0) as num?)?.toDouble() ?? 1.0;
        _isLooping = _settingsBox?.get('is_looping', defaultValue: false) as bool? ?? false;
      });

      await _playerController.setVolume(_volume);
      await _playerController.setPlaybackRate(_playbackRate);
      await _playerController.setLooping(_isLooping);
    } catch (e) {
      print("SETTINGS_LOAD_ERROR: $e");
    }
  }

 void _refillPrefetchWindow() async {
    const int prefetchWindowSize = 5;

    for (int i = 1; i <= prefetchWindowSize; i++) {
      final int targetIndex = currentIndex + i;
      if (widget.playlistTracks.isNotEmpty && targetIndex < widget.playlistTracks.length) {
        final track = widget.playlistTracks[targetIndex] as Map?;
        final String? videoId = track?['id'] as String?;
        if (videoId != null && videoId.isNotEmpty) {
          if (!_audioService.isCached(videoId)) {
            await Future.delayed(const Duration(milliseconds: 400));
            await _audioService.prefetchVideo(videoId);
          }
        }
      }
    }
  }

  void _playTrackAt(int index, {int startSeconds = 0}) async {
    if (widget.playlistTracks.isEmpty) return;
    if (index < 0 || index >= widget.playlistTracks.length) return;
    
    final int currentGen = ++_loadGeneration;
    _stuckPlaybackTimer?.cancel();

    final track = widget.playlistTracks[index] as Map?;
    final String videoId = track?['id'] as String? ?? '';
    final String title = track?['title'] as String? ?? 'Unknown Title';
    final String artist = track?['artist'] as String? ?? widget.initialArtistName;
    final String thumbUrl = track?['thumbnailUrl'] as String? ?? widget.initialThumbnailUrl;

    setState(() {
      currentIndex = index;
      activeVideoId = videoId;
      
      GlobalAudioPlayerManager().currentVideoId = activeVideoId;
      GlobalAudioPlayerManager().currentSongTitle = title;
      GlobalAudioPlayerManager().currentArtistName = artist;
      GlobalAudioPlayerManager().currentThumbnailUrl = thumbUrl;
      GlobalAudioPlayerManager().currentPlaylistTracks = widget.playlistTracks;
      GlobalAudioPlayerManager().currentPlaylistKey = widget.playlistKey;

      _isPlaying = true;
      _isLoading = true; 
      _position = Duration(seconds: startSeconds);
      _duration = const Duration(minutes: 3); 
      _hasInitialSeekApplied = true; // Mark as applied immediately
    });
    
    _refillPrefetchWindow();

    _stuckPlaybackTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && _isLoading) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Stream unavailable or stuck. Skipping track...'), duration: Duration(seconds: 2)),
        );
        if (currentIndex < widget.playlistTracks.length - 1) {
          _playTrackAt(currentIndex + 1);
        }
      }
    });

    if (activeVideoId.isNotEmpty) {
      if (_loadGeneration != currentGen) return;

      await _playerController.loadVideo(activeVideoId);
      
      // If a resume time was specified, seek BEFORE starting playback
      if (startSeconds > 0) {
        await _playerController.seekTo(startSeconds);
      }
      
      if (_loadGeneration != currentGen) return;

      await _playerController.setVolume(_volume);
      await _playerController.setPlaybackRate(_playbackRate);
      await _playerController.setLooping(_isLooping);

      if (widget.playlistKey != null && _settingsBox != null && _settingsBox!.isOpen) {
        _settingsBox?.put('last_video_id_${widget.playlistKey}', activeVideoId);
      }
    }
  }

  void _togglePlayPause() async {
    if (_isPlaying) {
      await _playerController.pause();
    } else {
      await _playerController.play();
    }
    setState(() {
      _isPlaying = !_isPlaying;
    });
  }

  void _toggleLoop() async {
    final newLoopState = !_isLooping;
    setState(() {
      _isLooping = newLoopState;
    });
    await _playerController.setLooping(newLoopState);
    await _settingsBox?.put('is_looping', newLoopState);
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

  void _showQueueBottomSheet() {
    final ScrollController scrollController = ScrollController();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scrollController.hasClients && currentIndex > 0) {
        final targetOffset = (currentIndex * 60.0).clamp(0.0, scrollController.position.maxScrollExtent);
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
        return StatefulBuilder(
          builder: (context, setModalState) {
            Future.delayed(const Duration(seconds: 1), () {
              if (context.mounted) setModalState(() {});
            });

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
                          '${widget.playlistTracks.length} tracks',
                          style: TextStyle(color: Colors.grey.shade400, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                  const Divider(color: Colors.white24),
                  Expanded(
                    child: widget.playlistTracks.isEmpty
                        ? const Center(child: Text('Queue is empty', style: TextStyle(color: Colors.grey)))
                        : ListView.builder(
                            controller: scrollController,
                            itemCount: widget.playlistTracks.length,
                            itemBuilder: (context, index) {
                              final track = widget.playlistTracks[index] as Map?;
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
        );
      },
    );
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
    final Map currentTrack = (widget.playlistTracks.isNotEmpty && currentIndex < widget.playlistTracks.length)
        ? (widget.playlistTracks[currentIndex] as Map? ?? {})
        : {
            'id': widget.initialVideoId,
            'title': widget.initialSongTitle,
            'artist': widget.initialArtistName,
            'thumbnailUrl': widget.initialThumbnailUrl,
          };

    final double maxSeconds = _duration.inSeconds.toDouble() > 0 ? _duration.inSeconds.toDouble() : 1.0;
    final double currentSeconds = _position.inSeconds.toDouble().clamp(0.0, maxSeconds);
    final String thumbnailUrl = (currentTrack['thumbnailUrl'] as String?) ?? widget.initialThumbnailUrl;

    return Scaffold(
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
          if (_isRateLimited)
            IconButton(
              icon: const Icon(Icons.warning_amber_rounded, color: Colors.orangeAccent),
              tooltip: 'YouTube Rate Limited (Backing off)',
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('YouTube rate limit hit. Backing off temporarily...'),
                    duration: Duration(seconds: 2),
                  ),
                );
              },
            ),
          IconButton(
            icon: const Icon(Icons.queue_music, color: Colors.cyanAccent),
            tooltip: 'View Queue',
            onPressed: _showQueueBottomSheet,
          ),
          IconButton(
            icon: const Icon(Icons.link, color: Colors.white70),
            tooltip: 'Copy YouTube Link',
            onPressed: () => _copyYoutubeLink((currentTrack['id'] as String?) ?? activeVideoId),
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
              await _playerController.setPlaybackRate(rate);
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
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.network(
                    thumbnailUrl,
                    fit: BoxFit.cover,
                    width: 240,
                    height: 240,
                    errorBuilder: (context, error, stackTrace) => Container(
                      color: Colors.grey.shade900,
                      child: const Icon(Icons.music_note, color: Colors.white54, size: 64),
                    ),
                  ),
                ),
                if (_isLoading)
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.black45,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Center(
                      child: CircularProgressIndicator(color: Colors.cyanAccent),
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
                    (currentTrack['title'] as String?) ?? 'Unknown Title',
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
                    (currentTrack['artist'] as String?) ?? widget.initialArtistName,
                    style: const TextStyle(color: Colors.white54, fontSize: 16),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  Column(
                    children: [
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          activeTrackColor: Colors.white,
                          inactiveTrackColor: Colors.white24,
                          thumbColor: Colors.white,
                          trackHeight: 4,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                        ),
                        child: Slider(
                          value: currentSeconds,
                          min: 0.0,
                          max: maxSeconds,
                          onChanged: (value) {
                            setState(() {
                              _position = Duration(seconds: value.toInt());
                            });
                          },
                          onChangeEnd: (value) async {
                            final targetSeconds = value.toInt().clamp(0, maxSeconds.toInt());
                            await _playerController.seekTo(targetSeconds);
                          },
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(_formatTime(_position), style: const TextStyle(color: Colors.white54, fontSize: 12)),
                            Text(_formatTime(_duration), style: const TextStyle(color: Colors.white54, fontSize: 12)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(Icons.volume_down, color: Colors.white54, size: 20),
                      Expanded(
                        child: Slider(
                          value: _volume,
                          min: 0.0,
                          max: 100.0,
                          activeColor: Colors.cyanAccent,
                          inactiveColor: Colors.white24,
                          onChanged: (val) async {
                            setState(() => _volume = val);
                            await _playerController.setVolume(val);
                          },
                          onChangeEnd: (val) async {
                            await _settingsBox?.put('volume', val);
                          },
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
                        onPressed: currentIndex > 0 ? () => _playTrackAt(currentIndex - 1) : null,
                      ),
                      const SizedBox(width: 20),
                      Container(
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        child: IconButton(
                          icon: Icon(_isPlaying ? Icons.pause : Icons.play_arrow, color: Colors.black, size: 36),
                          onPressed: _togglePlayPause,
                        ),
                      ),
                      const SizedBox(width: 20),
                      IconButton(
                        icon: const Icon(Icons.skip_next, color: Colors.white, size: 36),
                        onPressed: widget.playlistTracks.isNotEmpty && currentIndex < widget.playlistTracks.length - 1
                            ? () => _playTrackAt(currentIndex + 1)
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
    );
  }
}