import Foundation
import WatchConnectivity

struct PlayerModel: Identifiable {
    let id = UUID()
    let name: String
    var zitchDogScore: Int
    var slugBugScore: Int
    var roadToiletScore: Int
    var nameThatTuneScore: Int
    var artistScore: Int
    var triviaScore: Int
    var isFarthestPlate: Bool
    
    var totalScore: Int {
        zitchDogScore + (slugBugScore * 2) + (roadToiletScore * 10) + nameThatTuneScore + artistScore + triviaScore + (isFarthestPlate ? 5 : 0)
    }
}

class WatchConnectivityManager: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = WatchConnectivityManager()
    
    @Published var players: [PlayerModel] = []
    
    override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }
    
    func sendScoreUpdate(playerIndex: Int, game: String, action: String) {
        let message: [String: Any] = [
            "playerIndex": playerIndex,
            "game": game,
            "action": action
        ]
        
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(message, replyHandler: nil) { error in
                print("Error sending message to phone: \(error.localizedDescription)")
            }
        }
    }
    
    func sendFarthestPlateUpdate(playerIndex: Int) {
        let message: [String: Any] = [
            "farthestPlateWinner": playerIndex
        ]
        
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(message, replyHandler: nil) { error in
                print("Error sending plate update: \(error.localizedDescription)")
            }
        }
    }
    
    private func parsePlayers(_ context: [String: Any]) {
        if let rawPlayers = context["playersData"] as? [[String: Any]] {
            var parsed: [PlayerModel] = []
            for p in rawPlayers {
                parsed.append(PlayerModel(
                    name: p["name"] as? String ?? "Player",
                    zitchDogScore: p["zitchDogScore"] as? Int ?? 0,
                    slugBugScore: p["slugBugScore"] as? Int ?? 0,
                    roadToiletScore: p["roadToiletScore"] as? Int ?? 0,
                    nameThatTuneScore: p["nameThatTuneScore"] as? Int ?? 0,
                    artistScore: p["artistScore"] as? Int ?? 0,
                    triviaScore: p["triviaScore"] as? Int ?? 0,
                    isFarthestPlate: p["isFarthestPlate"] as? Bool ?? false
                ))
            }
            DispatchQueue.main.async {
                self.players = parsed
            }
        }
    }
    
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        parsePlayers(session.receivedApplicationContext)
    }
    
    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String : Any]) {
        parsePlayers(applicationContext)
    }
    
    #if os(watchOS)
    func session(_ session: WCSession, didReceiveMessage message: [String : Any]) {
        parsePlayers(session.receivedApplicationContext)
    }
    #endif
}