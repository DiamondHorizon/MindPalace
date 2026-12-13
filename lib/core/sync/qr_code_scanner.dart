import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:http/http.dart' as http;
import '../../../core/database/db_service.dart';

class PhoneSyncScannerScreen extends StatefulWidget {
  const PhoneSyncScannerScreen({super.key});

  @override
  State<PhoneSyncScannerScreen> createState() => _PhoneSyncScannerScreenState();
}

class _PhoneSyncScannerScreenState extends State<PhoneSyncScannerScreen> {
  late final MobileScannerController _scannerController;
  bool _isScanning = true;
  String _statusMessage = 'Scan the QR code displayed on your computer';

  @override
  void initState() {
    super.initState();
    _scannerController = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      facing: CameraFacing.back,
    );
  }

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  Future<void> _syncWithComputer(String url) async {
    if (!_isScanning) return;
    setState(() {
      _isScanning = false;
      _statusMessage = 'Connecting to computer...';
    });
    
    await _scannerController.stop();

    try {
      final notesBox = CoreDatabase.getNotesBox();
      final playlistsBox = CoreDatabase.getPlaylistsBox();

      // Gather local notes
      final localNotesList = [];
      for (var key in notesBox.keys) {
        final note = notesBox.get(key) as Map;
        localNotesList.add({
          'id': note['id'] ?? key.toString(),
          'title': note['title'],
          'content': note['content'],
          'tags': note['tags'],
          'updatedAt': note['updatedAt'],
        });
      }

      // Gather local playlists
      final localPlaylistsList = [];
      for (var key in playlistsBox.keys) {
        final p = playlistsBox.get(key) as Map;
        localPlaylistsList.add({
          'id': p['id'] ?? key.toString(),
          'title': p['title'],
          'tracks': p['tracks'],
          'youtubeUrl': p['youtubeUrl'],
          'updatedAt': p['updatedAt'],
        });
      }

      final phonePayload = {
        'notes': localNotesList,
        'playlists': localPlaylistsList,
      };

      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(phonePayload),
      );

      if (response.statusCode == 200) {
        final computerData = jsonDecode(response.body);
        final computerNotes = computerData['notes'] as List? ?? [];
        final computerPlaylists = computerData['playlists'] as List? ?? [];

        // 1. Smart Merge Notes on Phone
        for (var incoming in computerNotes) {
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

        // 2. Smart Merge Playlists on Phone
        for (var incoming in computerPlaylists) {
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
          _statusMessage = 'Sync Successful!\nMerged ${computerNotes.length} notes & ${computerPlaylists.length} playlists.';
        });
      } else {
        setState(() {
          _statusMessage = 'Sync failed (Code: ${response.statusCode})';
          _isScanning = true;
        });
        _scannerController.start();
      }
    } catch (e) {
      setState(() {
        _statusMessage = 'Sync error: $e';
        _isScanning = true;
      });
      _scannerController.start();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        title: const Text('Scan to Sync'),
        backgroundColor: const Color(0xFF000000),
        foregroundColor: Colors.cyanAccent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: Text(
              _statusMessage,
              style: const TextStyle(color: Colors.white, fontSize: 16),
              textAlign: TextAlign.center,
            ),
          ),
          Expanded(
            child: _isScanning
                ? ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                    child: MobileScanner(
                      controller: _scannerController,
                      onDetect: (capture) {
                        final List<Barcode> barcodes = capture.barcodes;
                        for (final barcode in barcodes) {
                          final rawValue = barcode.rawValue;
                          if (rawValue != null && rawValue.startsWith('http')) {
                            _syncWithComputer(rawValue);
                            break;
                          }
                        }
                      },
                    ),
                  )
                : const Center(
                    child: Icon(
                      Icons.check_circle,
                      color: Colors.cyanAccent,
                      size: 80,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}