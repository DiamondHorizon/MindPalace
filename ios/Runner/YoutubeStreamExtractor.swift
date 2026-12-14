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
        let innertubeUrl = URL(string: "https://www.youtube.com/youtubei/v1/player?key=AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8")!

        let body: [String: Any] = [
            "context": [
                "client": [
                    "clientName": "ANDROID",
                    "clientVersion": "20.10.38",
                    "androidSdkVersion": 34,
                    "hl": "en",
                    "gl": "US"
                ]
            ],
            "videoId": videoId,
            "contentCheckOk": true,
            "racyCheckOk": true
        ]

        var request = URLRequest(url: innertubeUrl)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("com.google.android.youtube/20.10.38", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        } catch {
            completion(nil, "Failed to encode request: \(error)")
            return
        }

        let session = URLSession(configuration: .default)
        let task = session.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(nil, "Network error: \(error.localizedDescription)")
                return
            }

            guard let data = data else {
                completion(nil, "Empty response")
                return
            }

            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                completion(nil, "Failed to parse JSON response")
                return
            }

            if let status = json["playabilityStatus"] as? [String: Any],
            let reason = status["reason"] as? String {
                completion(nil, "YouTube: \(reason)")
                return
            }

            guard let streamingData = json["streamingData"] as? [String: Any] else {
                completion(nil, "No streamingData in response")
                return
            }

            // Check adaptiveFormats first
            if let adaptiveFormats = streamingData["adaptiveFormats"] as? [[String: Any]] {
                var bestUrl: String? = nil
                var bestBitrate = 0

                for format in adaptiveFormats {
                    guard let mimeType = format["mimeType"] as? String,
                        mimeType.hasPrefix("audio/") else { continue }
                    guard let url = format["url"] as? String else { continue }

                    let itag = format["itag"] as? Int ?? 0
                    let bitrate = format["averageBitrate"] as? Int ?? 0

                    if itag == 140 {
                        bestUrl = url
                        break
                    }
                    if bitrate > bestBitrate {
                        bestUrl = url
                        bestBitrate = bitrate
                    }
                }

                if let url = bestUrl {
                    completion(url, nil)
                    return
                }
            }

            // Fallback: formats
            if let formats = streamingData["formats"] as? [[String: Any]] {
                var bestUrl: String? = nil
                var bestBitrate = 0

                for format in formats {
                    guard let mimeType = format["mimeType"] as? String else { continue }
                    guard let url = format["url"] as? String else { continue }

                    let itag = format["itag"] as? Int ?? 0
                    let bitrate = format["averageBitrate"] as? Int ?? 0

                    if itag == 140 {
                        bestUrl = url
                        break
                    }
                    if mimeType.contains("audio") && bitrate > bestBitrate {
                        bestUrl = url
                        bestBitrate = bitrate
                    }
                }

                if let url = bestUrl {
                    completion(url, nil)
                    return
                }
            }

            completion(nil, "No usable audio format found")
        }

        task.resume()
    }
}