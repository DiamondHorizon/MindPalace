import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:media_kit/media_kit.dart';
import 'package:flutter/services.dart';

import 'apps/Waypoint/services/waypoint_watch_service.dart';
import 'apps/Hub/screens/app_hub_screen.dart';
import 'core/database/db_service.dart';
import 'apps/Playlister/music_audio_handler.dart';
import 'apps/Playlister/global_audio_player_manager.dart';
import 'apps/Playlister/proxy/proxy_initializer.dart';
import 'core/debug_log.dart';

AudioHandler? audioHandler;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  DebugLog();
  setupYtLogChannel();
  await WaypointWatchService.instance.ensureInitialized();

  // Start the local proxy first
  await ProxyManager().init();

  // Safely initialize MediaKit
  try {
    MediaKit.ensureInitialized();
  } catch (e) {
    DebugLog().log("MEDIA_KIT_INIT_ERROR: $e");
  }

  // Configure audio session for iOS background playback
  try {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration(
      avAudioSessionCategory: AVAudioSessionCategory.playback,
    ));
    await session.setActive(true);
  } catch (e) {
    DebugLog().log("AUDIO_SESSION_INIT_ERROR: $e");
  }

  // Initialize AudioService
  try {
    audioHandler = await AudioService.init(
      builder: () => MusicAudioHandler(),
      config: const AudioServiceConfig(
        androidNotificationChannelName: 'Music Player',
        androidNotificationChannelId: 'com.mindpalace.music',
        androidNotificationIcon: 'mipmap/ic_launcher',
        androidStopForegroundOnPause: false,
      ),
    );
    if (audioHandler != null) {
      GlobalAudioPlayerManager().attachAudioHandler(audioHandler!);
    }
  } catch (e) {
    DebugLog().log("AUDIO_SERVICE_INIT_ERROR: $e");
  }

  // Load environment variables
  try {
    await dotenv.load(fileName: ".env");
  } catch (e) {
    DebugLog().log("DOTENV_LOAD_ERROR: $e");
  }

  // Initialize database
  try {
    await CoreDatabase.init();
  } catch (e) {
    DebugLog().log("DATABASE_INIT_ERROR: $e");
  }

  if (Platform.isWindows) {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final ytdlp = File('$exeDir\\yt-dlp.exe');

    // Copy from project root bin/ if not already there (same logic as _ensureBinaries)
    if (!ytdlp.existsSync()) {
      var dir = Directory(exeDir);
      for (int i = 0; i < 5; i++) {
        dir = dir.parent;
      }
      final source = File('${dir.path}\\bin\\yt-dlp.exe');
      if (source.existsSync()) {
        source.copySync('$exeDir\\yt-dlp.exe');
      }
    }

    ProxyManager().server.setYtDlpPath('$exeDir\\yt-dlp.exe');
  }

  runApp(
    MaterialApp(
      home: const HomeLauncherScreen(),
      builder: (context, child) {
        if (Platform.isWindows) {
          return ExcludeSemantics(child: child!);
        }
        return child!;
      },
    ),
  );
}

void setupYtLogChannel() {
  const channel = MethodChannel('com.mindpalace/youtube_log');
  channel.setMethodCallHandler((call) async {
    if (call.method == 'log') {
      DebugLog().log(call.arguments as String);
    }
  });
}