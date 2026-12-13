import 'package:material_ui/material_ui.dart';

import '../models/player.dart';
import '../services/waypoint_watch_service.dart';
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
  final WaypointWatchService _watchService = WaypointWatchService.instance;

  @override
  void initState() {
    super.initState();
    _watchService.addListener(_onServiceUpdated);
    _initScreen();
  }

  Future<void> _initScreen() async {
    await _watchService.ensureInitialized();
    if (_watchService.players.isEmpty && widget.players.isNotEmpty) {
      await _watchService.setActiveGame(widget.players, winner: -1);
    }
    if (mounted) {
      setState(() {});
    }
  }

  void _onServiceUpdated() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _watchService.removeListener(_onServiceUpdated);
    super.dispose();
  }

  int getHighestScore() {
    final players = _watchService.players;
    final winner = _watchService.farthestPlateWinner;
    if (players.isEmpty) return 0;
    return players.asMap().entries.map((e) {
      return e.value.totalScore + (winner == e.key ? 5 : 0);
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
    final players = _watchService.players;
    final farthestPlateWinner = _watchService.farthestPlateWinner;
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
        itemCount: players.length,
        itemBuilder: (context, index) {
          final player = players[index];
          final playerTotal =
              player.totalScore + (farthestPlateWinner == index ? 5 : 0);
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
                    onIncrement: () async {
                      player.zitchDogScore++;
                      await _watchService.saveAndSync();
                    },
                    onDecrement: () async {
                      if (player.zitchDogScore > 0) player.zitchDogScore--;
                      await _watchService.saveAndSync();
                    },
                  ),
                  _buildCounterCard(
                    label: "Slug Bug",
                    value: player.slugBugScore,
                    onIncrement: () async {
                      player.slugBugScore++;
                      await _watchService.saveAndSync();
                    },
                    onDecrement: () async {
                      if (player.slugBugScore > 0) player.slugBugScore--;
                      await _watchService.saveAndSync();
                    },
                  ),
                  _buildCounterCard(
                    label: "Road Toilet",
                    value: player.roadToiletScore,
                    onIncrement: () async {
                      player.roadToiletScore++;
                      await _watchService.saveAndSync();
                    },
                    onDecrement: () async {
                      if (player.roadToiletScore > 0) player.roadToiletScore--;
                      await _watchService.saveAndSync();
                    },
                  ),
                  _buildCounterCard(
                    label: "Name That Tune",
                    value: player.nameThatTuneScore,
                    onIncrement: () async {
                      player.nameThatTuneScore++;
                      await _watchService.saveAndSync();
                    },
                    onDecrement: () async {
                      if (player.nameThatTuneScore > 0) {
                        player.nameThatTuneScore--;
                      }
                      await _watchService.saveAndSync();
                    },
                  ),
                  if (showArtist)
                    _buildCounterCard(
                      label: "Artist",
                      value: player.artistScore,
                      onIncrement: () async {
                        player.artistScore++;
                        await _watchService.saveAndSync();
                      },
                      onDecrement: () async {
                        if (player.artistScore > 0) player.artistScore--;
                        await _watchService.saveAndSync();
                      },
                    ),
                  _buildCounterCard(
                    label: "Trivia",
                    value: player.triviaScore,
                    onIncrement: () async {
                      player.triviaScore++;
                      await _watchService.saveAndSync();
                    },
                    onDecrement: () async {
                      if (player.triviaScore > 0) player.triviaScore--;
                      await _watchService.saveAndSync();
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
                        onChanged: (_) async {
                          _watchService.farthestPlateWinner = index;
                          await _watchService.saveAndSync();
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