import 'package:material_ui/material_ui.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import '../../../core/database/db_service.dart';
import '../youtube_import_helper.dart';
import 'playlist_detail_screen.dart';
import '../../../core/debug_log.dart';

class PlaylistsScreen extends StatefulWidget {
  final VoidCallback? onBackToHome;

  const PlaylistsScreen({super.key, this.onBackToHome});

  @override
  State<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends State<PlaylistsScreen> {
  final Box _playlistsBox = CoreDatabase.getPlaylistsBox();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isAlphabeticalSort = false;
  Box? _settingsBox;
  
  // Track which playlist is currently syncing to show a loading spinner on its icon
  dynamic _syncingKey;

  @override
  void initState() {
    super.initState();
    _loadSortPreference();
  }

  Future<void> _loadSortPreference() async {
    try {
      _settingsBox = await Hive.openBox('player_settings');
      setState(() {
        _isAlphabeticalSort = _settingsBox?.get('playlists_alphabetical_sort', defaultValue: false) as bool;
      });
    } catch (e) {
      DebugLog().log("SETTINGS_LOAD_ERROR: $e");
    }
  }

  Future<void> _toggleSortOrder() async {
    final newState = !_isAlphabeticalSort;
    setState(() {
      _isAlphabeticalSort = newState;
    });
    await _settingsBox?.put('playlists_alphabetical_sort', newState);
  }

  void _showCreatePlaylistDialog({Map? existingPlaylist, dynamic key}) {
    final titleController = TextEditingController(text: existingPlaylist?['title'] ?? '');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
            left: 20,
            right: 20,
            top: 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                key == null ? 'New Playlist' : 'Edit Playlist',
                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: titleController,
                style: const TextStyle(color: Colors.white, fontSize: 18),
                decoration: InputDecoration(
                  hintText: 'Playlist Name',
                  hintStyle: TextStyle(color: Colors.grey.shade600),
                  border: InputBorder.none,
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.cyanAccent,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  if (titleController.text.trim().isEmpty) return;

                  final playlistData = {
                    'id': existingPlaylist?['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
                    'title': titleController.text.trim(),
                    'tracks': existingPlaylist?['tracks'] ?? [],
                    'youtubeUrl': existingPlaylist?['youtubeUrl'], 
                    'updatedAt': DateTime.now().toIso8601String(),
                  };

                  if (key == null) {
                    _playlistsBox.add(playlistData);
                  } else {
                    _playlistsBox.put(key, playlistData);
                  }

                  Navigator.pop(context);
                },
                child: const Text('Save', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }

  Future<void> _resyncYouTubePlaylist(dynamic key, Map playlist) async {
    final String? youtubeUrl = playlist['youtubeUrl'] as String?;
    if (youtubeUrl == null || youtubeUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This playlist was not imported from YouTube.')),
      );
      return;
    }

    setState(() {
      _syncingKey = key;
    });

    try {
      await fetchAndUpdateYouTubePlaylist(youtubeUrl, key, _playlistsBox);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Successfully resynced "${playlist['title']}"!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to resync playlist: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _syncingKey = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        leading: widget.onBackToHome != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 20),
                onPressed: widget.onBackToHome,
              )
            : null,
        title: const Text('Playlists', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 24)),
        backgroundColor: const Color(0xFF000000),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(
              _isAlphabeticalSort ? Icons.sort_by_alpha : Icons.access_time,
              color: Colors.cyanAccent,
            ),
            tooltip: 'Toggle Sort Order',
            onPressed: _toggleSortOrder,
          ),
          IconButton(
            icon: const Icon(Icons.download, color: Colors.cyanAccent),
            tooltip: 'Import YouTube Playlist',
            onPressed: () => showYouTubeImportDialog(context, _playlistsBox),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: TextField(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Search playlists...',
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
          Expanded(
            child: ValueListenableBuilder(
              valueListenable: _playlistsBox.listenable(),
              builder: (context, Box box, _) {
                if (box.isEmpty) {
                  return const Center(
                    child: Text(
                      'No Playlists yet.\nTap + to create one or import from YouTube!',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey, fontSize: 16),
                    ),
                  );
                }

                var keys = box.keys.where((key) {
                  final p = box.get(key) as Map?;
                  if (p == null) return false;
                  final title = (p['title'] ?? '').toLowerCase();
                  if (_searchQuery.isEmpty) return true;
                  return title.contains(_searchQuery);
                }).toList();

                keys.sort((a, b) {
                  final pA = box.get(a) as Map;
                  final pB = box.get(b) as Map;
                  if (_isAlphabeticalSort) {
                    return (pA['title'] ?? '').compareTo(pB['title'] ?? '');
                  } else {
                    return (pB['updatedAt'] ?? '').compareTo(pA['updatedAt'] ?? '');
                  }
                });

                if (keys.isEmpty) {
                  return const Center(child: Text('No matching playlists', style: TextStyle(color: Colors.grey)));
                }

                return ListView.builder(
                  itemCount: keys.length,
                  itemBuilder: (context, index) {
                    final key = keys[index];
                    final playlist = box.get(key) as Map;
                    final tracks = playlist['tracks'] as List? ?? [];
                    final String? youtubeUrl = playlist['youtubeUrl'] as String?;
                    final bool isYouTubeImport = youtubeUrl != null && youtubeUrl.isNotEmpty;
                    final bool isThisSyncing = _syncingKey == key;

                    return Dismissible(
                      key: Key(key.toString()),
                      direction: DismissDirection.endToStart,
                      onDismissed: (_) => box.delete(key),
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        color: Colors.redAccent,
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        title: Text(
                          playlist['title'] ?? 'Untitled',
                          style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '${tracks.length} tracks',
                          style: TextStyle(color: Colors.grey.shade400, fontSize: 14),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isYouTubeImport) ...[
                              isThisSyncing
                                  ? const SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.cyanAccent),
                                    )
                                  : IconButton(
                                      icon: const Icon(Icons.sync, color: Colors.cyanAccent, size: 20),
                                      tooltip: 'Resync with YouTube',
                                      onPressed: () => _resyncYouTubePlaylist(key, playlist),
                                    ),
                              const SizedBox(width: 8),
                            ],
                            const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
                          ],
                        ),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => PlaylistDetailScreen(
                                playlistKey: key,
                                playlist: playlist,
                                playlistsBox: _playlistsBox,
                              ),
                            ),
                          );
                        },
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
        onPressed: () => _showCreatePlaylistDialog(),
        child: const Icon(Icons.add, size: 28),
      ),
    );
  }
}