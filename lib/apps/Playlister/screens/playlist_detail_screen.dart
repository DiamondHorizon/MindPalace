import 'package:material_ui/material_ui.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'player_screen.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class PlaylistDetailScreen extends StatefulWidget {
  final dynamic playlistKey;
  final Map playlist;
  final Box playlistsBox;

  const PlaylistDetailScreen({
    super.key,
    required this.playlistKey,
    required this.playlist,
    required this.playlistsBox,
  });

  @override
  State<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends State<PlaylistDetailScreen> {
  void _showAddTrackDialog() {
    final urlController = TextEditingController();
    bool isFetching = false;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E1E1E),
              title: const Text('Add Song from YouTube', style: TextStyle(color: Colors.white)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: urlController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Paste YouTube URL or Video ID',
                      hintStyle: TextStyle(color: Colors.grey.shade600),
                      enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.grey)),
                      focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.cyanAccent)),
                    ),
                  ),
                  if (isFetching) ...[
                    const SizedBox(height: 20),
                    const CircularProgressIndicator(color: Colors.cyanAccent),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.cyanAccent, foregroundColor: Colors.black),
                  onPressed: isFetching ? null : () async {
                    final rawUrl = urlController.text.trim();
                    if (rawUrl.isEmpty) return;

                    setDialogState(() => isFetching = true);

                    try {
                      String videoIdStr = rawUrl;
                      if (rawUrl.contains('youtu.be/')) {
                        videoIdStr = rawUrl.split('youtu.be/').last.split('?').first;
                      } else if (rawUrl.contains('watch?v=')) {
                        videoIdStr = rawUrl.split('watch?v=').last.split('&').first;
                      }

                      final oEmbedUrl = Uri.parse(
                        'https://www.youtube.com/oembed?url=https://www.youtube.com/watch?v=$videoIdStr&format=json',
                      );
                      final response = await http.get(oEmbedUrl);

                      if (response.statusCode != 200) {
                        throw Exception('Video not found or unavailable');
                      }

                      final data = jsonDecode(response.body);
                      final title = data['title'] ?? 'Unknown Track';
                      final author = data['author_name'] ?? 'Unknown Artist';
                      final thumbnailUrl = 'https://img.youtube.com/vi/$videoIdStr/hqdefault.jpg';

                      final currentTracks = List.from(widget.playlist['tracks'] ?? []);
                      currentTracks.add({
                        'id': videoIdStr,
                        'title': title,
                        'artist': author,
                        'thumbnailUrl': thumbnailUrl,
                      });

                      widget.playlistsBox.put(widget.playlistKey, {
                        'id': widget.playlist['id'],
                        'title': widget.playlist['title'],
                        'tracks': currentTracks,
                        'updatedAt': DateTime.now().toIso8601String(),
                      });

                      if (!context.mounted) return;
                      Navigator.pop(context);
                    } catch (e) {
                      setDialogState(() => isFetching = false);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Could not fetch video details: $e')),
                      );
                    }
                  },
                  child: const Text('Add'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: widget.playlistsBox.listenable(),
      builder: (context, Box box, _) {
        final currentPlaylist = box.get(widget.playlistKey) as Map? ?? widget.playlist;
        final tracks = currentPlaylist['tracks'] as List? ?? [];

        return Scaffold(
          backgroundColor: const Color(0xFF000000),
          appBar: AppBar(
            title: Text(currentPlaylist['title'] ?? 'Playlist', style: const TextStyle(fontWeight: FontWeight.bold)),
            backgroundColor: const Color(0xFF000000),
            foregroundColor: Colors.cyanAccent,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new, size: 20),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          body: tracks.isEmpty
              ? const Center(
                  child: Text(
                    'No songs in this playlist yet.\nTap + to add one!',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey, fontSize: 16),
                  ),
                )
              : ListView.builder(
                  itemCount: tracks.length,
                  itemBuilder: (context, index) {
                    final track = tracks[index];
                    return Dismissible(
                      key: Key(track['id'] ?? index.toString()),
                      direction: DismissDirection.endToStart,
                      onDismissed: (_) {
                        tracks.removeAt(index);
                        widget.playlistsBox.put(widget.playlistKey, {
                          'id': currentPlaylist['id'],
                          'title': currentPlaylist['title'],
                          'tracks': tracks,
                          'updatedAt': DateTime.now().toIso8601String(),
                        });
                      },
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        color: Colors.redAccent,
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      child: ListTile(
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.network(
                            track['thumbnailUrl'] ?? '',
                            width: 50,
                            height: 50,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                Container(width: 50, height: 50, color: Colors.grey.shade800),
                          ),
                        ),
                        title: Text(
                          track['title'] ?? 'Unknown Track',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          track['artist'] ?? '',
                          style: TextStyle(color: Colors.grey.shade400),
                        ),
                        onTap: () async {
                          final videoId = track['id'];
                          if (videoId != null && videoId.isNotEmpty) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => PlayerScreen(
                                  initialSongTitle: track['title'] ?? 'Unknown Track',
                                  initialArtistName: track['artist'] ?? 'Unknown Artist',
                                  initialThumbnailUrl: track['thumbnailUrl'] ?? '',
                                  initialVideoId: videoId,
                                  playlistTracks: tracks,
                                ),
                              ),
                            );
                          }
                        },
                      ),
                    );
                  },
                ),
          floatingActionButton: FloatingActionButton(
            backgroundColor: Colors.cyanAccent,
            foregroundColor: Colors.black,
            elevation: 0,
            onPressed: _showAddTrackDialog,
            child: const Icon(Icons.add, size: 28),
          ),
        );
      },
    );
  }
}