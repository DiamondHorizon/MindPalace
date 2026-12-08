import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mindpalace/apps/Playlister/audio_player_service.dart';
import 'package:mindpalace/apps/Playlister/music_audio_handler.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:media_kit/media_kit.dart';

import 'apps/Hub/screens/app_hub_screen.dart';
import 'core/database/db_service.dart';

late AudioHandler audioHandler;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Hive cache immediately on boot
  try {
    await AudioPlayerService().initHive();
  } catch (e) {
    print("AUDIO_CACHE_INIT_ERROR: $e");
  }

  // Safely initialize MediaKit
  try {
    MediaKit.ensureInitialized();
  } catch (e) {
    print("MEDIA_KIT_INIT_ERROR: $e");
  }

  // Initialize AudioService with error handling to prevent white screen freeze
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
  } catch (e) {
    print("AUDIO_SERVICE_INIT_ERROR: $e");
  }

  // Load environment variables safely
  try {
    await dotenv.load(fileName: ".env");
  } catch (e) {
    print("DOTENV_LOAD_ERROR: $e");
  }

  // Initialize database
  try {
    await CoreDatabase.init();
  } catch (e) {
    print("DATABASE_INIT_ERROR: $e");
  }

  runApp(
    const MaterialApp(
      home: HomeLauncherScreen(),
    ),
  );
}