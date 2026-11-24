import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:http/http.dart' as http;
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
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
    
    // Stop camera preview safely during sync
    await _scannerController.stop();

    try {
      final notesBox = CoreDatabase.getNotesBox();
      final localNotesList = [];
      for (var key in notesBox.keys) {
        final note = notesBox.get(key) as Map;
        localNotesList.add({
          'title': note['title'],
          'content': note['content'],
          'tags': note['tags'],
          'updatedAt': note['updatedAt'],
        });
      }

      final phonePayload = {'notes': localNotesList};

      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(phonePayload),
      );

      if (response.statusCode == 200) {
        final computerData = jsonDecode(response.body);
        final computerNotes = computerData['notes'] as List? ?? [];

        for (var note in computerNotes) {
          notesBox.add({
            'title': note['title'] ?? 'Synced Note',
            'content': note['content'] ?? '',
            'tags': note['tags'] ?? [],
            'updatedAt': note['updatedAt'] ?? DateTime.now().toIso8601String(),
          });
        }

        setState(() {
          _statusMessage = 'Sync Successful!\nMerged ${computerNotes.length} items.';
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