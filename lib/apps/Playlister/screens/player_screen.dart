import 'package:material_ui/material_ui.dart';
import '../widgets/youtube_audio_player_view.dart';
import '../widgets/youtube_player_proxy_controller.dart';

class PlayerScreen extends StatefulWidget {
  final String initialSongTitle;
  final String initialArtistName;
  final String initialThumbnailUrl;
  final String initialVideoId;
  final List<dynamic> playlistTracks;

  const PlayerScreen({
    super.key,
    required this.initialSongTitle,
    required this.initialArtistName,
    required this.initialThumbnailUrl,
    required this.initialVideoId,
    required this.playlistTracks,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  final YoutubePlayerProxyController _playerController = YoutubePlayerProxyController();
  bool _isPlaying = true;
  late int currentIndex;
  late String activeVideoId;

  // Track playback position state for the progress bar
  Duration _position = Duration.zero;
  Duration _duration = const Duration(minutes: 3); // Default placeholder until loaded

  @override
  void initState() {
    super.initState();
    print('DEBUG [PlayerScreen]: Initialized with videoId: ${widget.initialVideoId}');

    activeVideoId = widget.initialVideoId;

    if (widget.playlistTracks.isNotEmpty) {
      currentIndex = widget.playlistTracks.indexWhere((t) => t['id'] == widget.initialVideoId);
      if (currentIndex == -1) currentIndex = 0;
    } else {
      currentIndex = 0;
    }

    // Bind proxy controller listeners once the frame mounts
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 1. Listen to automatic track completion to play the next song
      _playerController.onTrackEnded = () {
        if (widget.playlistTracks.isNotEmpty && currentIndex < widget.playlistTracks.length - 1) {
          print("PLAYLIST: Auto-advancing to next track index ${currentIndex + 1}");
          _playTrackAt(currentIndex + 1);
        } else {
          print("PLAYLIST: Reached end of playlist.");
        }
      };

      // 2. Listen to position changes for the progress bar
      _playerController.onPositionChanged = (position, duration) {
        if (mounted) {
          setState(() {
            _position = position;
            if (duration > Duration.zero) {
              _duration = duration;
            }
          });
        }
      };
    });
  }

  void _playTrackAt(int index) {
    if (widget.playlistTracks.isEmpty) return;
    if (index < 0 || index >= widget.playlistTracks.length) return;
    
    setState(() {
      currentIndex = index;
      final track = widget.playlistTracks[currentIndex];
      activeVideoId = track['id'] ?? '';
      _isPlaying = true;
      _position = Duration.zero;
    });
    
    print('DEBUG [PlayerScreen]: Switched track to index $currentIndex, videoId: $activeVideoId');
    if (activeVideoId.isNotEmpty) {
      _playerController.loadVideo(activeVideoId);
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

  String _formatTime(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final currentTrack = widget.playlistTracks.isNotEmpty && currentIndex < widget.playlistTracks.length
        ? widget.playlistTracks[currentIndex] 
        : {
            'title': widget.initialSongTitle,
            'artist': widget.initialArtistName,
            'thumbnailUrl': widget.initialThumbnailUrl,
          };

    // Ensure slider value doesn't exceed max duration bounds
    final double maxSeconds = _duration.inSeconds.toDouble() > 0 ? _duration.inSeconds.toDouble() : 1.0;
    final double currentSeconds = _position.inSeconds.toDouble().clamp(0.0, maxSeconds);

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
      ),
      body: Column(
        children: [
          // Player View Container
          Container(
            height: 280,
            width: double.infinity,
            color: Colors.black,
            child: YoutubeAudioPlayerView(
              videoId: activeVideoId,
              controller: _playerController,
            ),
          ),

          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Song Title & Artist
                  Text(
                    currentTrack['title'] ?? 'Unknown Title',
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
                    currentTrack['artist'] ?? widget.initialArtistName,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 16,
                    ),
                    textAlign: TextAlign.center,
                  ),

                  const SizedBox(height: 30),

                  // Progress Bar Slider & Time Labels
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
                          onChangeEnd: (value) {
                            _playerController.seekTo(value.toInt());
                          },
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _formatTime(_position),
                              style: const TextStyle(color: Colors.white54, fontSize: 12),
                            ),
                            Text(
                              _formatTime(_duration),
                              style: const TextStyle(color: Colors.white54, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // Primary Music Controls Row (Previous, Play/Pause, Next)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.skip_previous, color: Colors.white, size: 36),
                        onPressed: currentIndex > 0 
                            ? () => _playTrackAt(currentIndex - 1) 
                            : null,
                      ),
                      const SizedBox(width: 24),
                      Container(
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: IconButton(
                          icon: Icon(
                            _isPlaying ? Icons.pause : Icons.play_arrow,
                            color: Colors.black,
                            size: 36,
                          ),
                          onPressed: _togglePlayPause,
                        ),
                      ),
                      const SizedBox(width: 24),
                      IconButton(
                        icon: const Icon(Icons.skip_next, color: Colors.white, size: 36),
                        onPressed: widget.playlistTracks.isNotEmpty && currentIndex < widget.playlistTracks.length - 1
                            ? () => _playTrackAt(currentIndex + 1)
                            : null,
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // Quick test buttons for debugging
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white54,
                      side: const BorderSide(color: Colors.white24),
                    ),
                    onPressed: () async {
                      await _playerController.loadVideo('dQw4w9WgXcQ');
                    },
                    child: const Text('Load Test Track (Rickroll)'),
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