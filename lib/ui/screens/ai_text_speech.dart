import 'package:flutter/material.dart';
import 'package:mmb_app/component/ai_app_bar.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/ui/screens/widget/ai_design_widget.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';



/// DESIGN ONLY - no API. "Generate audio" just switches to the result design.
class AiTextToSpeechPage extends StatefulWidget {
  const AiTextToSpeechPage({super.key});

  @override
  State<AiTextToSpeechPage> createState() => _AiTextToSpeechPageState();
}

class _Voice {
  const _Voice(this.name, this.tone);

  final String name;
  final String tone;
}

class _AiTextToSpeechPageState extends State<AiTextToSpeechPage> {
  static const List<String> _languages = ['English', 'Tamil', 'Hindi'];
  static const List<String> _styles = [
    'Energetic',
    'Calm',
    'Friendly',
    'Professional',
  ];
  static const List<String> _speeds = ['0.75×', '1.0× (Normal)', '1.25×'];
  static const List<_Voice> _voices = [
    _Voice('Arjun', 'Warm, Confident'),
    _Voice('Meera', 'Gentle, Narrative'),
    _Voice('Karthik', 'High Energy'),
    _Voice('Priya', 'Corporate, Crisp'),
  ];

  // TODO: replace with the API result
  static const String _sampleScript =
      'Start your morning with the pure aroma of freshly roasted beans. '
      'Brew & Co\nbrings authentic South Indian filter coffee straight to '
      'your desk.';

  static const List<double> _bars = [
    10, 18, 12, 26, 38, 22, 44, 30, 18, 40, 52, 34, 20, 30, 16, 24, 12, 22,
    32, 14, 26, 36, 18, 30, 12,
  ];

