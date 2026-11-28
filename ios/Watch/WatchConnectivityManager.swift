import Foundation
import WatchConnectivity

class WatchConnectivityManager: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = WatchConnectivityManager()
    
    @Published var players: [String] = []
    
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
    
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        DispatchQueue.main.async {
            if let contextPlayers = session.receivedApplicationContext["players"] as? [String] {
                self.players = contextPlayers
            }
        }
    }
    
    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String : Any]) {
        if let contextPlayers = applicationContext["players"] as? [String] {
            DispatchQueue.main.async {
                self.players = contextPlayers
            }
        }
    }
    
    #if os(watchOS)
    func session(_ session: WCSession, didReceiveMessage message: [String : Any]) {
        if let contextPlayers = message["players"] as? [String] {
            DispatchQueue.main.async {
                self.players = contextPlayers
            }
        }
    }
    #endif
}