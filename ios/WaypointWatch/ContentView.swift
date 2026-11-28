import SwiftUI

struct ContentView: View {
    @ObservedObject var connectivity = WatchConnectivityManager.shared
    
    let games = [
        ("zitchDog", "Zitch Dog"),
        ("slugBug", "Slug Bug"),
        ("roadToilet", "Road Toilet"),
        ("nameThatTune", "Name That Tune")
    ]

    var body: some View {
        NavigationStack {
            List {
                if connectivity.players.isEmpty {
                    Text("Open game on iPhone...")
                        .foregroundColor(.gray)
                } else {
                    ForEach(Array(connectivity.players.enumerated()), id: \.offset) { playerIndex, playerName in
                        Section(header: Text(playerName).foregroundColor(.cyan)) {
                            ForEach(games, id: \.0) { gameKey, gameLabel in
                                HStack {
                                    Text(gameLabel)
                                        .font(.system(size: 14))
                                    Spacer()
                                    
                                    Button("-") {
                                        connectivity.sendScoreUpdate(playerIndex: playerIndex, game: gameKey, action: "decrement")
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(.red)
                                    
                                    Button("+") {
                                        connectivity.sendScoreUpdate(playerIndex: playerIndex, game: gameKey, action: "increment")
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.cyan)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Waypoint")
        }
    }
}