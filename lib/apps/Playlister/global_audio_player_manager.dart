import 'widgets/youtube_player_proxy_controller.dart';

class GlobalAudioPlayerManager {
  static final GlobalAudioPlayerManager _instance = GlobalAudioPlayerManager._internal();
  factory GlobalAudioPlayerManager() => _instance;
  GlobalAudioPlayerManager._internal();

  final YoutubePlayerProxyController controller = YoutubePlayerProxyController();
  
  String? currentVideoId;
  String? currentSongTitle;
  String? currentArtistName;
  String? currentThumbnailUrl;
  List<dynamic> currentPlaylistTracks = [];
  dynamic currentPlaylistKey;
}