import 'package:flutter/services.dart';

class IosStreamExtractor {
  static const _channel = MethodChannel('com.mindpalace/youtube_extractor');

  Future<String?> extractAudioUrl(String videoId) async {
    try {
      final result = await _channel.invokeMethod<String>('extractAudioUrl', videoId);
      return result;
    } on PlatformException catch (e) {
      throw Exception('iOS extraction failed: ${e.message}');
    }
  }
}