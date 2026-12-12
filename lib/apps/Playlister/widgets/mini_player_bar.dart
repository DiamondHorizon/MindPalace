import 'package:material_ui/material_ui.dart';
import '../global_audio_player_manager.dart';
import '../screens/player_screen.dart';

class MiniPlayerBar extends StatelessWidget {
  const MiniPlayerBar({super.key});

  @override
  Widget build(BuildContext context) {
    final manager = GlobalAudioPlayerManager();

    return ListenableBuilder(
      listenable: manager,
      builder: (context, _) {
        final videoId = manager.currentVideoId;
        if (videoId == null || videoId.isEmpty) {
          return const SizedBox.shrink();
        }

        return GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => PlayerScreen(
                  initialSongTitle: manager.currentSongTitle ?? 'Now Playing',
                  initialArtistName: manager.currentArtistName ?? 'Unknown Artist',
                  initialThumbnailUrl: manager.currentThumbnailUrl ?? '',
                  initialVideoId: videoId,
                  playlistTracks: manager.currentPlaylistTracks,
                  playlistKey: manager.currentPlaylistKey,
                ),
              ),
            );
          },
          child: Container(
            height: 64,
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: const Color(0xFF1E1E1E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    manager.currentThumbnailUrl ?? '',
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
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        manager.currentSongTitle ?? 'Unknown Title',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        manager.currentArtistName ?? 'Unknown Artist',
                        style: const TextStyle(color: Colors.grey, fontSize: 12),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(
                    manager.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: Colors.cyanAccent,
                  ),
                  onPressed: () => manager.togglePlayPause(),
                ),
                IconButton(
                  icon: const Icon(Icons.skip_next_rounded, color: Colors.white70),
                  onPressed: () => manager.skipNext(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}