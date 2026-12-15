import Flutter
import Foundation

public class YoutubeStreamExtractor: NSObject, FlutterPlugin {
    static let channelName = "com.mindpalace/youtube_extractor"
    static let logChannelName = "com.mindpalace/youtube_log"
    private static var cachedVisitorData: String?
    private var logChannel: FlutterMethodChannel?

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(
            name: channelName,
            binaryMessenger: registrar.messenger()
        )
        let instance = YoutubeStreamExtractor()
        // Store a log channel for sending messages back to Dart
        instance.logChannel = FlutterMethodChannel(
            name: logChannelName,
            binaryMessenger: registrar.messenger()
        )
        registrar.addMethodCallDelegate(instance, channel: channel)
    }

    /// Send a log line to Dart's DebugLog
    private func log(_ message: String) {
        logChannel?.invokeMethod("log", arguments: message)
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

    private func fetchVisitorData(completion: @escaping (String?) -> Void) {
        if let cached = Self.cachedVisitorData {
            completion(cached)
            return
        }
        // Try the visitor_id endpoint first
        let url = URL(string: "https://www.youtube.com/youtubei/v1/visitor_id?prettyPrint=false")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Safari", forHTTPHeaderField: "User-Agent")
        request.httpBody = "{}".data(using: .utf8)

        URLSession(configuration: .default).dataTask(with: request) { data, response, error in
            if let error = error {
                self.log("[YT] visitor_id fetch failed: \(error.localizedDescription)")
                // Fallback: scrape from home page
                self.fetchVisitorDataFromHomePage(completion: completion)
                return
            }
            if let http = response as? HTTPURLResponse {
                self.log("[YT] visitor_id HTTP status: \(http.statusCode)")
            }
            if let data = data,
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let visitorData = json["visitorData"] as? String,
            !visitorData.isEmpty {
                self.log("[YT] visitorData (endpoint): \(visitorData.prefix(8))... (len \(visitorData.count))")
                Self.cachedVisitorData = visitorData
                completion(visitorData)
                return
            }
            // Endpoint returned nothing useful — fallback
            self.log("[YT] visitor_id: no visitorData in response, trying home page")
            self.fetchVisitorDataFromHomePage(completion: completion)
        }.resume()
    }

    private func fetchVisitorDataFromHomePage(completion: @escaping (String?) -> Void) {
        let url = URL(string: "https://www.youtube.com/")!
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
                            forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        URLSession(configuration: .default).dataTask(with: request) { data, response, error in
            if let error = error {
                self.log("[YT] home page fetch failed: \(error.localizedDescription)")
                completion(nil)
                return
            }
            if let http = response as? HTTPURLResponse {
                self.log("[YT] home page HTTP status: \(http.statusCode)")
            }
            guard let data = data,
                let html = String(data: data, encoding: .utf8) else {
                self.log("[YT] home page: failed to decode HTML")
                completion(nil)
                return
            }

            // Look for VISITOR_DATA in ytcfg: var ytcfg = { ... "VISITOR_DATA" : "Cg..." }
            // Pattern: "VISITOR_DATA" : "Cg..."  or  "visitorData":"Cg..."
            if let match = html.firstMatch(of: #""VISITOR_DATA"\s*:\s*"([^"]+)"#"),
            let visitorData = match, !visitorData.isEmpty {
                self.log("[YT] visitorData (ytcfg): \(visitorData.prefix(8))... (len \(visitorData.count))")
                Self.cachedVisitorData = visitorData
                completion(visitorData)
                return
            }

            // Alternative: from INNERTUBE_CONTEXT
            if let match = html.firstMatch(of: #""visitorData"\s*:\s*"([^"]+)"#),
            let visitorData = match, !visitorData.isEmpty {
                self.log("[YT] visitorData (INNERTUBE_CONTEXT): \(visitorData.prefix(8))... (len \(visitorData.count))")
                Self.cachedVisitorData = visitorData
                completion(visitorData)
                return
            }

            self.log("[YT] home page: no visitorData found in HTML")
            completion(nil)
        }.resume()
    }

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
                    self.log("[YT] player request network error: \(error.localizedDescription)")
                    completion(FlutterError(code: "NETWORK", message: error.localizedDescription, details: nil))
                    return
                }

                if let http = response as? HTTPURLResponse {
                    self.log("[YT] player HTTP status: \(http.statusCode), body size: \(data?.count ?? 0)")
                }

                guard let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                else {
                    self.log("[YT] player: failed to parse JSON response")
                    completion(FlutterError(code: "PARSE", message: "Failed to parse response", details: nil))
                    return
                }

                self.log("[YT] Top-level keys: \(json.keys.sorted())")

                // Check playability
                if let status = json["playabilityStatus"] as? [String: Any] {
                    let statusCode = status["status"] as? String ?? "UNKNOWN"
                    self.log("[YT] playabilityStatus: \(statusCode)")
                    if statusCode != "OK" {
                        let reason = status["reason"] as? String ?? statusCode
                        self.log("[YT] playability reason: \(reason)")
                        completion(FlutterError(code: "PLAYABILITY", message: reason, details: nil))
                        return
                    }
                } else {
                    self.log("[YT] No playabilityStatus key in response")
                }

                guard let streamingData = json["streamingData"] as? [String: Any] else {
                    self.log("[YT] No streamingData key in response")
                    completion(FlutterError(code: "NO_STREAMING_DATA", message: "No streamingData", details: nil))
                    return
                }

                // PRIMARY: HLS manifest (no IP-binding, no range limit)
                if let hlsUrl = streamingData["hlsManifestUrl"] as? String {
                    self.log("[YT] Using hlsManifestUrl: \(hlsUrl.prefix(60))...")
                    completion(hlsUrl)
                    return
                } else {
                    self.log("[YT] No hlsManifestUrl, falling back to adaptiveFormats")
                }

                // Fallback: direct audio (itag 140 AAC)
                if let adaptiveFormats = streamingData["adaptiveFormats"] as? [[String: Any]] {
                    let audioFormats = adaptiveFormats.filter {
                        ($0["mimeType"] as? String)?.hasPrefix("audio/") == true
                    }
                    self.log("[YT] Found \(audioFormats.count) audio adaptiveFormats")
                    for format in audioFormats {
                        if let url = format["url"] as? String {
                            self.log("[YT] Using adaptiveFormat itag \(format["itag"] ?? "?"): \(url.prefix(60))...")
                            completion(url)
                            return
                        }
                    }
                } else {
                    self.log("[YT] No adaptiveFormats key")
                }

                completion(FlutterError(code: "NO_FORMAT", message: "No audio format found", details: nil))
            }.resume()
        }
    }
}

extension String {
    func firstMatch(of pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(startIndex..., in: self)
        guard let match = regex.firstMatch(in: self, range: range),
              match.numberOfRanges > 1,
              let groupRange = Range(match.range(at: 1), in: self) else { return nil }
        return String(self[groupRange])
    }
}