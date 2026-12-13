import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:watch_connectivity/watch_connectivity.dart';

import '../models/player.dart';

class WaypointWatchService extends ChangeNotifier {
  static final WaypointWatchService instance = WaypointWatchService._internal();
  WaypointWatchService._internal();

  WatchConnectivity? _watch;
  StreamSubscription<Map<String, dynamic>>? _subscription;
  bool _initialized = false;

  List<Player> players = [];
  int farthestPlateWinner = -1;

  Future<void> ensureInitialized() async {
    if (_initialized) return;
    _initialized = true;

    await loadFromPrefs();

    if (!kIsWeb && (Platform.isIOS || Platform.isAndroid)) {
      _watch = WatchConnectivity();
      _subscription = _watch!.messageStream.listen(_handleWatchMessage);
      await syncPlayersToWatch();
    }
  }

  Future<void> loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final playersJson = prefs.getString('players');
    final winner = prefs.getInt('farthestPlateWinner') ?? -1;

    if (playersJson != null) {
      final decoded = jsonDecode(playersJson) as List;
      players = decoded
          .map((json) => Player.fromJson(Map<String, dynamic>.from(json)))
          .toList();
    } else {
      players = [];
    }
    farthestPlateWinner = winner;
    notifyListeners();
  }

  Future<void> setActiveGame(List<Player> newPlayers, {int winner = -1}) async {
    players = newPlayers;
    farthestPlateWinner = winner;
    await saveAndSync();
  }

  Future<void> clearSavedGame() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('players');
    await prefs.remove('farthestPlateWinner');
    players = [];
    farthestPlateWinner = -1;
    notifyListeners();
    await syncPlayersToWatch();
  }

  Future<void> _handleWatchMessage(Map<String, dynamic> message) async {
    if (players.isEmpty) {
      await loadFromPrefs();
    }

    if (message.containsKey('playerIndex') && message.containsKey('game')) {
      final int? playerIndex = message['playerIndex'] as int?;
      final String? game = message['game'] as String?;
      final String action = message['action'] as String? ?? 'increment';

      if (playerIndex == null ||
          game == null ||
          playerIndex < 0 ||
          playerIndex >= players.length) {
        return;
      }

      final player = players[playerIndex];
      final delta = action == 'increment' ? 1 : -1;

      if (game == 'zitchDog') {
        player.zitchDogScore = (player.zitchDogScore + delta).clamp(0, 999);
      } else if (game == 'slugBug') {
        player.slugBugScore = (player.slugBugScore + delta).clamp(0, 999);
      } else if (game == 'roadToilet') {
        player.roadToiletScore = (player.roadToiletScore + delta).clamp(0, 999);
      } else if (game == 'nameThatTune') {
        player.nameThatTuneScore = (player.nameThatTuneScore + delta).clamp(0, 999);
      } else if (game == 'artist') {
        player.artistScore = (player.artistScore + delta).clamp(0, 999);
      } else if (game == 'trivia') {
        player.triviaScore = (player.triviaScore + delta).clamp(0, 999);
      }

      await saveAndSync();
    } else if (message.containsKey('farthestPlateWinner')) {
      final int? winner = message['farthestPlateWinner'] as int?;
      if (winner != null) {
        farthestPlateWinner = winner;
        await saveAndSync();
      }
    }
  }

  Future<void> saveAndSync() async {
    final prefs = await SharedPreferences.getInstance();
    final playersJson = jsonEncode(players.map((p) => p.toJson()).toList());
    await prefs.setString('players', playersJson);
    await prefs.setInt('farthestPlateWinner', farthestPlateWinner);
    notifyListeners();
    await syncPlayersToWatch();
  }

  Future<void> syncPlayersToWatch() async {
    final watch = _watch;
    if (watch == null || kIsWeb || (!Platform.isIOS && !Platform.isAndroid)) return;

    final playersData = players.asMap().entries.map((entry) {
      final index = entry.key;
      final p = entry.value;
      return {
        'name': p.name,
        'zitchDogScore': p.zitchDogScore,
        'slugBugScore': p.slugBugScore,
        'roadToiletScore': p.roadToiletScore,
        'nameThatTuneScore': p.nameThatTuneScore,
        'artistScore': p.artistScore,
        'triviaScore': p.triviaScore,
        'isFarthestPlate': farthestPlateWinner == index,
      };
    }).toList();

    try {
      await watch.updateApplicationContext({
        'playersData': playersData,
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}