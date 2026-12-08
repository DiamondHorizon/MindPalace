import SwiftUI

struct ContentView: View {
    @ObservedObject var connectivity = WatchConnectivityManager.shared

    var maxScore: Int {
        connectivity.players.map { $0.totalScore }.max() ?? 0
    }

    var body: some View {
        Group {
            if connectivity.players.isEmpty {
                VStack {
                    ProgressView()
                    Text("Open game on iPhone...")
                        .font(.footnote)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)
                }
            } else {
                TabView {
                    ForEach(Array(connectivity.players.enumerated()), id: \.offset) { playerIndex, player in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 10) {
                                // Player Header & Total Score
                                Text(player.name)
                                    .font(.headline)
                                    .foregroundColor(.white)
                                Text("Total: \(player.totalScore)")
                                    .font(.subheadline)
                                    .foregroundColor(.cyan)

                                Divider()

                                // Zitch Dog
                                CounterRow(title: "Zitch Dog", score: player.zitchDogScore) { action in
                                    connectivity.sendScoreUpdate(playerIndex: playerIndex, game: "zitchDog", action: action)
                                }

                                // Slug Bug
                                CounterRow(title: "Slug Bug", score: player.slugBugScore) { action in
                                    connectivity.sendScoreUpdate(playerIndex: playerIndex, game: "slugBug", action: action)
                                }

                                // Road Toilet
                                CounterRow(title: "Road Toilet", score: player.roadToiletScore) { action in
                                    connectivity.sendScoreUpdate(playerIndex: playerIndex, game: "roadToilet", action: action)
                                }

                                // Name That Tune
                                CounterRow(title: "Name That Tune", score: player.nameThatTuneScore) { action in
                                    connectivity.sendScoreUpdate(playerIndex: playerIndex, game: "nameThatTune", action: action)
                                }

                                // Trivia
                                CounterRow(title: "Trivia", score: player.triviaScore) { action in
                                    connectivity.sendScoreUpdate(playerIndex: playerIndex, game: "trivia", action: action)
                                }

                                // Artist (Only shown if 10 or more points behind the lead)
                                if (maxScore - player.totalScore) >= 10 {
                                    CounterRow(title: "Artist", score: player.artistScore) { action in
                                        connectivity.sendScoreUpdate(playerIndex: playerIndex, game: "artist", action: action)
                                    }
                                }

                                // Farthest License Plate Toggle
                                Toggle(isOn: Binding(
                                    get: { player.isFarthestPlate },
                                    set: { _ in connectivity.sendFarthestPlateUpdate(playerIndex: playerIndex) }
                                )) {
                                    Text("Farthest Plate")
                                        .font(.system(size: 13))
                                }
                                .tint(.cyan)
                                .padding(.top, 4)
                            }
                            .padding(.horizontal, 4)
                        }
                    }
                }
                .tabViewStyle(.page)
            }
        }
    }
}

struct CounterRow: View {
    let title: String
    let score: Int
    let onAction: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(title): \(score)")
                .font(.system(size: 14, weight: .medium))
            HStack(spacing: 8) {
                Button("-") {
                    onAction("decrement")
                }
                .buttonStyle(.bordered)
                .tint(.red)
                
                Button("+") {
                    onAction("increment")
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
            }
        }
        .padding(.vertical, 4)
    }
}