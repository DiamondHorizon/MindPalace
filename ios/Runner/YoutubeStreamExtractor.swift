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
        // Step 1: Get the player response from YouTube's innertube API
        let innertubeUrl = URL(string: "https://www.youtube.com/youtubei/v1/player?key=AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8")!

        let body: [String: Any] = [
            "context": [
                "client": [
                    "clientName": "ANDROID",
                    "clientVersion": "19.09.37",
                    "androidSdkVersion": 30,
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
        request.setValue("com.google.android.youtube/19.09.37", forHTTPHeaderField: "User-Agent")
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

            // Step 2: Parse the JSON response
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

            // Step 3: Find the best audio-only format (itag 140 = M4A 128kbps)
            if let formats = streamingData["formats"] as? [[String: Any]] {
                var bestUrl: String? = nil
                var bestBitrate = 0

                for format in formats {
                    // Only audio-only formats (no video)
                    guard format["videoEncoding"] == nil || format["videoEncoding"] as? String == "" else {
                        continue
                    }
                    guard let mimeType = format["mimeType"] as? String,
                          mimeType.hasPrefix("audio/") else {
                        continue
                    }
                    guard let url = format["url"] as? String else {
                        continue
                    }

                    // Prefer itag 140 (M4A)
                    let itag = format["itag"] as? Int ?? 0
                    let bitrate = format["averageBitrate"] as? Int ?? 0

                    if itag == 140 {
                        bestUrl = url
                        bestBitrate = bitrate
                        break
                    }

                    if bitrate > bestBitrate {
                        bestUrl = url
                        bestBitrate = bitrate
                    }
                }

                if let url = bestUrl {
                    completion(url, nil)
                } else {
                    completion(nil, "No audio-only format found")
                }
                return
            }

            // Fallback: adaptiveFormats
            if let adaptiveFormats = streamingData["adaptiveFormats"] as? [[String: Any]] {
                var bestUrl: String? = nil
                var bestBitrate = 0

                for format in adaptiveFormats {
                    guard let mimeType = format["mimeType"] as? String,
                          mimeType.hasPrefix("audio/") else {
                        continue
                    }
                    guard let url = format["url"] as? String else {
                        continue
                    }

                    let itag = format["itag"] as? Int ?? 0
                    let bitrate = format["averageBitrate"] as? Int ?? 0

                    if itag == 140 {
                        bestUrl = url
                        bestBitrate = bitrate
                        break
                    }

                    if bitrate > bestBitrate {
                        bestUrl = url
                        bestBitrate = bitrate
                    }
                }

                if let url = bestUrl {
                    completion(url, nil)
                } else {
                    completion(nil, "No audio format in adaptiveFormats")
                }
                return
            }

            completion(nil, "No formats array in streamingData")
        }

        task.resume()
    }
}