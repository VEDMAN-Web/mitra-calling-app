import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/state_views.dart';

/// Shows a web page inside the app (never hands off to an external browser).
class WebPageScreen extends StatefulWidget {
  const WebPageScreen({super.key, required this.title, required this.url});

  final String title;
  final String url;

  @override
  State<WebPageScreen> createState() => _WebPageScreenState();
}

class _WebPageScreenState extends State<WebPageScreen> {
  late final WebViewController _controller;
  int _progress = 0;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final uri = Uri.parse(widget.url);
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppColors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          // Keep every link inside the app's WebView.
          onNavigationRequest: (_) => NavigationDecision.navigate,
          onPageStarted: (_) {
            if (mounted) setState(() => _failed = false);
          },
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _progress = 100);
          },
          onWebResourceError: (e) {
            if ((e.isForMainFrame ?? true) && mounted) {
              setState(() => _failed = true);
            }
          },
        ),
      )
      ..loadRequest(uri);
  }

  void _retry() {
    setState(() {
      _failed = false;
      _progress = 0;
    });
    _controller.loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    final loading = _progress < 100 && !_failed;
    return Scaffold(
      body: LightBackground(
        child: SafeArea(
          bottom: false,
          child: ContentWidth(
            child: Column(
              children: [
                PartnerAppBar(title: widget.title),
                SizedBox(
                  height: 3,
                  child: loading
                      ? LinearProgressIndicator(
                          value: _progress == 0 ? null : _progress / 100,
                          minHeight: 3,
                          color: AppColors.purpleMid,
                          backgroundColor: AppColors.iconTint,
                        )
                      : null,
                ),
                Expanded(
                  child: _failed
                      ? ErrorRetryView(
                          message: AppStrings.pageLoadFailed,
                          onRetry: _retry,
                        )
                      : Stack(
                          children: [
                            WebViewWidget(controller: _controller),
                            if (_progress == 0)
                              const Center(
                                child: CircularProgressIndicator(
                                  color: AppColors.purpleMid,
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
