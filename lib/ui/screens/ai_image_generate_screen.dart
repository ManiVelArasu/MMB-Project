import 'package:flutter/material.dart';
import 'package:mmb_app/component/ai_app_bar.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/widgets/button_widget.dart';
import 'package:provider/provider.dart';

import '../../network/provider/ai_hub_provider.dart';
import '../../utils/theme/app.fonts.dart';

class AiImageGeneratorPage extends StatelessWidget {
  const AiImageGeneratorPage({super.key, this.fromEditor = false});

  /// true: opened from the editor -> "ADD TO EDITOR" button is shown.
  final bool fromEditor;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AiHubProvider>(
      create: (_) => AiHubProvider(), // constructor loads the credits
      child: AiImageGeneratorScreen(fromEditor: fromEditor),
    );
  }
}

class AiImageGeneratorScreen extends StatefulWidget {
  const AiImageGeneratorScreen({super.key, this.fromEditor = false});

  final bool fromEditor;

  @override
  State<AiImageGeneratorScreen> createState() => _AiImageGeneratorScreenState();
}

class _AiImageGeneratorScreenState extends State<AiImageGeneratorScreen> {
  static const Color accent = Color(0xFFF51F25);
  static const Color accentFaded = Color(0xFFF9A6A9);
  static const Color borderColor = Color(0xFFFFE4E6);
  static const Color chipBg = Color(0xFFF5F5F5);

  static const List<String> _suggestions = [
    'Handmade leather wallet on a rustic wooden table, soft daylight',
    'Grand opening banner for a modern gym with bold neon lights',
  ];

  static const String _hint =
      'A premium coffee shop interior with warm lighting, modern furniture '
      'and a cup of cappuccino on the table';

