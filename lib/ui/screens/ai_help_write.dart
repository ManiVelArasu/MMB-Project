import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mmb_app/component/ai_app_bar.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/network/provider/ai_hub_provider.dart';
import 'package:mmb_app/ui/screens/widget/ai_design_widget.dart';
import 'package:mmb_app/ui/screens/widget/ai_credit_gate.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';



/// AI text generator. INSERT pops the page with the generated text:
///   final text = await Navigator.push<String>(context, MaterialPageRoute(
///       builder: (_) => const AiHelpMeWritePage()));
class AiHelpMeWritePage extends StatelessWidget {
  const AiHelpMeWritePage({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AiHubProvider(),
      child: const _AiHelpMeWriteView(),
    );
  }
}

class _AiHelpMeWriteView extends StatefulWidget {
  const _AiHelpMeWriteView();

  @override
  State<_AiHelpMeWriteView> createState() => _AiHelpMeWriteViewState();
}

class _AiHelpMeWriteViewState extends State<_AiHelpMeWriteView> {
  static const List<String> _tones = [
    'Professional',
    'Friendly',
    'Energetic',
    'Calm',
    'Promotional',
    'Funny',
  ];
  static const List<String> _languages = ['English', 'Tamil', 'Hindi'];
  static const List<String> _ideas = [
    'Weekend offer headline',
    'Festival wishes',
    'Product launch caption',
  ];

  final TextEditingController _promptCtrl = TextEditingController();
  final TextEditingController _refineCtrl = TextEditingController();
  String? _tone;
  String? _language;
  bool _showResult = false;
  String _usedPrompt = '';

  @override
  void dispose() {
    _promptCtrl.dispose();
    _refineCtrl.dispose();
    super.dispose();
  }

  String get _toneLabel => _tone ?? 'Promotional';

  /// Calls the provider (API). [refine] = "This but..." instruction.
  Future<void> _generate({String? refine}) async {
    final provider = context.read<AiHubProvider>();
    if (provider.isHelpGenerating) return;

    final text = _promptCtrl.text.trim();
    if (text.isEmpty) {
      AppToast.show(
        context,
        'Please enter what to write.',
        type: ToastType.error,
      );
      return;
    }
    FocusScope.of(context).unfocus();

    // Credits finished -> plan screen.
    if (!await ensureAiCredits(context, provider) || !mounted) return;
    // Cleared only now, so the typed text stays if there were no credits.
    if (refine != null) _refineCtrl.clear();

    setState(() {
      _usedPrompt = text;
      _showResult = true;
    });

    final ok = await provider.generateHelpText(
      prompt: text,
      toneName: _tone,
      languageName: _language,
      refine: refine,
    );
    if (!mounted || ok) return;

    final err = provider.helpErrorMessage;
    if (err != null) {
      AppToast.show(context, err, type: ToastType.error);
    }
    // nothing generated yet -> back to the input screen
    if (provider.helpResult.isEmpty) setState(() => _showResult = false);
  }

