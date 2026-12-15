import Flutter
import Foundation

public class YoutubeStreamExtractor: NSObject, FlutterPlugin {
    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(
            name: "com.mindpalace/youtube_extractor",
            binaryMessenger: registrar.messenger()
        )
        let instance = YoutubeStreamExtractor()
        registrar.addMethodCallDelegate(instance, channel: channel)
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard call.method == "extractAudioUrl" else {
            result(FlutterMethodNotImplemented)
            return
        }

        guard let videoId = call.arguments as? String else {
            result(FlutterError(code: "BAD_ARGS", message: "videoId required", details: nil))
            return
        }

        extractAudioUrl(videoId: videoId) { url, error in
            if let url = url {
                result(url)
            } else {
                result(FlutterError(code: "EXTRACTION_FAILED", message: error ?? "Unknown error", details: nil))
            }
        }
    }

    private func extractAudioUrl(videoId: String, completion: @escaping (String?, String?) -> Void) {
        let innertubeUrl = URL(string: "https://www.youtube.com/youtubei/v1/player")!

        // Generate a random visitorData (required since ~2025)
        let visitorData = generateVisitorData()

        let body: [String: Any] = [
            "context": [
                "client": [
                    "clientName": "VISIONOS",
                    "clientVersion": "1.0.0",
                ]
            ],
            "videoId": videoId,
            "contentCheckOk": true,
            "racyCheckOk": true
        ]

        var request = URLRequest(url: innertubeUrl)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("com.google.ios.youtube/19.29.2 (iPhone16,2; U; CPU iOS 17_4 like Mac OS X)",
                        forHTTPHeaderField: "User-Agent")
        // REQUIRED: visitorData cookie
        request.setValue("VISITOR_DATA=\(visitorData); ", forHTTPHeaderField: "Cookie")
        request.timeoutInterval = 15

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        } catch {
            completion(nil, "Failed to encode request: \(error)")
            return
        }

        URLSession(configuration: .default).dataTask(with: request) { data, _, error in
            if let error = error {
                completion(nil, "Network error: \(error.localizedDescription)")
                return
            }
            guard let data = data,
                let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else {
                completion(nil, "Failed to parse response")
                return
            }

            if let status = json["playabilityStatus"] as? [String: Any],
            let reason = status["reason"] as? String {
                completion(nil, "YouTube: \(reason)")
                return
            }

            guard let streamingData = json["streamingData"] as? [String: Any] else {
                completion(nil, "No streamingData")
                return
            }

            // ✅ PRIMARY: use the HLS manifest (no IP-binding, no range limit)
            if let hlsUrl = streamingData["hlsManifestUrl"] as? String {
                completion(hlsUrl, nil)
                return
            }

            // Fallback: direct audio (itag 140) — works for short clips but
            // will 403 past ~10MB on longer tracks
            if let adaptiveFormats = streamingData["adaptiveFormats"] as? [[String: Any]] {
                for format in adaptiveFormats {
                    if (format["mimeType"] as? String)?.hasPrefix("audio/") == true,
                    let url = format["url"] as? String {
                        completion(url, nil)
                        return
                    }
                }
            }

            completion(nil, "No hlsManifestUrl or audio format found")
        }.resume()
    }

    /// Generate a valid-enough visitorData token (random protobuf-like string)
    private func generateVisitorData() -> String {
        let chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
        return String((0..<11).map { _ in chars.randomElement()! })
    }
}