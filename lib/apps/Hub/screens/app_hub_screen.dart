import 'package:material_ui/material_ui.dart';
import 'package:mindpalace/core/sync/sync_router.dart';
import '../../MindPalace/screens/notes_screen.dart';
import '../../Playlister/screens/playlists_screen.dart';
import '../../Waypoint/screens/waypoint_screen.dart';
import '../../Youtubey/screens/youtubey_screen.dart';
import '../../Playlister/screens/player_screen.dart';
import '../../Playlister/widgets/youtube_audio_player_view.dart';
import '../../Playlister/global_audio_player_manager.dart';
import 'package:intl/intl.dart';
import 'dart:async';

class HomeLauncherScreen extends StatefulWidget {
  const HomeLauncherScreen({super.key});

  @override
  State<HomeLauncherScreen> createState() => _HomeLauncherScreenState();
}

class _HomeLauncherScreenState extends State<HomeLauncherScreen> {
  AppItem? _activeApp;
  late final List<AppItem> _installedApps;

  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _installedApps = [
      AppItem(
        name: 'Notes',
        icon: Icons.edit_note_rounded,
        color: Colors.amber,
        screen: NotesScreen(onBackToHome: _goHome),
      ),
      AppItem(
        name: 'Playlister',
        icon: Icons.music_note_rounded,
        color: Colors.cyanAccent,
        iconColor: Colors.black,
        screen: PlaylistsScreen(onBackToHome: _goHome),
      ),
      AppItem(
        name: 'Waypoint',
        icon: Icons.map,
        color: Colors.blue,
        iconColor: Colors.black,
        screen: WaypointScreen(onBackToHome: _goHome),
      ),
      AppItem(
        name: 'Youtubey',
        icon: Icons.youtube_searched_for,
        color: Colors.red,
        iconColor: Colors.black,
        screen: YoutubeyScreen(onBackToHome: _goHome),
      ),
      AppItem(
        name: 'Settings',
        icon: Icons.settings_rounded,
        color: Colors.blueGrey,
        screen: Scaffold(
          backgroundColor: const Color(0xFF000000),
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 20),
              onPressed: _goHome,
            ),
            title: const Text('Settings', style: TextStyle(color: Colors.white)),
          ),
          body: const Center(
            child: Text('Settings App', style: TextStyle(color: Colors.white, fontSize: 24)),
          ),
        ),
      ),
    ];

    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final now = DateTime.now();
      if (now.minute != _now.minute || now.hour != _now.hour) {
        setState(() {
          _now = now;
        });
      }
    });
  }

  void _openApp(AppItem app) {
    setState(() {
      _activeApp = app;
    });
  }

  void _goHome() {
    setState(() {
      _activeApp = null;
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      body: SafeArea(
        child: Stack(
          children: [
            // 1. Persistent Root-Level Audio View (Never unmounts)
            SizedBox(
              height: 0,
              width: 0,
              child: YoutubeAudioPlayerView(
                videoId: GlobalAudioPlayerManager().currentVideoId ?? '',
                controller: GlobalAudioPlayerManager().controller,
              ),
            ),
            
            // 2. Main App Launcher & Active Screen Switcher + Mini Player Bar at bottom
            Column(
              children: [
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: _activeApp == null
                        ? _buildHomeScreenGrid()
                        : KeyedSubtree(
                            key: ValueKey(_activeApp!.name),
                            child: _activeApp!.screen,
                          ),
                  ),
                ),
                // Persistent Mini Player Bar (Shows if a track is active)
                if (GlobalAudioPlayerManager().currentVideoId != null &&
                    GlobalAudioPlayerManager().currentVideoId!.isNotEmpty)
                  _buildMiniPlayerBar(),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniPlayerBar() {
    return GestureDetector(
      onTap: () {
        // Re-open PlayerScreen with the current active track state
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => PlayerScreen(
              initialSongTitle: GlobalAudioPlayerManager().currentSongTitle ?? 'Now Playing',
              initialArtistName: GlobalAudioPlayerManager().currentArtistName ?? 'Unknown Artist',
              initialThumbnailUrl: GlobalAudioPlayerManager().currentThumbnailUrl ?? '',
              initialVideoId: GlobalAudioPlayerManager().currentVideoId!,
              playlistTracks: GlobalAudioPlayerManager().currentPlaylistTracks,
              playlistKey: GlobalAudioPlayerManager().currentPlaylistKey,
            ),
          ),
        ).then((_) => setState(() {})); // Refresh launcher UI upon returning
      },
      child: Container(
        height: 64,
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: const Color(0xFF1E1E1E),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.4),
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
                GlobalAudioPlayerManager().currentThumbnailUrl ?? '',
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
                    GlobalAudioPlayerManager().currentSongTitle ?? 'Unknown Title',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    GlobalAudioPlayerManager().currentArtistName ?? 'Unknown Artist',
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const Icon(Icons.keyboard_arrow_up, color: Colors.cyanAccent),
          ],
        ),
      ),
    );
  }

  Widget _buildHomeScreenGrid() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 48, 28, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'MindPalace OS',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
                Text(
                  '${DateFormat.MMMMd().format(_now)}  ·  ${DateFormat.Hm().format(_now)}',
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.qr_code_scanner, color: Colors.cyanAccent),
                  tooltip: 'Sync Data',
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const SyncRouter()),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          Expanded(
            child: GridView.builder(
              itemCount: _installedApps.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                crossAxisSpacing: 20,
                mainAxisSpacing: 28,
                childAspectRatio: 0.78,
              ),
              itemBuilder: (context, index) {
                final app = _installedApps[index];
                return GestureDetector(
                  onTap: () => _openApp(app),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: app.color,
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            BoxShadow(
                              color: app.color.withValues(alpha: 0.25),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Icon(
                          app.icon,
                          color: app.iconColor,
                          size: 32,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        app.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class AppItem {
  final String name;
  final IconData icon;
  final Color color;
  final Color iconColor;
  final Widget screen;

  AppItem({
    required this.name,
    required this.icon,
    required this.color,
    this.iconColor = Colors.white,
    required this.screen,
  });
}