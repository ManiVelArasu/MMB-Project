import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mmb_app/component/ai_app_bar.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/ui/screens/widget/ai_design_widget.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';

/// DESIGN ONLY - no API. "Generate captions" just switches to the result design.
class AiCaptionPage extends StatefulWidget {
  const AiCaptionPage({super.key});

  @override
  State<AiCaptionPage> createState() => _AiCaptionPageState();
}

class _AiCaptionPageState extends State<AiCaptionPage> {
  static const List<String> _platforms = ['Instagram', 'WhatsApp', 'LinkedIn'];
  static const List<String> _tones = [
    'Enticing & Vibrant',
    'Professional',
    'Friendly',
    'Funny',
  ];
  static const List<String> _lengths = ['Short', 'Medium', 'Long'];
  static const List<String> _options = [
    'Auto-generate 5–8 hyper-relevant hashtags',
    'Include emojis for readability & visual breaks',
    'Include CTA with WhatsApp ordering link',
  ];

  // TODO: replace with the API result
  static const String _sampleCaption =
      'Ready to elevate your morning routine? ☕\n'
      'Our signature South Indian filter blend\n'
      'is now brewing at 20% off all week! Crafted\n'
      'from single-origin Chikmagalur\n'
      'beans.';
  static const String _sampleTags =
      '#BrewAndCo #FilterCoffeeLovers\n#MaduraiCoffee #MorningFuel';

  int _platformIndex = 0;
  String _tone = _tones.first;
  int _lengthIndex = 1;
  final List<bool> _checked = [true, true, false];
  bool _showResult = false;

  void _onBack() {
    if (_showResult) {
      setState(() => _showResult = false);
    } else {
      Navigator.maybePop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_showResult,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: BackAppBar(
          title: 'AI CAPTION',
          onBack: _onBack,
          trailing: const CreditsBadge(),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: _showResult ? _resultView() : _inputView(),
          ),
        ),
      ),
    );
  }

  // ───────────────────────── screen 1 : input ─────────────────────────

  Widget _inputView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AiColors.greyBg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppText(
                'Active Design Context Detected',
                style: TextStyle(
                  fontSize: AppFontSize.fontSize13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              AppText(
                'Title: "Fresh Brew Offer" • 20% Discount banner',
                style: TextStyle(
                  fontSize: AppFontSize.fontSize12,
                  color: Colors.black54,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _label('Target Platform'),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < _platforms.length; i++) ...[
                AiPill(
                  label: _platforms[i],
                  horizontal: 44,
                  vertical: 9,
                  fontSize: AppFontSize.fontSize13,
                  fontWeight: FontWeight.w600,
                  background: i == _platformIndex
                      ? AiColors.accent
                      : AiColors.greyBg,
                  textColor: i == _platformIndex
                      ? Colors.white
                      : Colors.black87,
                  onTap: () => setState(() => _platformIndex = i),
                ),
                const SizedBox(width: 10),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _label('Tone'),
                  const SizedBox(height: 8),
                  AiDropdown(
                    value: _tone,
                    items: _tones,
                    height: 40,
                    background: AiColors.greyBg,
                    onChanged: (v) => setState(() => _tone = v ?? _tone),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _label('Length'),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 40,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: AiSegmented(
                        options: _lengths,
                        selectedIndex: _lengthIndex,
                        onChanged: (i) => setState(() => _lengthIndex = i),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        for (var i = 0; i < _options.length; i++) ...[
          _checkRow(i),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 48),
        AiPrimaryButton(
          label: 'Generate captions • 1 credit',
          upperCase: false,
          iconData: Icons.edit_note,
          radius: 12,
          height: 48,
          onTap: () => setState(() => _showResult = true),
        ),
      ],
    );
  }

  Widget _label(String text) {
    return AppText(
      text,
      style: TextStyle(
        fontSize: AppFontSize.fontSize13,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _checkRow(int index) {
    final checked = _checked[index];

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _checked[index] = !checked),
      child: Row(
        children: [
          Container(
            height: 20,
            width: 20,
            decoration: BoxDecoration(
              color: checked ? AiColors.accent : Colors.white,
              borderRadius: BorderRadius.circular(3),
              border: Border.all(
                color: checked ? AiColors.accent : Colors.black54,
              ),
            ),
            child: checked
                ? const Icon(Icons.check, size: 14, color: Colors.white)
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: AppText(
              _options[index],
              style: TextStyle(
                fontSize: AppFontSize.fontSize13,
                color: Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── screen 2 : result ─────────────────────────

  Widget _resultView() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const AiDot(),
              const SizedBox(width: 8),
              Expanded(
                child: AppText(
                  'RESULT STATE',
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              AiPill(
                label: '${_platforms[_platformIndex]} Optimized',
                background: const Color(0xFFE9E9EB),
                textColor: Colors.black54,
                radius: 6,
                vertical: 3,
                horizontal: 10,
                fontSize: AppFontSize.fontSize11,
                fontWeight: FontWeight.w500,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AiColors.greyBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AiPill(
                      label: 'High Conversion',
                      background: AiColors.accent,
                      textColor: Colors.white,
                      radius: 4,
                      vertical: 4,
                      horizontal: 8,
                      fontSize: AppFontSize.fontSize11,
                      fontWeight: FontWeight.w600,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppText(
                        '212 / 1000 Chars',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: AppFontSize.fontSize11,
                          color: Colors.black54,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Clipboard.setData(
                        const ClipboardData(
                          text: '$_sampleCaption\n$_sampleTags',
                        ),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.copy_rounded,
                              size: 12,
                              color: AiColors.accent,
                            ),
                            const SizedBox(width: 4),
                            AppText(
                              'Copy',
                              style: TextStyle(
                                fontSize: AppFontSize.fontSize11,
                                fontWeight: FontWeight.w600,
                                color: AiColors.accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                AppText(
                  _sampleCaption,
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize14,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 10),
                AppText(
                  _sampleTags,
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize12,
                    color: AiColors.accent,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: AiPrimaryButton(
                  label: 'Publish',
                  upperCase: false,
                  iconData: Icons.file_upload_outlined,
                  radius: 10,
                  height: 46,
                  onTap: () {
                    // TODO: publish
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AiPrimaryButton(
                  label: 'More Variations',
                  upperCase: false,
                  radius: 10,
                  height: 46,
                  backgroundColor: AiColors.greyBg,
                  textColor: Colors.black87,
                  onTap: () {
                    // TODO: more variations
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
