import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

class RazorpaySubscriptionScreen extends StatefulWidget {
  final String url;
  final String subscriptionId;

  const RazorpaySubscriptionScreen({
    super.key,
    required this.url,
    required this.subscriptionId,
  });

  @override
  State<RazorpaySubscriptionScreen> createState() =>
      _RazorpaySubscriptionScreenState();
}

class _RazorpaySubscriptionScreenState
    extends State<RazorpaySubscriptionScreen>
    with WidgetsBindingObserver {
  late final WebViewController _controller;

  bool isLoading = true;
  bool _paymentCompleted = false;
  bool _checkingPage = false;

  Timer? _statusTimer;

  // ---- Google Pay / UPI app-ku poitu thirumbi vandha case ----
  /// App background-ku poniruku (UPI app open aachu).
  bool _wentToBackground = false;

  /// UPI app-la irundhu thirumbi vandha neram.
  DateTime? _resumedAt;

  /// Razorpay page "processing"-la nikkuthu, so banner kaattanum.
  bool _showStuckBanner = false;

  /// Processing-la ivlo second-ku mela nindrucha banner kaattum.
  static const Duration _stuckAfter = Duration(seconds: 8);

  /// WebView user agent-la "wv" irundha Razorpay UPI apps (Google Pay...)
  /// kaattaadhu, card mattum kaattum. Adhanaala normal Chrome UA.
  static const String _chromeUserAgent =
      'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Android WebView
    if (WebViewPlatform.instance == null) {
      WebViewPlatform.instance = AndroidWebViewPlatform();
    }

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..enableZoom(false)
      ..setUserAgent(_chromeUserAgent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            debugPrint("Razorpay loading: $progress%");
          },
          onPageStarted: (url) {
            debugPrint("🌐 Razorpay started: $url");

            if (mounted) {
              setState(() => isLoading = true);
            }

            _checkUrl(url);
          },
          onPageFinished: (url) {
            debugPrint("✅ Razorpay finished: $url");

            if (mounted) {
              setState(() => isLoading = false);
            }

            _checkUrl(url);

            // Razorpay success happens inside the same URL,
            // so the page text is checked as well.
            _startPageStatusChecking();
          },
          onUrlChange: (change) {
            final url = change.url ?? '';
            debugPrint("🔗 Razorpay URL changed: $url");
            _checkUrl(url);
          },
          onNavigationRequest: (request) {
            final url = request.url;
            debugPrint("➡️ Razorpay navigation: $url");
            _checkUrl(url);

            // upi:// , intent:// , gpay:// ... -> Google Pay / PhonePe app
            if (_isExternalAppUrl(url)) {
              _openExternalApp(url);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onWebResourceError: (error) {
            debugPrint(
              "⚠️ Razorpay WebView Resource Error: ${error.description}",
            );
            debugPrint("Main frame: ${error.isForMainFrame}");
            // ERR_BLOCKED_BY_ORB is usually an internal Razorpay resource
            // error. It is NOT a payment failure.
          },
        ),
      );

    _loadPayment();
  }

  // ==========================================================
  // APP LIFECYCLE (Google Pay-ku poitu thirumbi varum bodhu)
  // ==========================================================

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_paymentCompleted) return;

    if (state == AppLifecycleState.paused) {
      _wentToBackground = true;
    } else if (state == AppLifecycleState.resumed && _wentToBackground) {
      _wentToBackground = false;
      _resumedAt = DateTime.now();
      debugPrint("↩️ Back from UPI app, checking Razorpay page");
      _startPageStatusChecking();
    }
  }

  // ==========================================================
  // UPI APPS (Google Pay, PhonePe, Paytm...)
  // ==========================================================

  static bool _isExternalAppUrl(String url) {
    final scheme = Uri.tryParse(url)?.scheme.toLowerCase() ?? '';
    const webSchemes = {
      'http',
      'https',
      'about',
      'data',
      'blob',
      'javascript',
      'file',
    };
    return scheme.isNotEmpty && !webSchemes.contains(scheme);
  }

  /// "intent://pay?pa=..#Intent;scheme=upi;package=com.google.android.apps.nbu.paisa.user;end"
  /// -> "upi://pay?pa=.."
  static String _toAppUrl(String url) {
    if (!url.toLowerCase().startsWith('intent://')) return url;

    final scheme = RegExp(r'scheme=([a-zA-Z0-9_.+-]+);').firstMatch(url);
    final body = url.substring('intent://'.length).split('#Intent').first;
    return '${scheme?.group(1) ?? 'upi'}://$body';
  }

  Future<void> _openExternalApp(String url) async {
    final appUrl = _toAppUrl(url);
    debugPrint("📲 Opening UPI app: $appUrl");

    try {
      final opened = await launchUrl(
        Uri.parse(appUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        AppToast.show(
          context,
          'No UPI app found. Please choose another payment method.',
          type: ToastType.error,
        );
      }
    } catch (e) {
      debugPrint("❌ Unable to open UPI app: $e");
      if (!mounted) return;
      AppToast.show(
        context,
        'Unable to open the payment app.',
        type: ToastType.error,
      );
    }
  }

  void _setStuckBanner(bool value) {
    if (!mounted || _showStuckBanner == value) return;
    setState(() => _showStuckBanner = value);
  }

  /// "Try again": same payment link-a thirumba load pannum.
  void _retryPayment() {
    _resumedAt = null;
    _wentToBackground = false;
    if (mounted) {
      setState(() {
        _showStuckBanner = false;
        isLoading = true;
      });
    }
    _loadPayment();
  }

  /// "Close": payment cancel-nu eduthu screen-a moodum.
  void _cancelAndClose() {
    _statusTimer?.cancel();
    if (!mounted) return;
    AppToast.show(context, 'Payment cancelled.', type: ToastType.error);
    Navigator.pop(context);
  }

  // ==========================================================
  // LOAD RAZORPAY
  // ==========================================================

  Future<void> _loadPayment() async {
    final url = widget.url.trim();

    debugPrint("================================");
    debugPrint("💳 RAZORPAY CHECKOUT");
    debugPrint("URL: $url");
    debugPrint("Subscription ID: ${widget.subscriptionId}");
    debugPrint("================================");

    if (url.isEmpty) {
      debugPrint("❌ Razorpay URL empty");
      return;
    }

    final uri = Uri.tryParse(url);

    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != "https" && uri.scheme != "http")) {
      debugPrint("❌ Invalid Razorpay URL: $url");
      return;
    }

    try {
      await _controller.loadRequest(uri);
    } catch (e) {
      debugPrint("❌ Razorpay WebView load error: $e");
    }
  }

  // ==========================================================
  // URL CHECK
  // ==========================================================

  void _checkUrl(String url) {
    if (_paymentCompleted) return;
    if (url.trim().isEmpty) return;

    final lowerUrl = url.toLowerCase();

    debugPrint("🔍 Checking URL: $lowerUrl");

    final urlSuccess =
        lowerUrl.contains("payment_success") ||
            lowerUrl.contains("payment-success") ||
            lowerUrl.contains("subscription_success") ||
            lowerUrl.contains("subscription-success") ||
            lowerUrl.contains("success=true") ||
            lowerUrl.contains("status=success") ||
            lowerUrl.contains("razorpay_payment_id");

    if (urlSuccess) {
      debugPrint("✅ SUCCESS DETECTED FROM URL");
      _goToSuccess();
    }
  }

  // ==========================================================
  // CHECK RAZORPAY PAGE CONTENT
  // ==========================================================

  void _startPageStatusChecking() {
    _statusTimer?.cancel();

    // Immediately check
    _checkRazorpayPage();

    // Razorpay can update the page without changing the URL.
    _statusTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_paymentCompleted) {
        _checkRazorpayPage();
      }
    });
  }

  Future<void> _checkRazorpayPage() async {
    if (_paymentCompleted) return;
    if (_checkingPage) return;

    _checkingPage = true;

    try {
      final result = await _controller.runJavaScriptReturningResult('''
        (function() {
          return document.body
            ? document.body.innerText
            : "";
        })();
        ''');

      final pageText = result.toString().toLowerCase();

      // ------------------------------------------------------
      // SUCCESS
      // ------------------------------------------------------
      final isSuccess =
          pageText.contains("your subscription is active") ||
              pageText.contains("subscription is active") ||
              pageText.contains("subscription active") ||
              pageText.contains("payment successful") ||
              pageText.contains("payment completed");

      if (isSuccess) {
        debugPrint("🎉 RAZORPAY PAYMENT SUCCESS / SUBSCRIPTION ACTIVE");
        _goToSuccess();
        return;
      }

      // ------------------------------------------------------
      // FAILURE
      // ------------------------------------------------------
      final isFailure =
          pageText.contains("payment failed") ||
              pageText.contains("payment unsuccessful") ||
              pageText.contains("payment cancelled") ||
              pageText.contains("payment canceled") ||
              pageText.contains("transaction failed");

      if (isFailure) {
        debugPrint("❌ RAZORPAY PAYMENT FAILED");
        _setStuckBanner(false);
        _goToFailure();
        return;
      }

      // ------------------------------------------------------
      // STUCK ON "PROCESSING" (eg. cancelled inside Google Pay)
      // ------------------------------------------------------
      final isProcessing = pageText.contains("processing");
      final resumedAt = _resumedAt;

      if (isProcessing &&
          resumedAt != null &&
          DateTime.now().difference(resumedAt) >= _stuckAfter) {
        _setStuckBanner(true);
      } else if (!isProcessing) {
        _setStuckBanner(false);
      }
    } catch (e) {
      debugPrint("⚠️ Razorpay page status check error: $e");
    } finally {
      _checkingPage = false;
    }
  }

  // ==========================================================
  // SUCCESS
  // ==========================================================

  void _goToSuccess() {
    if (_paymentCompleted) return;

    _paymentCompleted = true;
    _statusTimer?.cancel();

    if (!mounted) return;

    debugPrint("🚀 Navigating to SubscriptionActivatedScreen");

    // IMPORTANT:
    // `(route) => false` removed EVERY route, so the editor dialog that was
    // still waiting for the plan screen popped the new screen and the
    // navigator history became empty (_history.isNotEmpty assertion).
    // Keep the first route (home / bottom nav) in the stack.
    Navigator.pushNamedAndRemoveUntil(
      context,
      "/SubscriptionActivatedScreen",
          (route) => route.isFirst,
    );
  }

  // ==========================================================
  // FAILURE
  // ==========================================================

  void _goToFailure() {
    if (_paymentCompleted) return;

    _statusTimer?.cancel();

    if (!mounted) return;

    debugPrint("❌ Payment failure");

    AppToast.show(
      context,
      'Payment failed or was cancelled.',
      type: ToastType.error,
    );
  }

  // ==========================================================
  // DISPOSE
  // ==========================================================

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _statusTimer?.cancel();
    super.dispose();
  }

  // ==========================================================
  // UI
  // ==========================================================

  /// Google Pay-la cancel pannitu vandhaal, "processing"-la nikkum bodhu
  /// user-ku vazhi kaattum.
  Widget _stuckBanner() {
    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(14),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Payment not completed?",
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              "If you cancelled the payment in Google Pay, you can try again "
                  "or close this screen.",
              style: TextStyle(fontSize: 12.5, height: 1.3),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _cancelAndClose,
                    child: const Text("CLOSE"),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _retryPayment,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFEE1F25),
                      foregroundColor: Colors.white,
                    ),
                    child: const Text("TRY AGAIN"),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () {
            _statusTimer?.cancel();
            Navigator.pop(context);
          },
        ),
        title: const Text(
          "Payment",
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.w600),
        ),
      ),
      body: SafeArea(
        child: Stack(
          children: [
            WebViewWidget(controller: _controller),
            if (isLoading)
              Container(
                color: Colors.white.withValues(alpha: 0.4),
                child: const Center(child: CircularProgressIndicator()),
              ),
            if (_showStuckBanner)
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: _stuckBanner(),
              ),
          ],
        ),
      ),
    );
  }
}