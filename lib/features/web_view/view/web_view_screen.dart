import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/back_header.dart';

/// What the in-app WebView screen needs: the header title and the page to
/// load.
class WebViewArgs {
  const WebViewArgs({required this.title, required this.url});

  final String title;
  final String url;
}

/// Loads [args.url] inside the app, under the usual [BackHeader], so legal
/// and support pages open without leaving to an external browser.
class WebViewScreen extends StatefulWidget {
  const WebViewScreen({super.key, required this.args});

  final WebViewArgs args;

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
  late final WebViewController _controller;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) => setState(() => _loading = true),
          onPageFinished: (_) => setState(() => _loading = false),
        ),
      )
      ..loadRequest(Uri.parse(widget.args.url));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          BackHeader(title: widget.args.title),
          Expanded(
            child: Stack(
              children: [
                WebViewWidget(controller: _controller),
                if (_loading)
                  const Center(
                    child: CircularProgressIndicator(
                      color: AppColors.pinkDeep,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
