import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart' as shelf_router;
import '../../../core/database/db_service.dart';

class ComputerSyncServerScreen extends StatefulWidget {
  const ComputerSyncServerScreen({super.key});

  @override
  State<ComputerSyncServerScreen> createState() => _ComputerSyncServerScreenState();
}

class _ComputerSyncServerScreenState extends State<ComputerSyncServerScreen> {
  HttpServer? _server;
  String? _syncUrl;
  String _statusMessage = 'Ready to start sync server';

  Future<String?> _getLocalIpAddress() async {
    try {
      for (var interface in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
        for (var addr in interface.addresses) {
          if (addr.isLoopback) continue;
          final ip = addr.address;
          if (ip.startsWith('169.254.')) continue;
          return ip;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> _startServer() async {
    setState(() {
      _statusMessage = 'Starting server...';
    });

    final String? ip = await _getLocalIpAddress();
    if (ip == null || ip.isEmpty) {
      setState(() {
        _statusMessage =
            'No local Wi-Fi/LAN IP found. Connect your computer to Wi-Fi/LAN and try again.';
      });
      return;
    }
    final router = shelf_router.Router();

    router.post('/sync-data', (shelf.Request request) async {
      try {
        final payload = await request.readAsString();
        final phoneData = jsonDecode(payload);
        final phoneNotes = phoneData['notes'] as List? ?? [];
        final phonePlaylists = phoneData['playlists'] as List? ?? [];

        final notesBox = CoreDatabase.getNotesBox();
        final playlistsBox = CoreDatabase.getPlaylistsBox();

        // 1. Smart Merge Notes on Computer
        for (var incoming in phoneNotes) {
          final incomingId = incoming['id'];
          dynamic existingKey;
          for (var key in notesBox.keys) {
            final existingNote = notesBox.get(key) as Map?;
            if (existingNote != null && existingNote['id'] == incomingId) {
              existingKey = key;
              break;
            }
          }

          if (existingKey != null) {
            notesBox.put(existingKey, {
              'id': incomingId,
              'title': incoming['title'],
              'content': incoming['content'],
              'tags': incoming['tags'],
              'updatedAt': incoming['updatedAt'],
            });
          } else {
            notesBox.add({
              'id': incomingId ?? DateTime.now().millisecondsSinceEpoch.toString(),
              'title': incoming['title'],
              'content': incoming['content'],
              'tags': incoming['tags'],
              'updatedAt': incoming['updatedAt'],
            });
          }
        }

        // 2. Smart Merge Playlists on Computer
        for (var incoming in phonePlaylists) {
          final incomingId = incoming['id'];
          dynamic existingKey;
          for (var key in playlistsBox.keys) {
            final existingPlaylist = playlistsBox.get(key) as Map?;
            if (existingPlaylist != null && existingPlaylist['id'] == incomingId) {
              existingKey = key;
              break;
            }
          }

          final existingPlaylist =
              existingKey != null ? playlistsBox.get(existingKey) as Map? : null;
          final mergedYoutubeUrl =
              incoming['youtubeUrl'] ?? existingPlaylist?['youtubeUrl'];

          final playlistMap = {
            'id': incomingId ??
                existingPlaylist?['id'] ??
                DateTime.now().millisecondsSinceEpoch.toString(),
            'title': incoming['title'],
            'tracks': incoming['tracks'],
            if (mergedYoutubeUrl != null && mergedYoutubeUrl.toString().isNotEmpty)
              'youtubeUrl': mergedYoutubeUrl,
            'updatedAt': incoming['updatedAt'],
          };

          if (existingKey != null) {
            playlistsBox.put(existingKey, playlistMap);
          } else {
            playlistsBox.add(playlistMap);
          }
        }

        setState(() {
          _statusMessage = 'Synced! Received ${phoneNotes.length} notes & ${phonePlaylists.length} playlists.';
        });

        // Gather computer notes
        final computerNotesList = [];
        for (var key in notesBox.keys) {
          final note = notesBox.get(key) as Map;
          computerNotesList.add({
            'id': note['id'] ?? key.toString(),
            'title': note['title'],
            'content': note['content'],
            'tags': note['tags'],
            'updatedAt': note['updatedAt'],
          });
        }

        // Gather computer playlists
        final computerPlaylistsList = [];
        for (var key in playlistsBox.keys) {
          final p = playlistsBox.get(key) as Map;
          computerPlaylistsList.add({
            'id': p['id'] ?? key.toString(),
            'title': p['title'],
            'tracks': p['tracks'],
            'youtubeUrl': p['youtubeUrl'],
            'updatedAt': p['updatedAt'],
          });
        }

        final computerPayload = {
          'notes': computerNotesList,
          'playlists': computerPlaylistsList,
        };

        return shelf.Response.ok(
          jsonEncode(computerPayload),
          headers: {'Content-Type': 'application/json'},
        );
      } catch (e) {
        return shelf.Response.internalServerError(body: 'Sync error: $e');
      }
    });

    try {
      _server = await shelf_io.serve(router.call, InternetAddress.anyIPv4, 8080);
      setState(() {
        _syncUrl = 'http://$ip:8080/sync-data';
        _statusMessage = 'Server active on $ip:8080. Scan QR code with phone.';
      });
    } catch (e) {
      setState(() {
        _statusMessage = 'Failed to start server: $e';
      });
    }
  }

  @override
  void dispose() {
    _server?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        title: const Text('Computer Sync Hub'),
        backgroundColor: const Color(0xFF000000),
        foregroundColor: Colors.cyanAccent,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _statusMessage,
                style: const TextStyle(color: Colors.white, fontSize: 16),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              if (_syncUrl == null) ...[
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.cyanAccent,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  ),
                  onPressed: _startServer,
                  child: const Text('Generate Sync QR Code', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: QrImageView(
                    data: _syncUrl!,
                    version: QrVersions.auto,
                    size: 200.0,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _syncUrl!,
                  style: const TextStyle(color: Colors.cyanAccent, fontSize: 12),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}