import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mindpalace/apps/Playlister/music_audio_handler.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:media_kit/media_kit.dart';

import 'apps/Hub/screens/app_hub_screen.dart';
import 'core/database/db_service.dart';
import 'apps/MindPalace/screens/notes_screen.dart';

late AudioHandler audioHandler;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  MediaKit.ensureInitialized();

  audioHandler = await AudioService.init(
    builder: () => MusicAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelName: 'Music Player',
      androidNotificationChannelId: 'com.mindpalace.music',
      androidNotificationIcon: 'mipmap/ic_launcher',
      androidStopForegroundOnPause: false,
    ),
  );

  await dotenv.load(fileName: ".env");
  await CoreDatabase.init();

  runApp(
    const MaterialApp(
      home: HomeLauncherScreen(), //NotesScreen(),
    ),
  );
}