  final TextEditingController _textCtrl = TextEditingController();
  String _language = 'English';
  String _style = 'Energetic';
  int _speedIndex = 1;
  int _voiceIndex = 0;
  bool _showResult = false;
  bool _playing = true;

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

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
          title: 'TEXT TO SPEACH',
          onBack: _onBack,
          trailing: const CreditsBadge(),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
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
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              Expanded(
                child: AppText(
                  'VOICE SCRIPT TEXT',
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize13,
                    fontWeight: FontWeight.w500,
                    color: Colors.black87,
                  ),
                ),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _textCtrl,
                builder: (_, value, __) => AiPill(
                  label: '${value.text.length} / 1000 Chars',
                  background: AiColors.greyBg,
                  textColor: Colors.black54,
                  radius: 6,
                  vertical: 3,
                  horizontal: 10,
                  fontSize: AppFontSize.fontSize11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AiColors.pinkBorder),
          ),
          child: Column(
            children: [
              TextField(
                controller: _textCtrl,
                maxLength: 1000,
                minLines: 4,
                maxLines: 4,
                style: TextStyle(fontSize: AppFontSize.fontSize13),
                decoration: InputDecoration(
                  counterText: '',
                  isDense: true,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  hintText:
                  'A premium coffee shop interior with warm lighting, '
                      'modern furniture and a cup of cappuccino on the table',
                  hintStyle: TextStyle(
                    fontSize: AppFontSize.fontSize13,
                    color: Colors.black26,
                    height: 1.4,
                  ),
                ),
              ),
              const Divider(height: 20, color: AiColors.pinkBorder),
              Row(
                children: [
                  AiDropdown(
                    expanded: false,
                    height: 36,
                    value: _language,
                    items: _languages,
                    onChanged: (v) => setState(() => _language = v ?? _language),
                  ),
                  const SizedBox(width: 10),
                  AiDropdown(
                    expanded: false,
                    height: 36,
                    value: _style,
                    items: _styles,
                    onChanged: (v) => setState(() => _style = v ?? _style),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppText(
              'Pacing Speed',
              style: TextStyle(
                fontSize: AppFontSize.fontSize13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: AiSegmented(
                  options: _speeds,
                  selectedIndex: _speedIndex,
                  onChanged: (i) => setState(() => _speedIndex = i),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: AppText(
            'Voice Model & Tone',
            style: TextStyle(
              fontSize: AppFontSize.fontSize13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 2,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (var i = 0; i < _voices.length; i++) _voiceCard(i),
          ],
        ),
        const SizedBox(height: 22),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _textCtrl,
          builder: (_, value, __) => AiPrimaryButton(
            label: 'Generate audio • 2 credits',
            upperCase: false,
            iconData: Icons.mic_off_outlined,
            radius: 10,
            height: 48,
            enabled: value.text.trim().isNotEmpty,
            onTap: () => setState(() => _showResult = true),
          ),
        ),
      ],
    );
  }

  Widget _voiceCard(int index) {
    final voice = _voices[index];
    final selected = index == _voiceIndex;

    return GestureDetector(
      onTap: () => setState(() => _voiceIndex = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? AiColors.pinkBg : AiColors.greyBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AiColors.pinkBorder : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            Container(
              height: 30,
              width: 30,
              decoration: BoxDecoration(
                color: selected ? AiColors.accent : Colors.white,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.play_arrow_rounded,
                size: 18,
                color: selected ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText(
                    voice.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  AppText(
                    voice.tone,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize11,
                      color: Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
            if (selected) const AiDot(size: 8),
          ],
        ),
      ),
    );
  }

  // ───────────────────────── screen 2 : result ─────────────────────────

  Widget _resultView() {
    final voice = _voices[_voiceIndex];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              const AiDot(),
              const SizedBox(width: 8),
              Expanded(
                child: AppText(
                  'RESULT',
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              AiPill(
                label: '44.1 kHz WAV ready',
                background: AiColors.pinkBg,
                borderColor: AiColors.pinkBorder,
                textColor: AiColors.accent,
                radius: 6,
                vertical: 3,
                horizontal: 10,
                fontSize: AppFontSize.fontSize11,
                fontWeight: FontWeight.w500,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AiColors.greyBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AiColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const AiDot(size: 8),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppText(
                      '${voice.name} (${voice.tone})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AppFontSize.fontSize13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  AppText(
                    'Duration: 0:12.4s',
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize11,
                      color: Colors.black54,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _waveform(),
              const SizedBox(height: 14),
              Row(
                children: [
                  GestureDetector(
                    onTap: () => setState(() => _playing = !_playing),
                    child: Container(
                      height: 44,
                      width: 44,
                      decoration: const BoxDecoration(
                        color: AiColors.accent,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _playing ? Icons.pause : Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppText(
                          '0:04 / 0:12',
                          style: TextStyle(
                            fontSize: AppFontSize.fontSize13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        AppText(
                          'Pitch: Natural (+0 st)',
                          style: TextStyle(
                            fontSize: AppFontSize.fontSize11,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.replay_5, size: 22, color: Colors.black54),
                  const SizedBox(width: 14),
                  const Icon(Icons.forward_5, size: 22, color: Colors.black54),
                ],
              ),
            ],
          ),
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
              AppText(
                'VOICE SCRIPT RENDERED',
                style: TextStyle(
                  fontSize: AppFontSize.fontSize11,
                  fontWeight: FontWeight.w500,
                  color: Colors.black54,
                ),
              ),
              const SizedBox(height: 8),
              AppText(
                '“$_sampleScript”',
                style: TextStyle(
                  fontSize: AppFontSize.fontSize14,
                  fontStyle: FontStyle.italic,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 40),
        Row(
          children: [
            Expanded(
              child: AiPrimaryButton(
                label: 'Attach to Canvas Video',
                upperCase: false,
                iconData: Icons.record_voice_over_outlined,
                radius: 10,
                height: 48,
                onTap: () {
                  // TODO: attach to canvas video
                },
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 96,
              child: AiPrimaryButton(
                label: 'MP3',
                upperCase: false,
                iconData: Icons.download_outlined,
                radius: 10,
                height: 48,
                backgroundColor: AiColors.greyBg,
                textColor: Colors.black87,
                onTap: () {
                  // TODO: download MP3
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _waveform() {
    const playedBars = 13;

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (var i = 0; i < _bars.length; i++)
            Container(
              width: 4,
              height: _bars[i],
              decoration: BoxDecoration(
                color: i < playedBars
                    ? (_bars[i] > 20 ? AiColors.accent : const Color(0xFFF2A3A6))
                    : const Color(0xFFC9BEC0),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ],
      ),
    );
  }
}