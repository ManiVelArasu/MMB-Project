import 'package:mmb_app/component/app_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mmb_app/component/appbar_widget.dart';
import 'package:mmb_app/ui/screens/widget/ai_credit_gate.dart';
import 'package:provider/provider.dart';

import '../../component/custom_widget.dart';
import '../../network/provider/ai_hub_provider.dart';
import '../../utils/theme/app.fonts.dart';

const Color _red = Color(0xFFF5222D);
const Color _border = Color(0xFFFFDCDD);
const Color _softRed = Color(0xFFFFE8E8);
const Color _muted = Color(0xFF777777);

class ContentGeneratorScreen extends StatelessWidget {
  const ContentGeneratorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ContentGeneratorView();
  }
}

class ContentGeneratorView extends StatelessWidget {
  const ContentGeneratorView({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AiHubProvider>(
      create: (_) => AiHubProvider(),
      child: const _ContentGeneratorBody(),
    );
  }
}

class _ContentGeneratorBody extends StatelessWidget {
  const _ContentGeneratorBody();
  @override
  Widget build(BuildContext context) {
    return Consumer<AiHubProvider>(
      builder: (context, provider, child) {
        // உங்கள் existing Content Generator UI-ஐ இங்கே வைக்கவும்.
        return Scaffold(
          backgroundColor: Colors.white,
          appBar: CustomAppBar(
            showRightIcon: true,
            rightImage: "assets/images/content.png",
            badgeCount: null,
          ),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 22),
                    children: [
                      const SizedBox(height: 20),
                      _intro(),
                      const SizedBox(height: 18),
                      AppText(
                        'What do you need?',
                        style: TextStyle(
                          fontSize:AppFontSize.fontSize18,
                          fontWeight: FontWeight.w500,
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 34,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: provider.suggestions.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (context, index) {
                            final suggestion = provider.suggestions[index];
                            return InkWell(
                              onTap: () =>
                                  provider.selectSuggestion(suggestion),
                              borderRadius: BorderRadius.circular(18),
                              child: Container(
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 13,
                                ),
                                decoration: BoxDecoration(
                                  border: Border.all(color: _border),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: AppText(
                                  suggestion,
                                  maxLines: 1,
                                  style:  TextStyle(
                                    fontSize:AppFontSize.fontSize12,
                                    fontWeight: FontWeight.w400,
                                    color: Color(0xFF555555),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 13),
                      _promptBox(context, provider),
                      const SizedBox(height: 12),
                      // Credits finished -> GET CREDITS (balance from the
                      // credits API, reloaded after the top up sheet).
                      if (provider.hasNoCredits) ...[
                        _getCreditsButton(context, provider),
                        const SizedBox(height: 12),
                      ],
                      Text.rich(
                        TextSpan(
                          style: const TextStyle(
                            fontSize: 10.5,
                            height: 1.5,
                            color: Color(0xFF777777),
                          ),
                          children: [
                            TextSpan(
                              text:
                              'AI can make mistakes, please check for accuracy. See ',
                              style: TextStyle(
                                fontSize:AppFontSize.fontSize14,
                                fontWeight: FontWeight.w300,
                              ),
                            ),
                            TextSpan(
                              text: 'terms',
                              style: TextStyle(
                                decoration: TextDecoration.underline,
                                fontSize:AppFontSize.fontSize14,
                                fontWeight: FontWeight.w300,
                              ),
                            ),
                            TextSpan(text: ' or share ', style: TextStyle(

                              fontSize:AppFontSize.fontSize14,
                              fontWeight: FontWeight.w300,
                            ),),
                            TextSpan(
                              text: 'feedback',
                              style: TextStyle(
                                decoration: TextDecoration.underline,
                                fontSize:AppFontSize.fontSize14,
                                fontWeight: FontWeight.w300,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Icons.auto_awesome, color: _red, size: 15),
                          const SizedBox(width: 9),
                          AppText(
                            '${provider.creditsAvailable} AI Credits Available',
                            style:  TextStyle(
                              fontSize:AppFontSize.fontSize14,
                              fontWeight: FontWeight.w400,


                            ),
                          ),
                          const SizedBox(width: 5),
                          AppText(
                            '${provider.creditsUsed} credits will be used',
                            style:  TextStyle(
                              fontSize:AppFontSize.fontSize14,
                              fontWeight: FontWeight.w300,
                              color: _red,
                            ),
                          ),
                        ],
                      ),
                      if (provider.errorMessage != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          provider.errorMessage!,
                          style: const TextStyle(color: _red, fontSize: 12),
                        ),
                      ],
                      if (provider.isGenerating) ...[
                        const SizedBox(height: 16),
                        const Center(
                          child: CircularProgressIndicator(
                            color: _red,
                            strokeWidth: 2.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Center(
                          child: Text(
                            'Generating your content...',
                            style: TextStyle(color: _muted, fontSize: 12),
                          ),
                        ),
                      ],
                      if (provider.hasGeneratedContent) ...[
                        const SizedBox(height: 20),
                        _resultCard(context, provider),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

Widget _intro() {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Container(
        width: 66,
        height: 66,
        decoration: BoxDecoration(
          color: const Color(0xFFF4E7FF),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Image.asset("assets/images/caption.png"),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: AppText(
          'Generate captions, promotional copy, taglines, product descriptions and social content tailored to your business.',
          style: TextStyle(
            color: Color(0xFF444444),
            fontSize:AppFontSize.fontSize14,
            fontWeight: FontWeight.w400,
            height: 1.45,
          ),
        ),
      ),
    ],
  );
}

Widget _promptBox(BuildContext context, AiHubProvider provider) {
  return Container(
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 9),
    decoration: BoxDecoration(
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(15),
    ),
    child: Column(
      children: [
        TextField(
          controller: provider.promptController,
          onChanged: provider.setPrompt,
          minLines: 4,
          maxLines: 5,
          textInputAction: TextInputAction.newline,
          style: const TextStyle(
            fontSize: 12,
            height: 1.35,
            color: Color(0xFF333333),
          ),
          decoration: const InputDecoration(
            border: InputBorder.none,
            hintText:
            'A premium coffee shop interior with warm lighting, modern furniture and a cup of cappuccino on the table',
            hintStyle: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: Color(0xFFBDBDBD),
            ),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        const Divider(color: Color(0xFFFFE6E6), height: 12),
        Row(
          children: [
            _dropdown(
              context,
              label: provider.tone,
              options: const [
                'Promotional',
                'Professional',
                'Friendly',
                'Funny',
                'Luxury',
                'Casual',
              ],
              onSelected: provider.setTone,
            ),
            const SizedBox(width: 9),
            _dropdown(
              context,
              label: provider.language,
              options: const ['English', 'Tamil', 'Hindi', 'Malayalam'],
              onSelected: provider.setLanguage,
            ),
            const Spacer(),
            Material(
              color: const Color(0xFFFFA0A5),
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: provider.isGenerating
                    ? null
                    : provider.hasNoCredits
                    ? () => getAiCredits(context, provider)
                    : () async {
                  FocusScope.of(context).unfocus();
                  await provider.generateContent();
                },
                child: SizedBox(
                  width: 27,
                  height: 27,
                  child: provider.isGenerating
                      ? const Padding(
                    padding: EdgeInsets.all(6),
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _red,
                    ),
                  )
                      : const Icon(
                    Icons.play_arrow_rounded,
                    color: _red,
                    size: 23,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

Widget _dropdown(
    BuildContext context, {
      required String label,
      required List<String> options,
      required ValueChanged<String> onSelected,
    }) {
  return PopupMenuButton<String>(
    onSelected: onSelected,
    color: Colors.white,
    elevation: 4,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    itemBuilder: (context) => options
        .map(
          (option) => PopupMenuItem<String>(
        value: option,
        child: Text(option, style: const TextStyle(fontSize: 12)),
      ),
    )
        .toList(),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7F7),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: Color(0xFF444444)),
          ),
          const SizedBox(width: 7),
          const Icon(
            Icons.keyboard_arrow_down,
            size: 16,
            color: Color(0xFF555555),
          ),
        ],
      ),
    ),
  );
}

Widget _resultCard(BuildContext context, AiHubProvider provider) {
  return Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF3F4),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            provider.generatedContent,
            style: const TextStyle(
              color: Color(0xFF4A4A4A),
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _tag(provider.tone == 'Tone' ? 'Promotional' : provider.tone),
            _tag(
              provider.language == 'Language' ? 'English' : provider.language,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _outlineButton(
                label: provider.hasNoCredits ? 'GET CREDITS' : 'REGENERATE',
                onTap: provider.isGenerating
                    ? null
                    : provider.hasNoCredits
                    ? () => getAiCredits(context, provider)
                    : () => provider.regenerateContent(),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _outlineButton(
                label: 'EDIT',
                onTap: () => _editContent(context, provider),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _solidButton(
                label: 'COPY',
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
            ),
          ],
        ),
      ],
    ),
  );
}

Widget _getCreditsButton(BuildContext context, AiHubProvider provider) {
  return SizedBox(
    width: double.infinity,
    height: 48,
    child: ElevatedButton(
      onPressed: () => getAiCredits(context, provider),
      style: ElevatedButton.styleFrom(
        backgroundColor: _red,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: const Text(
        'GET CREDITS',
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

Widget _tag(String label) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: const Color(0xFFFFE9EA),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Text(
      label,
      style: const TextStyle(fontSize: 10, color: Color(0xFF333333)),
    ),
  );
}

Widget _outlineButton({required String label, required VoidCallback? onTap}) {
  return SizedBox(
    height: 34,
    child: OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: _red,
        side: const BorderSide(color: _red),
        padding: const EdgeInsets.symmetric(horizontal: 5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
        ),
      ),
    ),
  );
}

Widget _solidButton({required String label, required VoidCallback onTap}) {
  return SizedBox(
    height: 34,
    child: ElevatedButton(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
        backgroundColor: _red,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

Future<void> _editContent(BuildContext context, AiHubProvider provider) async {
  final controller = TextEditingController(text: provider.generatedContent);

  final updated = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Edit content'),
      content: TextField(
        controller: controller,
        minLines: 4,
        maxLines: 8,
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          hintText: 'Edit your content',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(dialogContext, controller.text),
          child: const Text('SAVE'),
        ),
      ],
    ),
  );

  if (updated != null) {
    provider.updateGeneratedContent(updated);
  }
  controller.dispose();
}
