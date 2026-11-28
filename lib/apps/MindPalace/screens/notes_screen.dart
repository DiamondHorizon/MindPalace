import 'package:material_ui/material_ui.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:mindpalace/core/sync/sync_router.dart';
import '../../../core/database/db_service.dart';
import '../../Hub/screens/app_hub_screen.dart';

class NotesScreen extends StatefulWidget {
  final VoidCallback? onBackToHome;

  const NotesScreen({super.key, this.onBackToHome});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final Box _notesBox = CoreDatabase.getNotesBox();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  void _handleSearchChanged(String query) {
    setState(() {
      _searchQuery = query.trim().toLowerCase();
    });

    // SECRET TRIGGER: Typing #vault opens the hidden hub/player
    if (_searchQuery == '#vault') {
      _searchController.clear();
      _searchQuery = '';
      
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => const HomeLauncherScreen()),
      );
    }
  }

  void _navigateToEditor({dynamic key, Map? existingNote}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => NoteEditorScreen(
          noteKey: key,
          existingNote: existingNote,
          notesBox: _notesBox,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF000000), // True iOS black background
      appBar: AppBar(
        leading: widget.onBackToHome != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 20),
                onPressed: widget.onBackToHome,
              )
            : null,
        title: const Text('Notes', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 24)),
        backgroundColor: const Color(0xFF000000),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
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
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // iOS Search Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: TextField(
              controller: _searchController,
              onChanged: _handleSearchChanged,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Search notes or #tags...',
                hintStyle: TextStyle(color: Colors.grey.shade600),
                prefixIcon: Icon(Icons.search, color: Colors.grey.shade600),
                filled: true,
                fillColor: const Color(0xFF1C1C1E),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'All Notes',
              style: TextStyle(color: Colors.grey, fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),

          // Full-Width iOS Style Notes List
          Expanded(
            child: ValueListenableBuilder(
              valueListenable: _notesBox.listenable(),
              builder: (context, Box box, _) {
                if (box.isEmpty) {
                  return const Center(
                    child: Text(
                      'No Notes\n(Hint: Type #vault in search)',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey, fontSize: 16),
                    ),
                  );
                }

                final filteredKeys = box.keys.where((key) {
                  final note = box.get(key);
                  if (note is! Map) return false; // Safety check
                  
                  final title = (note['title'] ?? '').toLowerCase();
                  final content = (note['content'] ?? '').toLowerCase();
                  final tags = (note['tags'] as List?)?.map((e) => e.toString().toLowerCase()).toList() ?? [];

                  if (_searchQuery.isEmpty) return true;
                  return title.contains(_searchQuery) ||
                        content.contains(_searchQuery) ||
                        tags.any((tag) => tag.contains(_searchQuery.replaceAll('#', '')));
                }).toList();

                if (filteredKeys.isEmpty) {
                  return const Center(
                    child: Text('No matching notes found', style: TextStyle(color: Colors.grey)),
                  );
                }

                return ListView.builder(
                  itemCount: filteredKeys.length,
                  itemBuilder: (context, index) {
                    final noteKey = filteredKeys[index];
                    final note = box.get(noteKey) as Map;
                    final tags = (note['tags'] as List?)?.map((e) => e.toString()).toList() ?? [];

                    return Dismissible(
                      key: Key(noteKey.toString()),
                      direction: DismissDirection.endToStart,
                      onDismissed: (_) => box.delete(noteKey),
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        color: Colors.redAccent,
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      child: InkWell(
                        onTap: () => _navigateToEditor(key: noteKey, existingNote: note),
                        child: Container(
                          width: double.infinity, // Spans horizontally across the whole page
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          decoration: const BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: Color(0xFF2C2C2E), width: 0.5), // iOS separator line
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                note['title'] ?? 'Untitled',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                note['content'] ?? '',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: Colors.grey.shade400, fontSize: 14),
                              ),
                              if (tags.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  children: tags.map((tag) {
                                    return Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.cyanAccent.withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        '#$tag',
                                        style: const TextStyle(color: Colors.cyanAccent, fontSize: 12),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: Colors.cyanAccent,
        foregroundColor: Colors.black,
        elevation: 0,
        onPressed: () => _navigateToEditor(),
        child: const Icon(Icons.edit_note, size: 28),
      ),
    );
  }
}

// --- Dedicated Full-Screen Note Editor Screen ---
class NoteEditorScreen extends StatefulWidget {
  final dynamic noteKey;
  final Map? existingNote;
  final Box notesBox;

  const NoteEditorScreen({
    super.key,
    this.noteKey,
    this.existingNote,
    required this.notesBox,
  });

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;
  late final TextEditingController _tagsController;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.existingNote?['title'] ?? '');
    _contentController = TextEditingController(text: widget.existingNote?['content'] ?? '');
    
    final rawTags = widget.existingNote?['tags'];
    final existingTags = rawTags is List 
        ? rawTags.map((e) => e.toString()).join(', ') 
        : '';
    _tagsController = TextEditingController(text: existingTags);
  }

  void _saveAndExit() {
    if (_titleController.text.trim().isEmpty && _contentController.text.trim().isEmpty) {
      Navigator.pop(context);
      return;
    }

    final tagsList = _tagsController.text
        .split(',')
        .map((t) => t.trim().toLowerCase())
        .where((t) => t.isNotEmpty)
        .toList();

    final noteData = {
      'id': widget.existingNote?['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
      'title': _titleController.text,
      'content': _contentController.text,
      'tags': tagsList,
      'updatedAt': DateTime.now().toIso8601String(),
    };

    if (widget.noteKey == null) {
      widget.notesBox.add(noteData);
    } else {
      widget.notesBox.put(widget.noteKey, noteData);
    }

    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        backgroundColor: const Color(0xFF000000),
        foregroundColor: Colors.cyanAccent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
          onPressed: _saveAndExit,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.check, color: Colors.cyanAccent),
            onPressed: _saveAndExit,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0),
        child: ListView(
          children: [
            TextField(
              controller: _titleController,
              style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
              decoration: InputDecoration(
                hintText: 'Title',
                hintStyle: TextStyle(color: Colors.grey.shade700),
                border: InputBorder.none,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _tagsController,
              style: const TextStyle(color: Colors.cyanAccent, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Tags (e.g. work, ideas, vault)',
                hintStyle: TextStyle(color: Colors.grey.shade700),
                prefixIcon: const Icon(Icons.tag, color: Colors.cyanAccent, size: 18),
                border: InputBorder.none,
              ),
            ),
            const Divider(color: Color(0xFF2C2C2E)),
            const SizedBox(height: 12),
            TextField(
              controller: _contentController,
              style: const TextStyle(color: Colors.white70, fontSize: 16, height: 1.4),
              maxLines: null,
              keyboardType: TextInputType.multiline,
              decoration: InputDecoration(
                hintText: 'Start typing...',
                hintStyle: TextStyle(color: Colors.grey.shade700),
                border: InputBorder.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}