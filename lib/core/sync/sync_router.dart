import 'package:flutter/foundation.dart'; // For kIsWeb and defaultTargetPlatform
import 'package:material_ui/material_ui.dart';
import 'dart:io' show Platform;

// Import your two screens
import '../../../core/sync/qr_code_generator.dart';
import '../../../core/sync/qr_code_scanner.dart';

class SyncRouter extends StatelessWidget {
  const SyncRouter({super.key});

  bool _isDesktop() {
    // If running on web, it can't host a socket server
    if (kIsWeb) return false;
    
    // Check if the platform is Windows, macOS, or Linux
    return Platform.isWindows || Platform.isMacOS || Platform.isLinux;
  }

  @override
  Widget build(BuildContext context) {
    // Automatically switch between generator and scanner based on device
    if (_isDesktop()) {
      return const ComputerSyncServerScreen(); // Shows QR Code Generator
    } else {
      return const PhoneSyncScannerScreen();    // Shows Camera Scanner
    }
  }
}