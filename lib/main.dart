import 'package:material_ui/material_ui.dart';
import 'core/database/db_service.dart';
import 'apps/MindPalace/screens/notes_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await CoreDatabase.init(); // Initialize storage before app starts
  runApp(const MaterialApp(home: NotesScreen()));
}