  final GlobalKey _resultKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    return Consumer<AiHubProvider>(
      builder: (context, provider, _) {
        return Scaffold(
          backgroundColor: Colors.white,
          appBar: BackAppBar(
            title: 'IMAGE GENERATOR',
            onBack: () => Navigator.pop(context),
            trailing: _creditsBadge(provider),
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(),
                  const Divider(height: 32, color: Color(0xFFEEEEEE)),
                  _promptSection(context, provider),
                  const SizedBox(height: 22),
                  _resultSection(context, provider),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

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

  // ───────────────────────── header ─────────────────────────

  Widget _header() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Image.asset('assets/images/ai+image.png', width: 64, height: 64),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: chipBg,
                borderRadius: BorderRadius.circular(20),
              ),
              child: AppText(
                'AI Image Generator',
                style: TextStyle(
                  fontSize: AppFontSize.fontSize12,
                  fontWeight: FontWeight.w500,
                  color: Colors.black,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AppText(
          'Create Images for Your Business with AI',
          style: TextStyle(
            fontSize: AppFontSize.fontSize16,
            fontWeight: FontWeight.w700,
            color: Colors.black,
          ),
        ),
        const SizedBox(height: 6),
        AppText(
          'Generate product shots, promotional visuals, store interiors and '
              'social media images tailored to your business.',
          style: TextStyle(
            fontSize: AppFontSize.fontSize12,
            color: Colors.black87,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  // ───────────────────────── prompt ─────────────────────────

  Widget _promptSection(BuildContext context, AiHubProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppText(
          'What would you like to create?',
          style: TextStyle(
            fontSize: AppFontSize.fontSize14,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),
        const SizedBox(height: 10),
        for (final s in _suggestions) _suggestionChip(provider, s),
        const SizedBox(height: 2),
        _promptBox(provider),
        if (provider.errorMessage != null) ...[
          const SizedBox(height: 10),
          Text(
            provider.errorMessage!,
            textAlign: TextAlign.center,
            style: TextStyle(color: accent, fontSize: AppFontSize.fontSize12),
          ),
        ],
        const SizedBox(height: 14),
        // Faded until the user types something, like the web.
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: provider.promptImageController,
          builder: (context, value, _) {
            final enabled = value.text.trim().isNotEmpty;
            return _primaryButton(
              label: 'GENERATE',
              creditText: '1 Credit',
              icon: 'assets/images/star.png',
              enabled: enabled,
              loading: provider.isGeneratingImage,
              loadingText: 'GENERATING...',
              onTap: () => _generate(context, provider),
            );
          },
        ),
        const SizedBox(height: 10),
        _disclaimer(),
      ],
    );
  }

  Widget _suggestionChip(AiHubProvider provider, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: InkWell(
          onTap: () => provider.useImageSuggestion(text),
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              border: Border.all(color: borderColor),
              borderRadius: BorderRadius.circular(20),
            ),
            child: AppText(
              text,
              style: TextStyle(
                fontSize: AppFontSize.fontSize11,
                color: Colors.black54,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _promptBox(AiHubProvider provider) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: provider.promptImageController,
            minLines: 4,
            maxLines: 6,
            style: TextStyle(fontSize: AppFontSize.fontSize12),
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
              hintText: _hint,
              hintMaxLines: 4,
              hintStyle: TextStyle(
                fontSize: AppFontSize.fontSize12,
                color: Colors.black38,
              ),
            ),
          ),
          const Divider(height: 18, color: Color(0xFFEEEEEE)),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: chipBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final r in provider.ratios) _ratioChip(provider, r),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ratioChip(AiHubProvider provider, String r) {
    final selected = r == provider.selectedRatio;
    return GestureDetector(
      onTap: () => provider.updateRatio(r),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          r,
          style: TextStyle(
            fontSize: AppFontSize.fontSize11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? accent : Colors.black54,
          ),
        ),
      ),
    );
  }

  Widget _disclaimer() {
    final style = TextStyle(
      fontSize: AppFontSize.fontSize11,
      color: Colors.black54,
    );
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        AppText(
          'AI can make mistakes. Check before you publish. · ',
          style: style,
        ),
        GestureDetector(
          onTap: () {
            // TODO: open the feedback page
          },
          child: AppText(
            'Share feedback',
            style: style.copyWith(
              fontWeight: FontWeight.w700,
              color: Colors.black87,
              decoration: TextDecoration.underline,
            ),
          ),
        ),
      ],
    );
  }

  // ───────────────────────── result ─────────────────────────

  Widget _resultSection(BuildContext context, AiHubProvider provider) {
    final hasImage = provider.hasGeneratedImage;
    final busy = provider.isGeneratingImage;

    return Column(
      key: _resultKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: _ratioValue(
            hasImage && !busy
                ? provider.generatedImageRatio
                : provider.selectedRatio,
          ),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              border: Border.all(color: borderColor),
              borderRadius: BorderRadius.circular(14),
            ),
            child: busy
                ? const Center(child: CircularProgressIndicator(color: accent))
                : hasImage
                ? Image.network(
              provider.generatedImageUrl!,
              fit: BoxFit.contain,
              loadingBuilder: (context, child, progress) =>
              progress == null
                  ? child
                  : const Center(
                child: CircularProgressIndicator(color: accent),
              ),
              errorBuilder: (context, error, stack) =>
                  _placeholder('Unable to load the image.'),
            )
                : _placeholder('Your generated image will appear here.'),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: _outlinedButton(
                label: 'REGENERATE',
                creditText: '1 Credit',
                enabled: hasImage && !busy,
                onTap: () => _generate(context, provider),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: _primaryButton(
                label: 'DOWNLOAD',
                enabled: hasImage && !busy,
                loading: provider.isDownloading,
                onTap: () => _download(context, provider),
              ),
            ),
          ],
        ),
        // Only when the editor opened this tool.
        if (widget.fromEditor) ...[
          const SizedBox(height: 10),
          _primaryButton(
            label: 'ADD TO EDITOR',
            enabled: hasImage && !busy,
            onTap: () {
              final url = provider.generatedImageUrl;
              if (url == null || url.isEmpty) return;
              Navigator.pop(context, url);
            },
          ),
        ],
      ],
    );
  }

  Widget _placeholder(String text) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: AppText(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: AppFontSize.fontSize12,
            color: Colors.black26,
          ),
        ),
      ),
    );
  }

  double _ratioValue(String r) {
    final parts = r.split(':');
    return int.parse(parts[0]) / int.parse(parts[1]);
  }

  // ───────────────────────── actions ─────────────────────────

  Future<void> _generate(BuildContext context, AiHubProvider provider) async {
    if (provider.isGeneratingImage) return;
    FocusScope.of(context).unfocus();

    final request = provider.generateImage();

    // Bring the loader / result into view.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final resultContext = _resultKey.currentContext;
      if (mounted && resultContext != null && provider.isGeneratingImage) {
        Scrollable.ensureVisible(
          resultContext,
          duration: const Duration(milliseconds: 300),
        );
      }
    });

    await request;
  }

  Future<void> _download(BuildContext context, AiHubProvider provider) async {
    if (provider.isDownloading) return;
    final overlay = Overlay.of(context, rootOverlay: true);
    final saved = await provider.downloadGeneratedImage();
    AppToast.showOn(
      overlay,
      saved ? 'Image saved to gallery' : 'Failed to save image',
      type: saved ? ToastType.success : ToastType.error,
    );
  }

  // ───────────────────────── buttons ─────────────────────────

  Widget _primaryButton({
    required String label,
    String? creditText,
    String? icon,
    bool enabled = true,
    bool loading = false,
    String? loadingText,
    required VoidCallback onTap,
  }) {
    return ButtonWidget(
      buttonPress: enabled ? onTap : () {},
      width: double.infinity,
      height: 46,
      title: label,
      subTitle: creditText,
      icon: icon,
      isLeftIconVisible: icon != null,
      iconHeight: 16,
      iconWidth: 16,
      isLoading: loading,
      loadingText: loadingText,
      textStyle: TextStyle(
        color: Colors.white,
        fontSize: AppFontSize.fontSize13,
        fontWeight: FontWeight.w700,
      ),
      decoration: BoxDecoration(
        color: enabled && !loading ? accent : accentFaded,
        borderRadius: BorderRadius.circular(8),
      ),
    );
  }

  Widget _outlinedButton({
    required String label,
    String? creditText,
    bool enabled = true,
    required VoidCallback onTap,
  }) {
    final color = enabled ? accent : accentFaded;
    return ButtonWidget(
      buttonPress: enabled ? onTap : () {},
      width: double.infinity,
      height: 46,
      title: label,
      subTitle: creditText,
      loaderColor: accent,
      textStyle: TextStyle(
        color: color,
        fontSize: AppFontSize.fontSize13,
        fontWeight: FontWeight.w700,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(8),
      ),
    );
  }
}