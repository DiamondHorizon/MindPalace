import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart' as shelf_router;
import '../database/db_service.dart';

class ComputerSyncServerScreen extends StatefulWidget {
  const ComputerSyncServerScreen({super.key});

  @override
  State<ComputerSyncServerScreen> createState() => _ComputerSyncServerScreenState();
}

class _ComputerSyncServerScreenState extends State<ComputerSyncServerScreen> {
  HttpServer? _server;
  String? _syncUrl;
  String _statusMessage = 'Ready to start sync server';

  // Robust method to get computer's local network IP (works on Windows, Mac, Linux)
  Future<String> _getLocalIpAddress() async {
    try {
      for (var interface in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
        for (var addr in interface.addresses) {
          // Filter out loopback (127.0.0.1) and find the local network IP (e.g., 192.168.x.x or 10.x.x.x)
          if (!addr.isLoopback && (addr.address.startsWith('192.') || addr.address.startsWith('10.') || addr.address.startsWith('172.'))) {
            return addr.address;
          }
        }
      }
    } catch (_) {}
    return '127.0.0.1'; // Ultimate fallback
  }

  Future<void> _startServer() async {
    setState(() {
      _statusMessage = 'Starting server...';
    });

    // 1. Get real computer IP
    String ip = await _getLocalIpAddress();

    // 2. Setup router endpoints
    final router = shelf_router.Router();

    // Endpoint where phone sends its notes and receives computer's notes
    router.post('/sync-data', (shelf.Request request) async {
      try {
        final payload = await request.readAsString();
        final phoneData = jsonDecode(payload);
        final phoneNotes = phoneData['notes'] as List? ?? [];

        // MERGE LOGIC: Save incoming phone notes into computer's Hive box
        final notesBox = CoreDatabase.getNotesBox();
        for (var note in phoneNotes) {
          // Add or update based on your note structure
          notesBox.add({
            'title': note['title'] ?? 'Synced Note',
            'content': note['content'] ?? '',
            'tags': note['tags'] ?? [],
            'updatedAt': note['updatedAt'] ?? DateTime.now().toIso8601String(),
          });
        }

        setState(() {
          _statusMessage = 'Synced! Received ${phoneNotes.length} notes from phone.';
        });

        // Gather all current computer notes to send back to the phone
        final computerNotesList = [];
        for (var key in notesBox.keys) {
          final note = notesBox.get(key) as Map;
          computerNotesList.add({
            'title': note['title'],
            'content': note['content'],
            'tags': note['tags'],
            'updatedAt': note['updatedAt'],
          });
        }

        final computerPayload = {'notes': computerNotesList};

        return shelf.Response.ok(
          jsonEncode(computerPayload),
          headers: {'Content-Type': 'application/json'},
        );
      } catch (e) {
        return shelf.Response.internalServerError(body: 'Sync error: $e');
      }
    });

    try {
      // 3. Bind server to port 8080
      _server = await shelf_io.serve(router.call, ip, 8080);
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