  void _insert() {
    final result = context.read<AiHubProvider>().helpResult;
    if (result.isEmpty) return;
    Navigator.pop(context, result); // template editor gets this text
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
          title: 'HELP ME TO WRITE',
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
        Row(
          children: [
            Expanded(
              child: AppText(
                'What should we write?',
                style: TextStyle(
                  fontSize: AppFontSize.fontSize16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _promptCtrl,
              builder: (_, value, __) => AppText(
                '${value.text.length}/300',
                style: TextStyle(
                  fontSize: AppFontSize.fontSize16,
                  color: Colors.black54,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          height: 200,
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AiColors.pinkBorder),
          ),
          child: Column(
            children: [
              Expanded(
                child: TextField(
                  controller: _promptCtrl,
                  maxLength: 300,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  style: TextStyle(fontSize: AppFontSize.fontSize16),
                  decoration: InputDecoration(
                    counterText: '',
                    isDense: true,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    hintText:
                    "e.g. A catchy headline for my coffee shop's weekend offer",
                    hintStyle: TextStyle(
                      fontSize: AppFontSize.fontSize16,
                      color: Colors.black45,
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  _plusMenu(),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => _generate(),
                    child: Container(
                      height: 36,
                      width: 36,
                      decoration: const BoxDecoration(
                        color: Color(0xFFE3E3E3),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.arrow_forward,
                        size: 18,
                        color: Colors.black54,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: AiDropdown(
                hint: 'Tone',
                value: _tone,
                items: _tones,
                onChanged: (v) => setState(() => _tone = v),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AiDropdown(
                hint: 'Language',
                value: _language,
                items: _languages,
                onChanged: (v) => setState(() => _language = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        AppText(
          'Need ideas?',
          style: TextStyle(
            fontSize: AppFontSize.fontSize14,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final idea in _ideas)
              AiPill(
                label: idea,
                borderColor: AiColors.pinkBorder,
                onTap: () {
                  _promptCtrl.text = idea;
                  _promptCtrl.selection = TextSelection.collapsed(
                    offset: idea.length,
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: 24),
        AiPrimaryButton(
          label: 'GENERATE',
          subTitle: '1 Credit',
          icon: 'assets/images/star.png',
          onTap: () => _generate(),
        ),
        const SizedBox(height: 12),
        const AiDisclaimer(),
      ],
    );
  }

  Widget _plusMenu() {
    return PopupMenuButton<String>(
      color: Colors.white,
      elevation: 6,
      offset: const Offset(0, -96),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (_) {
        // TODO: USE THE TEMPLATE / UPLOAD
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'template',
          height: 38,
          child: Row(
            children: [
              const Icon(Icons.dashboard_customize, size: 16),
              const SizedBox(width: 8),
              AppText(
                'USE THE TEMPLATE',
                style: TextStyle(fontSize: AppFontSize.fontSize12),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'upload',
          height: 38,
          child: Row(
            children: [
              const Icon(Icons.add_box, size: 16),
              const SizedBox(width: 8),
              AppText(
                'UPLOAD',
                style: TextStyle(fontSize: AppFontSize.fontSize12),
              ),
            ],
          ),
        ),
      ],
      child: Container(
        height: 36,
        width: 36,
        decoration: BoxDecoration(
          color: const Color(0xFFE3E3E3),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Icon(Icons.add, size: 20, color: Colors.black54),
      ),
    );
  }

  // ───────────────────────── screen 2 : result ─────────────────────────

  Widget _resultView() {
    final provider = context.watch<AiHubProvider>();
    final loading = provider.isHelpGenerating;
    final result = provider.helpResult;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.edit_outlined, size: 16, color: AiColors.accent),
            const SizedBox(width: 6),
            Expanded(
              child: AppText(
                _usedPrompt,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AppFontSize.fontSize16,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
            GestureDetector(
              onTap: () => setState(() => _showResult = false),
              child: AppText(
                'EDIT',
                style: TextStyle(
                  fontSize: AppFontSize.fontSize16,
                  fontWeight: FontWeight.w700,
                  color: AiColors.accent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AiColors.pinkBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (loading && result.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  ),
                )
              else
                AppText(
                  result,
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize16,
                    color: Colors.black54,
                    height: 1.4,
                  ),
                ),
              const SizedBox(height: 28),
              Row(
                children: [
                  SizedBox(
                    width: 84,
                    child: AiOutlinedButton(
                      label: 'Refine',
                      upperCase: false,
                      height: 36,
                      color: Colors.black87,
                      borderColor: const Color(0xFFBDBDBD),
                      fontSize: AppFontSize.fontSize14,
                      onTap: () {
                        final r = _refineCtrl.text.trim();
                        if (r.isEmpty) {
                          AppToast.show(context, 'Type what to change.',
                              type: ToastType.error);
                          return;
                        }
                        _generate(refine: r);
                      },
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () async {
                      if (result.isEmpty) return;
                      await Clipboard.setData(ClipboardData(text: result));
                      if (mounted) {
                        AppToast.show(context, 'Content copied',
                            type: ToastType.success);
                      }
                    },
                    child: Container(
                      height: 36,
                      width: 36,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE3E3E3),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.copy_rounded,
                        size: 18,
                        color: Colors.black54,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 84,
                    child: AiPrimaryButton(
                      label: 'INSERT',
                      height: 36,
                      onTap: _insert,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: AiColors.fieldBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: TextField(
                  controller: _refineCtrl,
                  minLines: 2,
                  maxLines: 3,
                  style: TextStyle(fontSize: AppFontSize.fontSize14),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: 'This but...',
                    hintStyle: TextStyle(
                      fontSize: AppFontSize.fontSize14,
                      color: Colors.black45,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            AiPill(
              label: _language ?? 'English',
              background: AiColors.pinkBg,
              borderColor: AiColors.pinkBorder,
            ),
            AiPill(
              label: _toneLabel,
              background: AiColors.pinkBg,
              borderColor: AiColors.pinkBorder,
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: AiOutlinedButton(
                label: 'NEW PROMPT',
                height: 42,
                color: Colors.black87,
                borderColor: const Color(0xFF8A8A8A),
                onTap: () {
                  _promptCtrl.clear();
                  setState(() => _showResult = false);
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AiOutlinedButton(
                label: 'RE GENERATE',
                subTitle: '1 Credit',
                height: 42,
                onTap: () => _generate(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const AiDisclaimer(),
      ],
    );
  }
}