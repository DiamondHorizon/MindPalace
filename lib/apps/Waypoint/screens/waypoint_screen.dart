import 'package:material_ui/material_ui.dart';
import '../models/player.dart';
import 'game_screen.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class WaypointScreen extends StatefulWidget {
  final VoidCallback? onBackToHome;

  const WaypointScreen({super.key, this.onBackToHome});

  @override
  State<WaypointScreen> createState() => _WaypointScreenState();
}

class _WaypointScreenState extends State<WaypointScreen> {
  int playerCount = 1;
  bool hasSavedGame = false;

  List<TextEditingController> playerControllers = [
    TextEditingController(),
  ];

  @override
  void initState() {
    super.initState();
    loadPlayerNames();
  }

  @override
  void dispose() {
    for (final controller in playerControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> loadPlayerNames() async {
    final prefs = await SharedPreferences.getInstance();

    final playersJson = prefs.getString("players");
    if (playersJson == null) {
      return;
    }

    final decoded = jsonDecode(playersJson);

    final players = (decoded as List)
        .map((json) => Player.fromJson(json))
        .toList();

    setState(() {
      hasSavedGame = true;
      playerCount = players.length;

      playerControllers.clear();

      for (final player in players) {
        playerControllers.add(
          TextEditingController(
            text: player.name,
          ),
        );
      }
    });
  }

  Future<void> clearSavedGame() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.remove("players");
    await prefs.remove("farthestPlateWinner");
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        leading: widget.onBackToHome != null
            ? IconButton(
                icon: const Icon(
                  Icons.arrow_back_ios_new,
                  color: Colors.white,
                  size: 20,
                ),
                onPressed: widget.onBackToHome,
              )
            : null,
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
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                "Players",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 24),

              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF1C1C1E),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.remove_circle_outline,
                        color: Colors.cyanAccent,
                      ),
                      onPressed: () {
                        setState(() {
                          if (playerCount > 1) {
                            playerCount--;

                            playerControllers.last.dispose();
                            playerControllers.removeLast();
                          }
                        });
                      },
                    ),

                    Text(
                      "$playerCount",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    IconButton(
                      icon: const Icon(
                        Icons.add_circle_outline,
                        color: Colors.cyanAccent,
                      ),
                      onPressed: () {
                        setState(() {
                          if (playerCount < 8) {
                            playerCount++;

                            playerControllers.add(
                              TextEditingController(),
                            );
                          }
                        });
                      },
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              if (playerControllers.length >= playerCount)
                ...List.generate(
                  playerCount,
                  (index) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextField(
                      controller: playerControllers[index],
                      style: const TextStyle(
                        color: Colors.white,
                      ),
                      decoration: InputDecoration(
                        labelText: "Player ${index + 1}",
                        labelStyle: TextStyle(
                          color: Colors.grey.shade500,
                        ),
                        filled: true,
                        fillColor: const Color(0xFF1C1C1E),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: Colors.cyanAccent,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              const SizedBox(height: 16),

              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.cyanAccent,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () async {
                  await clearSavedGame();

                  if (!context.mounted) return;

                  List<Player> players = [];

                  for (var controller in playerControllers) {
                    players.add(
                      Player(
                        name: controller.text.trim().isEmpty
                            ? "Player ${players.length + 1}"
                            : controller.text.trim(),
                      ),
                    );
                  }

                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => GameScreen(
                        players: players,
                      ),
                    ),
                  ).then((_) {
                    loadPlayerNames();
                  });
                },
                child: const Text(
                  "New Game",
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),

              if (hasSavedGame) ...[
                const SizedBox(height: 12),

                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1C1C1E),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () {
                    List<Player> players = [];

                    for (var controller in playerControllers) {
                      players.add(
                        Player(
                          name: controller.text,
                        ),
                      );
                    }

                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => GameScreen(
                          players: players,
                        ),
                      ),
                    ).then((_) {
                      loadPlayerNames();
                    });
                  },
                  child: const Text(
                    "Continue Game",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}