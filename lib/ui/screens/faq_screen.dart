import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../component/appbar_widget.dart';
import '../../component/custom_widget.dart';
import '../../network/provider/faq_provider.dart';

import '../../network/provider/custom_theme_provider.dart';
import '../../utils/theme/app.fonts.dart';
import '../industry/widgets/scaffold_widget.dart';

class FaqScreen extends StatefulWidget {
  const FaqScreen({super.key});

  @override
  State<FaqScreen> createState() => _FaqScreenState();
}

class _FaqScreenState extends State<FaqScreen> {
  static const String _supportEmail = 'support@makemybrand.com';

  late final TapGestureRecognizer _emailTap;

  @override
  void initState() {
    super.initState();
    _emailTap = TapGestureRecognizer()..onTap = _launchEmail;
  }

  @override
  void dispose() {
    _emailTap.dispose();
    super.dispose();
  }

  Future<void> _launchEmail() async {
    final Uri emailUri = Uri(
      scheme: 'mailto',
      path: _supportEmail,
      queryParameters: {'subject': 'Support request'},
    );

    try {
      final launched = await launchUrl(emailUri);
      if (!launched) {
        _showMailError();
      }
    } catch (_) {
      _showMailError();
    }
  }

  void _showMailError() {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Could not open mail app')));
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => FaqProvider()..fetchFaqs(),
      child: Consumer2<FaqProvider, CustomThemeProvider>(
        builder: (context, provider, themeProvider, child) {
          final isDark = themeProvider.isDarkMode;

          final cardBg = isDark ? const Color(0xFF1E1E1E) : Colors.white;
          final cardBorder = isDark ? Colors.white12 : const Color(0xFFE6E6E6);
          final tileBg = isDark
              ? const Color(0xFF2A2A2A)
              : const Color(0xFFF7F7F7);
          final titleColor = isDark ? Colors.white : const Color(0xFF1B1B1B);
          final mutedColor = isDark ? Colors.white54 : const Color(0xFF6B6B6B);

          Widget faqTile(int index) {
            final faq = provider.faqList[index];
            final expanded = provider.isExpanded(index);

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: tileBg,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => provider.toggleExpansion(index),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: AppText(
                                faq.question ?? '',
                                style: TextStyle(
                                  fontSize: AppFontSize.fontSize14,
                                  fontWeight: FontWeight.w600,
                                  color: titleColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            AnimatedRotation(
                              turns: expanded ? 0.5 : 0,
                              duration: const Duration(milliseconds: 180),
                              child: Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 22,
                                color: titleColor,
                              ),
                            ),
                          ],
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOut,
                          alignment: Alignment.topCenter,
                          child: expanded
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: AppText(
                                    faq.answer ?? '',
                                    style: TextStyle(
                                      fontSize: AppFontSize.fontSize13,
                                      height: 1.6,
                                      color: mutedColor,
                                    ),
                                  ),
                                )
                              : const SizedBox(width: double.infinity),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          return CommonScaffold(
            extendBodyBehindAppBar: false,
            isDarkMode: isDark,
            appBar: const CustomAppBar(title: "FAQs", showRightIcon: false),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppText(
                      'FAQs',
                      style: TextStyle(
                        fontSize: AppFontSize.fontSize18,
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    AppText(
                      'Your Questions, Answered.',
                      style: TextStyle(
                        fontSize: AppFontSize.fontSize13,
                        color: mutedColor,
                      ),
                    ),
                    const SizedBox(height: 16),

                    if (provider.isLoading && provider.faqList.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else if (provider.faqList.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppText(
                                provider.error ?? 'No FAQs available',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: mutedColor),
                              ),
                              TextButton(
                                onPressed: provider.fetchFaqs,
                                child: const AppText('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      for (var i = 0; i < provider.faqList.length; i++)
                        faqTile(i),

                    const SizedBox(height: 6),
                    Center(
                      child: Text.rich(
                        TextSpan(
                          text: 'Have more questions? Write to us ',
                          style: TextStyle(
                            fontSize: AppFontSize.fontSize12,
                            color: mutedColor,
                          ),
                          children: [
                            TextSpan(
                              text: _supportEmail,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                decoration: TextDecoration.underline,
                                color: titleColor,
                              ),
                              recognizer: _emailTap,
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
