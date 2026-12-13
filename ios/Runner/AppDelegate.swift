import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    // Register the custom YouTube extractor method channel
    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "com.mindpalace/youtube_extractor",
        binaryMessenger: controller.binaryMessenger
      )
      let extractor = YoutubeStreamExtractor()
      controller.binaryMessenger.setMethodCallHandler({ call, result in
        extractor.handle(call, result: result)
      }, channel: channel)
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}