import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;
import 'package:mmb_app/component/ai_app_bar.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/ui/screens/widget/ai_credit_gate.dart';
import 'package:mmb_app/ui/screens/widget/ai_fab.dart';
import 'package:provider/provider.dart';

import '../../component/app_toast.dart';
import '../../network/provider/ai_hub_provider.dart';
import '../../utils/theme/app.colors.dart';
import '../../utils/theme/app.fonts.dart';

class AiHubPage extends StatelessWidget {
  const AiHubPage({super.key, this.fromEditor = false});

  /// true: opened from the editor -> "ADD TO EDITOR" button is shown.
  final bool fromEditor;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AiHubProvider>(
      create: (_) => AiHubProvider(),
      child: AiImageScreen(fromEditor: fromEditor),
    );
  }
}

class AiImageScreen extends StatelessWidget {
  const AiImageScreen({super.key, this.fromEditor = false});

  final bool fromEditor;

  static const Color accent = Color(0xFFF51F48);
  static const Color borderColor = Color(0xFFFFDFE6);

  @override
  Widget build(BuildContext context) {
    return Consumer<AiHubProvider>(
      builder: (context, provider, _) {
        return Scaffold(
          backgroundColor: Colors.white,
          appBar: BackAppBar(
            title: 'AI IMAGE',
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _generatorCard(context, provider),
                  const SizedBox(height: 12),
                  _credits(provider),
                  const SizedBox(height: 10),
                  _imageResult(provider),
                  if (provider.hasGeneratedImage) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _tag(provider.selectedCategory),
                        _tag(provider.selectedImageLanguage),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ───────────────────────── floating buttons ─────────────────────────

  Widget _fab(BuildContext context, AiHubProvider provider) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: provider.promptImageController,
      builder: (context, value, _) {
        final hasText = value.text.trim().isNotEmpty;
        final busy = provider.isGeneratingImage;

        // No image yet: only GENERATE (disabled until text is typed).
        if (!provider.hasGeneratedImage && !busy) {
          return AiFabBar(
            children: [
              AiFab(
                label: 'GENERATE',
                creditText: '${provider.creditsPerImage} Credit',
                enabled: hasText,
                onTap: () => _generate(context, provider),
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
              onTap: () => _generate(context, provider),
            ),
            AiFab(
              label: 'DOWNLOAD',
              enabled: !busy,
              onTap: () => _downloadImage(context, provider),
            ),
            if (fromEditor)
              AiFab(
                label: 'ADD TO EDITOR',
                enabled: !busy,
                onTap: () {
                  final url = provider.generatedImageUrl;
                  if (url == null || url.isEmpty) return;
                  Navigator.pop(context, url);
                },
              ),
          ],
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

  Widget _generatorCard(BuildContext context, AiHubProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: const Color(0xFFEAE8FF),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Image.asset("assets/images/magic_media.png"),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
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
        const SizedBox(height: 10),
        AppText(
          'Create Images for Your\nBusiness with AI',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: AppFontSize.fontSize22,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        AppText(
          'Generate captions, promotional copy, taglines, '
              'product descriptions and social content tailored '
              'to your business.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: AppFontSize.fontSize13,
            fontWeight: FontWeight.w400,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 12),
        const Divider(color: borderColor),
        const SizedBox(height: 4),
        AppText(
          'What would you like to create?',
          style: TextStyle(
            fontSize: AppFontSize.fontSize18,
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(height: 6),
        AppText(
          'Let AI generate logos, product images, captions, '
              'videos, and marketing content for your business.',
          style: TextStyle(
            fontSize: AppFontSize.fontSize14,
            fontWeight: FontWeight.w400,
            color: Colors.black54,
          ),
        ),
        const SizedBox(height: 9),
        ...provider.suggestions
            .take(2)
            .map(
              (suggestion) => Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: InkWell(
              onTap: () => provider.useImageSuggestion(suggestion),
              borderRadius: BorderRadius.circular(18),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  border: Border.all(color: borderColor),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: AppText(
                  suggestion,
                  style: TextStyle(fontSize: AppFontSize.fontSize10),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 5),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: borderColor),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Column(
            children: [
              TextField(
                controller: provider.promptImageController,
                minLines: 4,
                maxLines: 6,
                decoration: InputDecoration(
                  hintText: 'Describe the image you want to create...',
                  hintStyle: TextStyle(
                    fontSize: AppFontSize.fontSize12,
                    color: Colors.black26,
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.all(12),
                ),
                style: TextStyle(fontSize: AppFontSize.fontSize12),
              ),
              const Divider(height: 1, color: borderColor),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    Expanded(
                      child: _dropdown(
                        value: provider.selectedStyle,
                        items: provider.styles,
                        onChanged: provider.updateStyle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _dropdown(
                        value: provider.selectedRatio,
                        items: provider.ratios,
                        onChanged: provider.updateRatio,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dropdown({
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F6F6),
        borderRadius: BorderRadius.circular(7),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: items.contains(value) ? value : items.first,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down, size: 15),
          style: TextStyle(
            fontSize: AppFontSize.fontSize10,
            color: Colors.black87,
          ),
          items: items.map((item) {
            return DropdownMenuItem<String>(
              value: item,
              child: Text(item, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Future<void> _generate(BuildContext context, AiHubProvider provider) async {
    if (provider.isGeneratingImage) return;
    FocusScope.of(context).unfocus();
    // Credits finished -> plan screen. (GENERATE and REGENERATE both use this.)
    if (!await ensureAiCredits(context, provider)) return;
    final success = await provider.generateImage();

    if (!context.mounted) return;

    if (!success && provider.errorMessage != null) {
      AppToast.show(context, provider.errorMessage!, type: ToastType.error);
    }
  }

  Widget _credits(AiHubProvider provider) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Image.asset("assets/images/magicpen.png", width: 18, height: 18),
        const SizedBox(width: 6),
        AppText(
          '${provider.availableCredits} AI Credits Available  ',
          style: TextStyle(
            fontSize: AppFontSize.fontSize13,
            fontWeight: FontWeight.w400,
            color: AppColors.appBlack,
          ),
        ),
        AppText(
          '${provider.creditsPerImage} credits per image',
          style: TextStyle(
            fontSize: AppFontSize.fontSize13,
            fontWeight: FontWeight.w400,
            color: AppColors.appRed,
          ),
        ),
      ],
    );
  }

  Widget _imageResult(AiHubProvider provider) {
    final ratio = provider.selectedRatio == '16:9'
        ? 16 / 9
        : provider.selectedRatio == '9:16'
        ? 9 / 16
        : provider.selectedRatio == '4:3'
        ? 4 / 3
        : 1.0;

    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(15),
      ),
      child: provider.isGeneratingImage
          ? const SizedBox(
        height: 220,
        child: Center(child: CircularProgressIndicator(color: accent)),
      )
          : provider.hasGeneratedImage
          ? ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: AspectRatio(
          aspectRatio: ratio,
          child: Image.network(
            provider.generatedImageUrl!,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) {
              return const Center(
                child: Icon(Icons.broken_image_outlined, size: 40),
              );
            },
          ),
        ),
      )
          : SizedBox(
        height: 200,
        child: Center(
          child: AppText(
            'Your generated image will appear here.',
            style: TextStyle(
              fontSize: AppFontSize.fontSize10,
              color: Colors.black38,
            ),
          ),
        ),
      ),
    );
  }

  Widget _tag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEDF1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text, style: TextStyle(fontSize: AppFontSize.fontSize10)),
    );
  }

  Future<void> _downloadImage(
      BuildContext context,
      AiHubProvider provider,
      ) async {
    final url = provider.generatedImageUrl;
    if (url == null || url.isEmpty) return;

    // keep the overlay, context may be gone after the download
    final overlay = Overlay.of(context, rootOverlay: true);

    try {
      if (!await Gal.hasAccess(toAlbum: true) &&
          !await Gal.requestAccess(toAlbum: true)) {
        AppToast.showOn(
          overlay,
          'Gallery permission is required',
          type: ToastType.error,
        );
        return;
      }

      AppToast.showOn(overlay, 'Downloading image...');

      final response = await http.get(Uri.parse(url));

      if (response.statusCode != 200) {
        throw Exception('Image download failed');
      }

      await Gal.putImageBytes(
        response.bodyBytes,
        album: 'MMB',
        name: 'ai_hub_${DateTime.now().millisecondsSinceEpoch}',
      );

      AppToast.showOn(
        overlay,
        'Image saved to gallery',
        type: ToastType.success,
      );
    } catch (e) {
      debugPrint('Download error: $e');
      AppToast.showOn(overlay, 'Download failed', type: ToastType.error);
    }
  }
}