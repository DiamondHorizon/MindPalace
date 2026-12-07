import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

void showYouTubeImportDialog(BuildContext context, Box playlistsBox) {
  final urlController = TextEditingController();
  bool isLoading = false;

  showDialog(
    context: context,
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF1E1E1E),
            title: const Text('Import YouTube Playlist', style: TextStyle(color: Colors.white)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: urlController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'Paste YouTube Playlist URL',
                    hintStyle: TextStyle(color: Colors.grey.shade600),
                    enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.grey)),
                    focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.cyanAccent)),
                  ),
                ),
                if (isLoading) ...[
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
                onPressed: isLoading ? null : () async {
                  final rawUrl = urlController.text.trim();
                  if (rawUrl.isEmpty) return;

                  setState(() => isLoading = true);

                  try {
                    final apiKey = dotenv.env['YOUTUBE_API_KEY'] ?? '';
                    if (apiKey.isEmpty) {
                      throw Exception('Missing YOUTUBE_API_KEY in .env file.');
                    }

                    // Extract playlist ID
                    String playlistIdStr = rawUrl;
                    if (rawUrl.contains('list=')) {
                      final uri = Uri.tryParse(rawUrl);
                      playlistIdStr = uri?.queryParameters['list'] ?? rawUrl.split('list=').last.split('&').first;
                    }

                    // Fetch tracks and details
                    final importedData = await _fetchYouTubePlaylistData(playlistIdStr, apiKey);

                    // Save new playlist to Hive including the youtubeUrl for future resyncing
                    playlistsBox.add({
                      'id': DateTime.now().millisecondsSinceEpoch.toString(),
                      'title': importedData['title'],
                      'tracks': importedData['tracks'],
                      'youtubeUrl': rawUrl, // Saved so we can resync later!
                      'updatedAt': DateTime.now().toIso8601String(),
                    });

                    if (!context.mounted) return;
                    Navigator.pop(context);
                  } catch (e) {
                    if (!context.mounted) return;
                    setState(() => isLoading = false);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Failed to import playlist: $e')),
                    );
                  }
                },
                child: const Text('Import'),
              ),
            ],
          );
        },
      );
    },
  );
}

/// Helper function called by PlaylistsScreen when resyncing an existing imported playlist
Future<void> fetchAndUpdateYouTubePlaylist(String rawUrl, dynamic playlistKey, Box playlistsBox) async {
  final apiKey = dotenv.env['YOUTUBE_API_KEY'] ?? '';
  if (apiKey.isEmpty) {
    throw Exception('Missing YOUTUBE_API_KEY in .env file.');
  }

  // Extract playlist ID
  String playlistIdStr = rawUrl;
  if (rawUrl.contains('list=')) {
    final uri = Uri.tryParse(rawUrl);
    playlistIdStr = uri?.queryParameters['list'] ?? rawUrl.split('list=').last.split('&').first;
  }

  // Fetch updated playlist data
  final importedData = await _fetchYouTubePlaylistData(playlistIdStr, apiKey);

  // Retrieve existing playlist metadata to preserve its internal ID
  final existingPlaylist = playlistsBox.get(playlistKey) as Map? ?? {};

  // Update the existing Hive entry in place
  playlistsBox.put(playlistKey, {
    'id': existingPlaylist['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
    'title': importedData['title'],
    'tracks': importedData['tracks'],
    'youtubeUrl': rawUrl,
    'updatedAt': DateTime.now().toIso8601String(),
  });
}

/// Shared internal utility to fetch title and all tracks from YouTube API
Future<Map<String, dynamic>> _fetchYouTubePlaylistData(String playlistIdStr, String apiKey) async {
  // 1. Fetch Playlist Title
  final playlistUrl = Uri.parse(
    'https://www.googleapis.com/youtube/v3/playlists?part=snippet&id=$playlistIdStr&key=$apiKey',
  );
  final playlistRes = await http.get(playlistUrl);
  if (playlistRes.statusCode != 200) {
    throw Exception('YouTube API error (${playlistRes.statusCode}): ${playlistRes.body}');
  }

  final playlistData = json.decode(playlistRes.body);
  final playlistItems = playlistData['items'] as List? ?? [];
  if (playlistItems.isEmpty) {
    throw Exception('Playlist not found or is set to Private.');
  }

  final String playlistTitle = playlistItems[0]['snippet']['title'] ?? 'Imported Playlist';

  // 2. Fetch ALL tracks using pagination (nextPageToken)
  List<Map<String, dynamic>> tracks = [];
  String? nextPageToken;

  do {
    final videoUrl = Uri.parse(
      'https://www.googleapis.com/youtube/v3/playlistItems?part=snippet&playlistId=$playlistIdStr&maxResults=50&key=$apiKey'
      '${nextPageToken != null ? '&pageToken=$nextPageToken' : ''}',
    );

    final videoRes = await http.get(videoUrl);
    if (videoRes.statusCode != 200) {
      throw Exception('Failed while fetching tracks: ${videoRes.body}');
    }

    final videoData = json.decode(videoRes.body);
    final items = videoData['items'] as List? ?? [];

    for (final item in items) {
      final snippet = item['snippet'];
      final title = snippet['title'] as String? ?? '';

      // Skip private or deleted videos
      if (title == 'Private video' || title == 'Deleted video') continue;

      final videoId = snippet['resourceId']?['videoId'] as String?;
      if (videoId == null) continue;

      // Clean up "- Topic" from auto-generated music channels
      String artist = snippet['videoOwnerChannelTitle'] ?? snippet['channelTitle'] ?? 'YouTube';
      artist = artist.replaceAll(' - Topic', '');

      final thumbnails = snippet['thumbnails'] as Map<String, dynamic>?;
      final thumbUrl = thumbnails?['high']?['url'] ??
          thumbnails?['medium']?['url'] ??
          thumbnails?['default']?['url'] ??
          'https://i.ytimg.com/vi/$videoId/hqdefault.jpg';

      tracks.add({
        'id': videoId,
        'title': title,
        'artist': artist,
        'thumbnailUrl': thumbUrl,
      });
    }

    nextPageToken = videoData['nextPageToken'];
  } while (nextPageToken != null);

  return {
    'title': playlistTitle,
    'tracks': tracks,
  };
}