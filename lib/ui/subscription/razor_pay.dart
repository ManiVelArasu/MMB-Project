import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mmb_app/component/app_toast.dart';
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
    extends State<RazorpaySubscriptionScreen> {
  late final WebViewController _controller;

  bool isLoading = true;
  bool _paymentCompleted = false;
  bool _checkingPage = false;

  Timer? _statusTimer;

  @override
  void initState() {
    super.initState();

    // Android WebView
    if (WebViewPlatform.instance == null) {
      WebViewPlatform.instance = AndroidWebViewPlatform();
    }

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..enableZoom(false)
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
        _goToFailure();
        return;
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
    _statusTimer?.cancel();
    super.dispose();
  }

  // ==========================================================
  // UI
  // ==========================================================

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
          ],
        ),
      ),
    );
  }
}