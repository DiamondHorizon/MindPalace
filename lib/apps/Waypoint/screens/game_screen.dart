import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:watch_connectivity/watch_connectivity.dart';

import '../models/player.dart';
import '../widgets/score_counter.dart';

class GameScreen extends StatefulWidget {
  final List<Player> players;

  const GameScreen({
    super.key,
    required this.players,
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  int farthestPlateWinner = -1;
  late final WatchConnectivity _watch;

  @override
  void initState() {
    super.initState();
    loadGame().then((_) {
      syncPlayersToWatch();
    });

    if (!kIsWeb && (Platform.isIOS || Platform.isAndroid)) {
      _watch = WatchConnectivity();
      initWatchListener();
    }
  }

  Future<void> loadGame() async {
    final prefs = await SharedPreferences.getInstance();

    final playersJson = prefs.getString("players");
    if (playersJson == null) return;

    final decoded = jsonDecode(playersJson);

    final loadedPlayers = (decoded as List)
        .map((json) => Player.fromJson(json))
        .toList();

    final winner = prefs.getInt("farthestPlateWinner") ?? -1;

    setState(() {
      widget.players.clear();
      widget.players.addAll(loadedPlayers);
      farthestPlateWinner = winner;
    });

    syncPlayersToWatch();
  }

  Future<void> syncPlayersToWatch() async {
    if (kIsWeb || (!Platform.isIOS && !Platform.isAndroid)) return;

    final playersData = widget.players.asMap().entries.map((entry) {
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

    await _watch.updateApplicationContext({
      'playersData': playersData,
    });
  }

  void initWatchListener() {
    _watch.messageStream.listen((message) {
      if (message.containsKey('playerIndex') && message.containsKey('game')) {
        final int playerIndex = message['playerIndex'];
        final String game = message['game'];
        final String action = message['action'];

        setState(() {
          final player = widget.players[playerIndex];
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
        });
        saveGame();
      } else if (message.containsKey('farthestPlateWinner')) {
        setState(() {
          farthestPlateWinner = message['farthestPlateWinner'];
        });
        saveGame();
      }
    });
  }

  Future<void> saveGame() async {
    final prefs = await SharedPreferences.getInstance();

    final playersJson = jsonEncode(
      widget.players.map((p) => p.toJson()).toList(),
    );

    await prefs.setString("players", playersJson);
    await prefs.setInt("farthestPlateWinner", farthestPlateWinner);
    syncPlayersToWatch();
  }

  int getHighestScore() {
    if (widget.players.isEmpty) return 0;
    return widget.players.asMap().entries.map((e) {
      return e.value.totalScore + (farthestPlateWinner == e.key ? 5 : 0);
    }).reduce((a, b) => a > b ? a : b);
  }

  Widget _buildCounterCard({
    required String label,
    required int value,
    required VoidCallback onIncrement,
    required VoidCallback onDecrement,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Theme(
        data: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.cyanAccent,
            brightness: Brightness.dark,
          ),
          elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.cyanAccent,
              foregroundColor: Colors.black,
            ),
          ),
          iconButtonTheme: IconButtonThemeData(
            style: IconButton.styleFrom(
              backgroundColor: Colors.cyanAccent,
              foregroundColor: Colors.black,
            ),
          ),
        ),
        child: DefaultTextStyle(
          style: const TextStyle(color: Colors.white),
          child: ScoreCounter(
            label: label,
            value: value,
            onIncrement: onIncrement,
            onDecrement: onDecrement,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxScore = getHighestScore();

    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        title: const Text(
          "Waypoint",
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 24,
          ),
        ),
        backgroundColor: const Color(0xFF000000),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: widget.players.length,
        itemBuilder: (context, index) {
          final player = widget.players[index];
          final playerTotal = player.totalScore + (farthestPlateWinner == index ? 5 : 0);
          final showArtist = (maxScore - playerTotal) >= 10;

          return Container(
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: const Color(0xFF111111),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    player.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "Total: $playerTotal",
                    style: const TextStyle(
                      color: Colors.cyanAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildCounterCard(
                    label: "Zitch Dog",
                    value: player.zitchDogScore,
                    onIncrement: () {
                      setState(() { player.zitchDogScore++; });
                      saveGame();
                    },
                    onDecrement: () {
                      setState(() { if (player.zitchDogScore > 0) player.zitchDogScore--; });
                      saveGame();
                    },
                  ),
                  _buildCounterCard(
                    label: "Slug Bug",
                    value: player.slugBugScore,
                    onIncrement: () {
                      setState(() { player.slugBugScore++; });
                      saveGame();
                    },
                    onDecrement: () {
                      setState(() { if (player.slugBugScore > 0) player.slugBugScore--; });
                      saveGame();
                    },
                  ),
                  _buildCounterCard(
                    label: "Road Toilet",
                    value: player.roadToiletScore,
                    onIncrement: () {
                      setState(() { player.roadToiletScore++; });
                      saveGame();
                    },
                    onDecrement: () {
                      setState(() { if (player.roadToiletScore > 0) player.roadToiletScore--; });
                      saveGame();
                    },
                  ),
                  _buildCounterCard(
                    label: "Name That Tune",
                    value: player.nameThatTuneScore,
                    onIncrement: () {
                      setState(() { player.nameThatTuneScore++; });
                      saveGame();
                    },
                    onDecrement: () {
                      setState(() { if (player.nameThatTuneScore > 0) player.nameThatTuneScore--; });
                      saveGame();
                    },
                  ),
                  _buildCounterCard(
                    label: "Trivia",
                    value: player.triviaScore,
                    onIncrement: () {
                      setState(() { player.triviaScore++; });
                      saveGame();
                    },
                    onDecrement: () {
                      setState(() { if (player.triviaScore > 0) player.triviaScore--; });
                      saveGame();
                    },
                  ),
                  if (showArtist)
                    _buildCounterCard(
                      label: "Artist",
                      value: player.artistScore,
                      onIncrement: () {
                        setState(() { player.artistScore++; });
                        saveGame();
                      },
                      onDecrement: () {
                        setState(() { if (player.artistScore > 0) player.artistScore--; });
                        saveGame();
                      },
                    ),
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1C1C1E),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: CheckboxListTile(
                        activeColor: Colors.cyanAccent,
                        checkColor: Colors.black,
                        value: farthestPlateWinner == index,
                        onChanged: (_) {
                          setState(() {
                            farthestPlateWinner = index;
                          });
                          saveGame();
                        },
                        title: const Text(
                          "Farthest License Plate",
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}