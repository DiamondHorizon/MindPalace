import 'package:flutter/material.dart';

class PlayerScreen extends StatefulWidget {
  final String songTitle;
  final String artistName;
  final String thumbnailUrl;

  const PlayerScreen({
    super.key,
    required this.songTitle,
    required this.artistName,
    required this.thumbnailUrl,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  bool _isPlaying = true;
  double _currentProgress = 35.0; // Mock current position in seconds
  final double _totalDuration = 210.0; // Mock total duration (3.5 mins)

  String _formatTime(double seconds) {
    final int mins = seconds.floor() ~/ 60;
    final int secs = seconds.floor() % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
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
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Spacer(),
            
            // Album Art / Thumbnail Container
            Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                color: const Color(0xFF1E1E1E),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.5),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: widget.thumbnailUrl.isNotEmpty
                    ? Image.network(
                        widget.thumbnailUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => const Icon(
                          Icons.music_note,
                          size: 80,
                          color: Colors.grey,
                        ),
                      )
                    : const Icon(Icons.music_note, size: 80, color: Colors.grey),
              ),
            ),
            
            const SizedBox(height: 40),
            
            // Song Title & Artist Info
            Text(
              widget.songTitle,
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
              widget.artistName,
              style: TextStyle(
                color: Colors.grey.shade400,
                fontSize: 16,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            
            const SizedBox(height: 32),
            
            // Progress Bar & Timestamps
            Column(
              children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 4,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                    activeTrackColor: Colors.blueAccent,
                    inactiveTrackColor: Colors.grey.shade800,
                    thumbColor: Colors.blueAccent,
                  ),
                  child: Slider(
                    value: _currentProgress,
                    min: 0,
                    max: _totalDuration,
                    onChanged: (value) {
                      setState(() {
                        _currentProgress = value;
                      });
                      // TODO: Hook up to just_audio player.seek(Duration(seconds: value.toInt()))
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_formatTime(_currentProgress), style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
                      Text(_formatTime(_totalDuration), style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 24),
            
            // Playback Controls (Skip Prev, Play/Pause, Skip Next)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.skip_previous, color: Colors.white, size: 36),
                  onPressed: () {
                    // TODO: Handle previous track
                  },
                ),
                const SizedBox(width: 24),
                Container(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.blueAccent,
                  ),
                  child: IconButton(
                    icon: Icon(
                      _isPlaying ? Icons.pause : Icons.play_arrow,
                      color: Colors.white,
                      size: 40,
                    ),
                    onPressed: () {
                      setState(() {
                        _isPlaying = !_isPlaying;
                      });
                      // TODO: Handle play/pause toggle with just_audio
                    },
                  ),
                ),
                const SizedBox(width: 24),
                IconButton(
                  icon: const Icon(Icons.skip_next, color: Colors.white, size: 36),
                  onPressed: () {
                    // TODO: Handle next track
                  },
                ),
              ],
            ),
            
            const Spacer(),
          ],
        ),
      ),
    );
  }
}