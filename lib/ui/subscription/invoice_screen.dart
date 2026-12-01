import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:printing/printing.dart';
import 'package:webview_flutter/webview_flutter.dart';

class InvoiceScreen extends StatefulWidget {
  final String html;

  const InvoiceScreen({
    super.key,
    required this.html,
  });

  @override
  State<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends State<InvoiceScreen> {
  late final WebViewController _controller;

  bool isLoading = true;
  bool isDownloading = false;

  @override
  void initState() {
    super.initState();

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..enableZoom(true)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => isLoading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => isLoading = false);
          },
          onWebResourceError: (error) {
            debugPrint('Invoice WebView error: ${error.description}');
          },
        ),
      )
      ..loadHtmlString(widget.html);
  }

  Future<void> downloadInvoice() async {
    if (isLoading || isDownloading) return;

    try {
      setState(() => isDownloading = true);

      // HTML -> PDF convert panni, native print / "Save as PDF" dialog open aagum.
      await Printing.layoutPdf(
        name: 'invoice',
        onLayout: (format) => Printing.convertHtml(
          format: format,
          html: widget.html,
        ),
      );
    } catch (e) {
      debugPrint('Invoice print error: $e');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to print invoice: $e'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => isDownloading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 0,
        title: Row(
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: InkWell(
                onTap: () => Navigator.pop(context),
                borderRadius: BorderRadius.circular(24.r),
                child: Container(
                  height: 42.h,
                  width: 42.w,
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF2A1A1C)
                        : const Color(0xFFFFECEE),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.arrow_back,
                    color: Color(0xFFE53935),
                    size: 20,
                  ),
                ),
              ),
            ),
            SizedBox(width: 12.w),
            const Expanded(
              child: Text(
                'Invoice',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: (isLoading || isDownloading) ? null : downloadInvoice,
            tooltip: 'Download Invoice',
            icon: isDownloading
                ? const SizedBox(
              height: 22,
              width: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
                : const Icon(
              Icons.download_rounded,
              color: Color(0xFFE53935),
              size: 24,
            ),
          ),
          SizedBox(width: 8.w),
        ],
      ),
      body: SafeArea(
        child: Stack(
          children: [
            WebViewWidget(controller: _controller),
            if (isLoading)
              const Center(
                child: CircularProgressIndicator(),
              ),
          ],
        ),
      ),
    );
  }
}