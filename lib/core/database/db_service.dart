import 'package:hive_ce_flutter/hive_ce_flutter.dart';

class CoreDatabase {
  // Define box names for your different mini-apps
  static const String notesBoxName = 'mindpalace_notes';
  static const String settingsBoxName = 'mindpalace_settings';

  // Initialize Hive in main() before runApp()
  static Future<void> init() async {
    await Hive.initFlutter();
    
    // Open boxes for your mini-apps
    await Hive.openBox(notesBoxName);
    await Hive.openBox(settingsBoxName);
  }

  // Generic helper to get the notes box
  static Box getNotesBox() {
    return Hive.box(notesBoxName);
  }
}