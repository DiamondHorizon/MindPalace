import 'dart:io';
import 'package:intl/intl.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/sync/sync_router.dart';
import '../../MindPalace/screens/notes_screen.dart';
import '../../Playlister/screens/playlists_screen.dart';
import '../../Waypoint/screens/waypoint_screen.dart';
import '../../Youtubey/screens/youtubey_screen.dart';
import '../../Playlister/widgets/mini_player_bar.dart';
import '../../Settings/log_screen.dart';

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
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (context) => const LogScreen(),
                    ),
                  );
                },
                child: const Text('View Logs'),
              ),
            ),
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
            // Main App Launcher & Active Screen Switcher + Mini Player Bar at bottom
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
                const MiniPlayerBar(),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHomeScreenGrid() {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final bool isIos = !kIsWeb && Platform.isIOS;
    final bool isCompact = screenWidth < 600;
    final double horizontalPad = isCompact ? 16.0 : 28.0;
    final double topPad = isCompact ? 16.0 : 48.0;

    final titleWidget = Text(
      'MindPalace OS',
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: Colors.white70,
        fontSize: isCompact ? 16 : 18,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.4,
      ),
    );

    final dateTimeWidget = Text(
      '${DateFormat.MMMd().format(_now)} · ${DateFormat.Hm().format(_now)}',
      maxLines: 1,
      softWrap: false,
      style: TextStyle(
        color: Colors.white54,
        fontSize: isCompact ? 12 : 14,
        fontWeight: FontWeight.w500,
      ),
    );

    final qrButtonWidget = IconButton(
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      icon: const Icon(Icons.qr_code_scanner, color: Colors.cyanAccent, size: 22),
      tooltip: 'Sync Data',
      onPressed: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const SyncRouter()),
        );
      },
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPad, topPad, horizontalPad, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isIos) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(child: titleWidget),
                const SizedBox(width: 8),
                qrButtonWidget,
              ],
            ),
            const SizedBox(height: 6),
            Center(child: dateTimeWidget),
          ] else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(child: titleWidget),
                dateTimeWidget,
                qrButtonWidget,
              ],
            ),
          ],
          const SizedBox(height: 28),
          Expanded(
            child: GridView.builder(
              itemCount: _installedApps.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                crossAxisSpacing: isCompact ? 12 : 20,
                mainAxisSpacing: isCompact ? 20 : 28,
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