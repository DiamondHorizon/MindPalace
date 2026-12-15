import Flutter
import Foundation

public class YoutubeStreamExtractor: NSObject, FlutterPlugin {
    static let channelName = "com.mindpalace/youtube_extractor"
    private static var cachedVisitorData: String?

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(
            name: channelName,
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
        extractAudioUrl(videoId: videoId, completion: result)
    }

    // ─── Fetch a REAL visitorData from YouTube's visitor_id endpoint ───

    private func fetchVisitorData(completion: @escaping (String?) -> Void) {
        if let cached = Self.cachedVisitorData {
            completion(cached)
            return
        }
        let url = URL(string: "https://www.youtube.com/youtubei/v1/visitor_id?prettyPrint=false")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Safari", forHTTPHeaderField: "User-Agent")
        request.httpBody = "{}".data(using: .utf8)

        URLSession(configuration: .default).dataTask(with: request) { data, response, error in
            if let error = error {
                print("[YT] visitor_id fetch failed: \(error.localizedDescription)")
                completion(nil)
                return
            }
            if let http = response as? HTTPURLResponse {
                print("[YT] visitor_id HTTP status: \(http.statusCode)")
            }
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let visitorData = json["visitorData"] as? String else {
                print("[YT] visitor_id: no visitorData in response")
                completion(nil)
                return
            }
            print("[YT] visitorData: \(visitorData.prefix(8))... (len \(visitorData.count))")
            Self.cachedVisitorData = visitorData
            completion(visitorData)
        }.resume()
    }

    // ─── The actual InnerTube player call ───

    private func extractAudioUrl(videoId: String, completion: @escaping FlutterResult) {
        fetchVisitorData { visitorData in
            guard let visitorData = visitorData else {
                completion(FlutterError(code: "NO_VISITOR_DATA",
                    message: "Could not fetch visitorData", details: nil))
                return
            }

            let body: [String: Any] = [
                "context": [
                    "client": [
                        "clientName": "VISIONOS",
                        "clientVersion": "1.02",
                        "deviceMake": "Apple",
                        "deviceModel": "RealityDevice17,1",
                        "osName": "visionOS",
                        "osVersion": "26.5.23O471",
                        "visitorData": visitorData,
                    ]
                ],
                "videoId": videoId,
                "contentCheckOk": true,
                "racyCheckOk": true
            ]

            let innertubeUrl = URL(string: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false")!
            var request = URLRequest(url: innertubeUrl)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
                             forHTTPHeaderField: "User-Agent")
            request.setValue("101", forHTTPHeaderField: "X-YouTube-Client-Name")
            request.setValue("1.02", forHTTPHeaderField: "X-YouTube-Client-Version")
            request.setValue(visitorData, forHTTPHeaderField: "X-Goog-Visitor-Id")
            request.timeoutInterval = 15

            do {
                request.httpBody = try JSONSerialization.data(withJSONObject: body)
            } catch {
                completion(FlutterError(code: "ENCODE_ERROR", message: error.localizedDescription, details: nil))
                return
            }

            URLSession(configuration: .default).dataTask(with: request) { data, response, error in
                if let error = error {
                    print("[YT] player request network error: \(error.localizedDescription)")
                    completion(FlutterError(code: "NETWORK", message: error.localizedDescription, details: nil))
                    return
                }

                if let http = response as? HTTPURLResponse {
                    print("[YT] player HTTP status: \(http.statusCode), body size: \(data?.count ?? 0)")
                }

                guard let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                else {
                    print("[YT] player: failed to parse JSON response")
                    completion(FlutterError(code: "PARSE", message: "Failed to parse response", details: nil))
                    return
                }

                print("[YT] Top-level keys: \(json.keys.sorted())")

                // Check playability
                if let status = json["playabilityStatus"] as? [String: Any] {
                    let statusCode = status["status"] as? String ?? "UNKNOWN"
                    print("[YT] playabilityStatus: \(statusCode)")
                    if statusCode != "OK" {
                        let reason = status["reason"] as? String ?? statusCode
                        print("[YT] playability reason: \(reason)")
                        completion(FlutterError(code: "PLAYABILITY", message: reason, details: nil))
                        return
                    }
                } else {
                    print("[YT] No playabilityStatus key in response")
                }

                guard let streamingData = json["streamingData"] as? [String: Any] else {
                    print("[YT] No streamingData key in response")
                    completion(FlutterError(code: "NO_STREAMING_DATA", message: "No streamingData", details: nil))
                    return
                }

                // PRIMARY: HLS manifest (no IP-binding, no range limit)
                if let hlsUrl = streamingData["hlsManifestUrl"] as? String {
                    print("[YT] Using hlsManifestUrl: \(hlsUrl.prefix(60))...")
                    completion(hlsUrl)
                    return
                } else {
                    print("[YT] No hlsManifestUrl, falling back to adaptiveFormats")
                }

                // Fallback: direct audio (itag 140 AAC)
                if let adaptiveFormats = streamingData["adaptiveFormats"] as? [[String: Any]] {
                    let audioFormats = adaptiveFormats.filter {
                        ($0["mimeType"] as? String)?.hasPrefix("audio/") == true
                    }
                    print("[YT] Found \(audioFormats.count) audio adaptiveFormats")
                    for format in audioFormats {
                        if let url = format["url"] as? String {
                            print("[YT] Using adaptiveFormat itag \(format["itag"] ?? "?"): \(url.prefix(60))...")
                            completion(url)
                            return
                        }
                    }
                } else {
                    print("[YT] No adaptiveFormats key")
                }

                completion(FlutterError(code: "NO_FORMAT", message: "No audio format found", details: nil))
            }.resume()
        }
    }
}