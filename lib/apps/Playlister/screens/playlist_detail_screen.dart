import 'package:material_ui/material_ui.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'player_screen.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:math';

import '../global_audio_player_manager.dart';
import '../audio_player_service.dart';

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
  late Box _settingsBox;
  bool _isBoxReady = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _initSettingsBox();
  }

  Future<void> _initSettingsBox() async {
    try {
      _settingsBox = Hive.isBoxOpen('player_settings') 
          ? Hive.box('player_settings') 
          : await Hive.openBox('player_settings');
    } catch (_) {}
    
    if (mounted) {
      setState(() {
        _isBoxReady = true;
      });
    }
  }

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

                      final latestCurrent =
                          widget.playlistsBox.get(widget.playlistKey) as Map? ?? widget.playlist;
                      final currentTracks = List<dynamic>.from(latestCurrent['tracks'] as List? ?? []);
                      final alreadyExists = currentTracks.whereType().any(
                        (t) => t['id']?.toString() == videoIdStr,
                      );

                      if (alreadyExists) {
                        if (!context.mounted) return;
                        Navigator.pop(context);
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          SnackBar(
                            content: Text('"$title" is already in this playlist'),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                        return;
                      }

                      currentTracks.add({
                        'id': videoIdStr,
                        'title': title,
                        'artist': author,
                        'thumbnailUrl': thumbnailUrl,
                      });

                      widget.playlistsBox.put(widget.playlistKey, {
                        ...Map<String, dynamic>.from(latestCurrent),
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

  void _showAddOptionsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.music_note, color: Colors.cyanAccent),
                title: const Text('Add Song from YouTube', style: TextStyle(color: Colors.white)),
                subtitle: const Text('Paste a YouTube URL or video ID', style: TextStyle(color: Colors.grey)),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _showAddTrackDialog();
                },
              ),
              ListTile(
                leading: const Icon(Icons.playlist_add, color: Colors.cyanAccent),
                title: const Text('Add Another Playlist', style: TextStyle(color: Colors.white)),
                subtitle: const Text('Append tracks from an existing playlist', style: TextStyle(color: Colors.grey)),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _showAddPlaylistDialog();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _showAddPlaylistDialog() {
    final otherEntries = <MapEntry<dynamic, Map>>[];
    for (int i = 0; i < widget.playlistsBox.length; i++) {
      final key = widget.playlistsBox.keyAt(i);
      if (key == widget.playlistKey) continue;
      final value = widget.playlistsBox.getAt(i);
      if (value is Map) {
        otherEntries.add(MapEntry(key, value));
      }
    }

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E1E1E),
          title: const Text('Add Playlist to Current', style: TextStyle(color: Colors.white)),
          content: SizedBox(
            width: double.maxFinite,
            child: otherEntries.isEmpty
                ? const Text('No other playlists available.', style: TextStyle(color: Colors.grey))
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: otherEntries.length,
                    itemBuilder: (context, index) {
                      final sourcePlaylist = otherEntries[index].value;
                      final sourceTitle = sourcePlaylist['title'] as String? ?? 'Untitled Playlist';
                      final sourceTracks = (sourcePlaylist['tracks'] as List? ?? [])
                          .whereType()
                          .toList();

                      return ListTile(
                        title: Text(sourceTitle, style: const TextStyle(color: Colors.white)),
                        subtitle: Text(
                          '${sourceTracks.length} tracks',
                          style: const TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                        trailing: const Icon(Icons.add_rounded, color: Colors.cyanAccent),
                        onTap: () {
                          final latestCurrent =
                              widget.playlistsBox.get(widget.playlistKey) as Map? ?? widget.playlist;
                          final mergedTracks = List<dynamic>.from(latestCurrent['tracks'] as List? ?? []);
                          final existingIds = mergedTracks
                              .whereType()
                              .map((t) => t['id']?.toString() ?? '')
                              .where((id) => id.isNotEmpty)
                              .toSet();

                          int addedCount = 0;
                          for (final track in sourceTracks) {
                            final id = track['id']?.toString() ?? '';
                            if (id.isNotEmpty && existingIds.contains(id)) continue;
                            mergedTracks.add(Map<String, dynamic>.from(track));
                            if (id.isNotEmpty) existingIds.add(id);
                            addedCount++;
                          }

                          widget.playlistsBox.put(widget.playlistKey, {
                            'id': latestCurrent['id'],
                            'title': latestCurrent['title'],
                            'tracks': mergedTracks,
                            'youtubeUrl': latestCurrent['youtubeUrl'],
                            'updatedAt': DateTime.now().toIso8601String(),
                          });

                          Navigator.pop(dialogContext);
                          if (!mounted) return;
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(
                              content: Text('Added $addedCount tracks from "$sourceTitle"'),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: widget.playlistsBox.listenable(),
      builder: (context, Box playlistBox, _) {
        final currentPlaylist = playlistBox.get(widget.playlistKey) as Map? ?? widget.playlist;
        final allTracks = currentPlaylist['tracks'] as List? ?? [];

        final filteredTracks = allTracks.where((t) {
          if (_searchQuery.isEmpty) return true;
          final track = t as Map?;
          if (track == null) return false;
          final title = (track['title'] as String? ?? '').toLowerCase();
          final artist = (track['artist'] as String? ?? '').toLowerCase();
          return title.contains(_searchQuery) || artist.contains(_searchQuery);
        }).toList();

        Box? settingsBox;
        if (_isBoxReady && _settingsBox.isOpen) {
          settingsBox = _settingsBox;
        } else if (Hive.isBoxOpen('player_settings')) {
          settingsBox = Hive.box('player_settings');
        }

        final List<dynamic>? rawSavedQueue =
            settingsBox?.get('saved_queue_${widget.playlistKey}') as List<dynamic>?;
        final String? savedVideoId =
            settingsBox?.get('last_video_id_${widget.playlistKey}') as String?;
        final int savedPositionSeconds =
            (settingsBox?.get('last_position_${widget.playlistKey}', defaultValue: 0) as num?)?.toInt() ?? 0;

        List<dynamic> resumeQueue = List<dynamic>.from(allTracks);
        if (rawSavedQueue != null && rawSavedQueue.isNotEmpty) {
          final allIds = allTracks
              .whereType()
              .map((t) => t['id']?.toString() ?? '')
              .toSet();
          final filteredSaved = rawSavedQueue
              .whereType()
              .where((t) => allIds.contains(t['id']?.toString() ?? ''))
              .toList();
          if (filteredSaved.isNotEmpty) {
            resumeQueue = filteredSaved;
          }
        }

        int savedTrackIndex = -1;
        if (savedVideoId != null && savedVideoId.isNotEmpty) {
          savedTrackIndex = resumeQueue.indexWhere(
            (t) => (t as Map?)?['id'] == savedVideoId,
          );
        }
        if (savedTrackIndex == -1 && rawSavedQueue != null) {
          final int rawIdx =
              (settingsBox?.get('saved_index_${widget.playlistKey}', defaultValue: -1) as num?)?.toInt() ?? -1;
          if (rawIdx >= 0 && rawIdx < resumeQueue.length) {
            savedTrackIndex = rawIdx;
          }
        }

        final bool hasResumePoint = savedTrackIndex != -1 && savedPositionSeconds > 5;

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
            actions: [
              IconButton(
                icon: const Icon(Icons.add, color: Colors.cyanAccent),
                tooltip: 'Add Songs or Playlist',
                onPressed: _showAddOptionsSheet,
              ),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: TextField(
                  controller: _searchController,
                  onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'Search songs in playlist...',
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
              if (allTracks.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white12,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.shuffle, color: Colors.cyanAccent),
                          label: const Text('Shuffle Playlist', style: TextStyle(fontWeight: FontWeight.bold)),
                          onPressed: () {
                            final shuffledTracks = List.from(allTracks)..shuffle(Random());
                            final firstTrack = shuffledTracks.first;
                            AudioPlayerService().prefetchVideo(firstTrack['id']);

                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => PlayerScreen(
                                  initialSongTitle: firstTrack['title'] ?? 'Unknown Track',
                                  initialArtistName: firstTrack['artist'] ?? 'Unknown Artist',
                                  initialThumbnailUrl: firstTrack['thumbnailUrl'] ?? '',
                                  initialVideoId: firstTrack['id'],
                                  playlistTracks: shuffledTracks,
                                  playlistKey: widget.playlistKey,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      if (hasResumePoint) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.cyanAccent,
                              foregroundColor: Colors.black,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            icon: const Icon(Icons.play_arrow),
                            label: const Text('Resume', style: TextStyle(fontWeight: FontWeight.bold)),
                            onPressed: () {
                              final manager = GlobalAudioPlayerManager();
                              final bool isPlayingThisPlaylist =
                                  manager.currentPlaylistKey == widget.playlistKey &&
                                  manager.currentVideoId != null &&
                                  manager.currentVideoId!.isNotEmpty;

                              if (isPlayingThisPlaylist) {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => PlayerScreen(
                                      initialSongTitle: manager.currentSongTitle ?? 'Unknown Track',
                                      initialArtistName: manager.currentArtistName ?? widget.playlist['title'] ?? 'Unknown Artist',
                                      initialThumbnailUrl: manager.currentThumbnailUrl ?? '',
                                      initialVideoId: manager.currentVideoId!,
                                      playlistTracks: manager.currentPlaylistTracks.isNotEmpty
                                          ? manager.currentPlaylistTracks
                                          : allTracks,
                                      playlistKey: widget.playlistKey,
                                    ),
                                  ),
                                );
                                return;
                              }

                              final track = resumeQueue[savedTrackIndex] as Map;
                              final String trackId = track['id']?.toString() ?? '';
                              if (trackId.isNotEmpty) {
                                AudioPlayerService().prefetchVideo(trackId);
                              }

                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => PlayerScreen(
                                    initialSongTitle: track['title'] ?? 'Unknown Track',
                                    initialArtistName: track['artist'] ?? 'Unknown Artist',
                                    initialThumbnailUrl: track['thumbnailUrl'] ?? '',
                                    initialVideoId: trackId,
                                    playlistTracks: resumeQueue,
                                    playlistKey: widget.playlistKey,
                                    initialSeekSeconds: savedPositionSeconds,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              Expanded(
                child: allTracks.isEmpty
                    ? const Center(
                        child: Text(
                          'No songs in this playlist yet.\nTap + to add one!',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey, fontSize: 16),
                        ),
                      )
                    : filteredTracks.isEmpty
                        ? const Center(
                            child: Text(
                              'No matching songs found',
                              style: TextStyle(color: Colors.grey, fontSize: 16),
                            ),
                          )
                        : ListView.builder(
                            itemCount: filteredTracks.length,
                            itemBuilder: (context, index) {
                              final track = filteredTracks[index] as Map?;
                              if (track == null) return const SizedBox.shrink();

                              final trackId = track['id'] ?? '';
                              final title = track['title'] ?? 'Unknown Track';
                              final artist = track['artist'] ?? 'Unknown Artist';
                              final thumbUrl = track['thumbnailUrl'] ?? '';

                              return Dismissible(
                                key: Key(trackId + index.toString()),
                                direction: DismissDirection.endToStart,
                                onDismissed: (_) {
                                  final updatedTracks = List.from(allTracks)..remove(track);
                                  widget.playlistsBox.put(widget.playlistKey, {
                                    'id': currentPlaylist['id'],
                                    'title': currentPlaylist['title'],
                                    'tracks': updatedTracks,
                                    'youtubeUrl': currentPlaylist['youtubeUrl'],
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
                                      thumbUrl,
                                      width: 48,
                                      height: 48,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                        width: 48,
                                        height: 48,
                                        color: Colors.grey.shade900,
                                        child: const Icon(Icons.music_note, color: Colors.white54),
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    title,
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    artist,
                                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  onTap: () {
                                    AudioPlayerService().prefetchVideo(trackId);
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) => PlayerScreen(
                                          initialSongTitle: title,
                                          initialArtistName: artist,
                                          initialThumbnailUrl: thumbUrl,
                                          initialVideoId: trackId,
                                          playlistTracks: allTracks,
                                          playlistKey: widget.playlistKey,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        );
      },
    );
  }
}