import 'dart:io';

import 'package:flutter/widgets.dart';

import 'youtube_player_controller.dart';
import 'youtube_audio_player_view_ios.dart';
import 'youtube_audio_player_view_windows.dart';

class YoutubeAudioPlayerView extends StatelessWidget {
  final String videoId;
  final YoutubePlayerController controller;

  const YoutubeAudioPlayerView({
    super.key,
    required this.videoId,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    if (Platform.isWindows) {
      return YoutubeAudioPlayerViewWindows(
        videoId: videoId,
        controller: controller,
      );
    }

    return YoutubeAudioPlayerViewIOS(
      videoId: videoId,
      controller: controller,
    );
  }
}