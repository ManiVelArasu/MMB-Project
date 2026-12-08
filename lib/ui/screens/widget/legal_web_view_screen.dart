import 'package:flutter/material.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

class LegalLinks {
  static const _base = 'https://www.makemybrand.live/legal/app';

  static const privacyPolicy = '$_base/privacy-policy.html';
  static const terms = '$_base/terms-and-conditions.html';
  static const refundPolicy = '$_base/refund-policy.html';
  static const deleteAccount = '$_base/delete-account.html';
}

class LegalWebViewScreen extends StatefulWidget {
  const LegalWebViewScreen({
    super.key,
    required this.title,
    required this.url,
    this.bottomBar,
  });

  final String title;
  final String url;

  /// Optional action below the page (used for Delete Account).
  final Widget? bottomBar;

  static Future<void> open(
    BuildContext context, {
    required String title,
    required String url,
    Widget? bottomBar,
  }) {
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => LegalWebViewScreen(
          title: title,
          url: url,
          bottomBar: bottomBar,
        ),
      ),
    );
  }

  @override
  State<LegalWebViewScreen> createState() => _LegalWebViewScreenState();
}

class _LegalWebViewScreenState extends State<LegalWebViewScreen> {
  late final WebViewController _controller;
  bool _isLoading = true;
  bool _hasError = false;
  bool _canGoBack = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (!mounted) return;
            setState(() {
              _isLoading = true;
              _hasError = false;
            });
          },
          onPageFinished: (_) {
            if (!mounted) return;
            setState(() => _isLoading = false);
          },
          onUrlChange: (_) async {
            final canGoBack = await _controller.canGoBack();
            if (!mounted) return;
            setState(() => _canGoBack = canGoBack);
          },
          onWebResourceError: (error) {
            // Ignore failures of small resources (image, font etc.)
            if (error.isForMainFrame != true) return;
            _showError();
          },
          onHttpError: (error) {
            if (error.request?.uri.toString() != widget.url) return;
            _showError();
          },
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null) return NavigationDecision.prevent;

            if (const ['http', 'https', 'about'].contains(uri.scheme)) {
              return NavigationDecision.navigate;
            }

            // mailto:, tel: etc. open in the matching app
            _openExternal(uri);
            return NavigationDecision.prevent;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  void _showError() {
    if (!mounted) return;
    setState(() {
      _hasError = true;
      _isLoading = false;
    });
  }

  Future<void> _openExternal(Uri uri) async {
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Link open error: $e');
    }

    if (!opened && mounted) {
      AppToast.show(context, 'Unable to open this link', type: ToastType.error);
    }
  }

  void _retry() {
    setState(() {
      _hasError = false;
      _isLoading = true;
    });
    _controller.loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background = isDark ? const Color(0xFF121212) : Colors.white;
    final foreground = isDark ? Colors.white : Colors.black;

    return PopScope(
      canPop: !_canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _controller.goBack();
      },
      child: Scaffold(
        backgroundColor: background,
        appBar: AppBar(
          backgroundColor: background,
          foregroundColor: foreground,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          title: Text(widget.title),
        ),
        body: SafeArea(
          child: Stack(
            children: [
              WebViewWidget(controller: _controller),
              if (_isLoading)
                ColoredBox(
                  color: background,
                  child: const Center(
                    child: CircularProgressIndicator(color: Colors.red),
                  ),
                ),
              if (_hasError)
                Container(
                  color: background,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.wifi_off_rounded, size: 40, color: foreground),
                      const SizedBox(height: 12),
                      Text(
                        'Unable to load the page.\nCheck your internet connection.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: foreground),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _retry,
                        child: const Text(
                          'Retry',
                          style: TextStyle(color: Colors.red),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        bottomNavigationBar: widget.bottomBar == null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: widget.bottomBar,
                ),
              ),
      ),
    );
  }
}
