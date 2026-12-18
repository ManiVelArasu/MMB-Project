import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mmb_app/component/ai_app_bar.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/ui/screens/widget/ai_credit_gate.dart';
import 'package:mmb_app/ui/screens/widget/ai_fab.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:provider/provider.dart';

import '../../network/provider/ai_hub_provider.dart';

class AiHubScreen extends StatelessWidget {
  const AiHubScreen({super.key, this.fromEditor = false});

  /// true: opened from the editor -> "ADD TEXT" button is shown.
  final bool fromEditor;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AiHubProvider(),
      child: _AiHubView(fromEditor: fromEditor),
    );
  }
}

class _AiHubView extends StatelessWidget {
  const _AiHubView({this.fromEditor = false});

  final bool fromEditor;

  static const Color _red = Color(0xFFF51F2B);
  static const Color _border = Color(0xFFFFE2E4);

  @override
  Widget build(BuildContext context) {
    return Consumer<AiHubProvider>(
      builder: (context, provider, _) {
        return Scaffold(
          backgroundColor: Colors.white,
          appBar: BackAppBar(
            title: 'AI CONTENT',
            onBack: () => Navigator.pop(context),
            trailing: _creditsBadge(provider),
          ),
          floatingActionButtonLocation:
          FloatingActionButtonLocation.centerFloat,
          floatingActionButton: _fab(context, provider),
          body: SafeArea(
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 20, 16, kAiFabSpace),
              child: _generatorCard(context, provider),
            ),
          ),
        );
      },
    );
  }

  // ───────────────────────── floating buttons ─────────────────────────

  Widget _fab(BuildContext context, AiHubProvider provider) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: provider.promptController,
      builder: (context, value, _) {
        final hasText = value.text.trim().isNotEmpty;
        final busy = provider.isGenerating;

        // Nothing generated yet: only GENERATE (disabled until text typed).
        if (!provider.hasGeneratedContent && !busy) {
          return AiFabBar(
            children: [
              AiFab(
                label: 'GENERATE',
                creditText: '${provider.creditsUsed} Credit',
                enabled: hasText,
                onTap: () => _generate(context, provider, regenerate: false),
              ),
            ],
          );
        }

        return AiFabBar(
          children: [
            AiFab(
              label: 'REGENERATE',
              outlined: true,
              enabled: hasText,
              loading: busy,
              loadingText: 'GENERATING...',
              onTap: () => _generate(context, provider, regenerate: true),
            ),
            AiFab(
              label: 'COPY',
              enabled: !busy,
              onTap: () async {
                await Clipboard.setData(
                  ClipboardData(text: provider.generatedContent),
                );
                if (context.mounted) {
                  AppToast.show(
                    context,
                    'Content copied',
                    type: ToastType.success,
                  );
                }
              },
            ),
            if (fromEditor)
              AiFab(
                label: 'ADD TEXT',
                enabled: !busy,
                onTap: () {
                  final text = provider.generatedContent.trim();
                  if (text.isEmpty) return;
                  Navigator.pop(context, text);
                },
              ),
          ],
        );
      },
    );
  }

  Future<void> _generate(
      BuildContext context,
      AiHubProvider provider, {
        required bool regenerate,
      }) async {
    FocusScope.of(context).unfocus();
    // Credits finished -> top up sheet.
    if (!await ensureAiCredits(context, provider) || !context.mounted) return;
    if (regenerate) {
      await provider.regenerateContent();
    } else {
      await provider.generateContent();
    }
    final err = provider.contentErrorMessage;
    if (err != null && context.mounted) {
      AppToast.show(context, err, type: ToastType.error);
    }
  }

  /// Same credits badge as every other AI screen.
  Widget _creditsBadge(AiHubProvider provider) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset('assets/images/crown.png', width: 25, height: 25),
          const SizedBox(width: 4),
          AppText(
            '${provider.creditsLabel} Credits',
            style: TextStyle(
              fontSize: AppFontSize.fontSize16,
              fontWeight: FontWeight.w500,
              color: AppColors.appRed,
            ),
          ),
        ],
      ),
    );
  }

  Widget _generatorCard(BuildContext context, AiHubProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 80,
            height: 80,
            alignment: Alignment.center,
            child: Image.asset("assets/images/translate.png"),
          ),
        ),
        Center(
          child: Container(
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F5F5),
              borderRadius: BorderRadius.circular(20),
            ),
            child: AppText(
              'AI Content Generator',
              style: TextStyle(
                fontSize: AppFontSize.fontSize16,
                fontWeight: FontWeight.w400,
                color: Colors.black54,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        AppText(
          'Create Social Media Content\nin Seconds',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: AppFontSize.fontSize22,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        AppText(
          'Generate captions, promotional copy, taglines,\nproduct descriptions and social content tailored to\nyour business.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: AppFontSize.fontSize13,
            fontWeight: FontWeight.w400,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 10),
        const Divider(color: Color(0xFFFFECEC), height: 1),
        const SizedBox(height: 8),
        AppText(
          'What do you need?',
          style: TextStyle(
            fontSize: AppFontSize.fontSize18,
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(height: 5),
        ...provider.suggestions.map(
              (suggestion) => Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: InkWell(
              onTap: () => provider.selectSuggestion(suggestion),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  border: Border.all(color: _border),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: AppText(
                  suggestion,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize13,
                    fontWeight: FontWeight.w400,
                    color: const Color(0xFF555555),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 5),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: _border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              TextField(
                controller: provider.promptController,
                minLines: 4,
                maxLines: 6,
                decoration: InputDecoration(
                  hintText: 'Describe your idea, product, or campaign...',
                  hintStyle: TextStyle(
                    fontSize: AppFontSize.fontSize13,
                    fontWeight: FontWeight.w400,
                    color: const Color(0xFFBDBDBD),
                  ),
                  contentPadding: const EdgeInsets.all(10),
                  border: InputBorder.none,
                ),
                style: TextStyle(
                  fontSize: AppFontSize.fontSize13,
                  fontWeight: FontWeight.w400,
                  height: 1.3,
                ),
              ),
              const Divider(height: 1, color: Color(0xFFFFEEEE)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                child: Row(
                  children: [
                    _dropdown(
                      value: provider.tone,
                      items: const [
                        'Tone',
                        'Professional',
                        'Friendly',
                        'Funny',
                        'Promotional',
                      ],
                      onChanged: provider.setTone,
                    ),
                    const SizedBox(width: 6),
                    _dropdown(
                      value: provider.language,
                      items: const ['Language', 'English', 'Tamil', 'Hindi'],
                      onChanged: provider.setLanguage,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 9),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset("assets/images/magicpen.png", width: 18, height: 18),
            const SizedBox(width: 6),
            AppText(
              '${provider.creditsAvailable} AI Credits Available',
              style: TextStyle(
                fontSize: AppFontSize.fontSize13,
                fontWeight: FontWeight.w400,
                color: AppColors.appBlack,
              ),
            ),
            const SizedBox(width: 5),
            AppText(
              '${provider.creditsUsed} credits will be used',
              style: TextStyle(
                fontSize: AppFontSize.fontSize13,
                fontWeight: FontWeight.w400,
                color: _red,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (!provider.hasGeneratedContent)
          Container(
            height: 105,
            alignment: Alignment.center,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              border: Border.all(color: _border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: AppText(
              provider.isGenerating
                  ? 'Generating your content...'
                  : 'Fill in the details and generate, your content will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppFontSize.fontSize10,
                color: const Color(0xFFBDBDBD),
              ),
            ),
          )
        else
          _resultCard(provider),
      ],
    );
  }

  Widget _dropdown({
    required String value,
    required List<String> items,
    required ValueChanged<String> onChanged,
  }) {
    return Container(
      height: 27,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFECECEC)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isDense: true,
          iconSize: 13,
          style: TextStyle(
            fontSize: AppFontSize.fontSize13,
            fontWeight: FontWeight.w400,
            color: Colors.black87,
          ),
          items: items
              .map((item) => DropdownMenuItem(value: item, child: Text(item)))
              .toList(),
          onChanged: (next) {
            if (next != null) onChanged(next);
          },
        ),
      ),
    );
  }

  Widget _resultCard(AiHubProvider provider) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: _border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF4F5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: AppText(
              provider.generatedContent,
              style: TextStyle(
                fontSize: AppFontSize.fontSize11,
                height: 1.4,
                color: const Color(0xFF444444),
              ),
            ),
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 6,
            children: [
              _tag(provider.tone == 'Tone' ? 'Promotional' : provider.tone),
              _tag(
                provider.language == 'Language' ? 'English' : provider.language,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFFFECEE),
        borderRadius: BorderRadius.circular(12),
      ),
      child: AppText(text, style: TextStyle(fontSize: AppFontSize.fontSize8)),
    );
  }
}