import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class TestWebViewScreen extends StatefulWidget {
  const TestWebViewScreen({super.key});

  @override
  State<TestWebViewScreen> createState() =>
      _TestWebViewScreenState();
}

class _TestWebViewScreenState
    extends State<TestWebViewScreen> {

  late final WebViewController controller;

  @override
  void initState() {
    super.initState();

    controller = WebViewController()
      ..loadRequest(
        Uri.parse('https://www.google.com'),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: WebViewWidget(
        controller: controller,
      ),
    );
  }
}
