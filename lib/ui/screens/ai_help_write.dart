import 'package:flutter/material.dart';
import 'package:mmb_app/ui/screens/widget/ai_color_theme.dart';
import 'package:flutter/services.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:provider/provider.dart';
import 'package:mmb_app/component/ai_app_bar.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/network/provider/ai_hub_provider.dart';
import 'package:mmb_app/ui/screens/widget/ai_design_widget.dart';
import 'package:mmb_app/ui/screens/widget/ai_credit_gate.dart';
import 'package:mmb_app/ui/screens/widget/ai_fab.dart';
import 'package:mmb_app/ui/screens/widget/ai_top_up_sheet.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';

/// AI text generator. ADD TEXT pops the page with the generated text:
///   final text = await Navigator.push<String>(context, MaterialPageRoute(
///       builder: (_) => const AiHelpMeWritePage()));
class AiHelpMeWritePage extends StatelessWidget {
  const AiHelpMeWritePage({super.key, this.fromEditor = true});

  /// true: opened from the template editor -> "ADD TEXT" button is shown.
  final bool fromEditor;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AiHubProvider(),
      child: _AiHelpMeWriteView(fromEditor: fromEditor),
    );
  }
}

class _AiHelpMeWriteView extends StatefulWidget {
  const _AiHelpMeWriteView({this.fromEditor = true});

  final bool fromEditor;

  @override
  State<_AiHelpMeWriteView> createState() => _AiHelpMeWriteViewState();
}

class _AiHelpMeWriteViewState extends State<_AiHelpMeWriteView> with AiThemeColors<_AiHelpMeWriteView> {
  /// Must match the API: friendly, professional, festive, bold, funny.
  static const List<String> _tones = [
    'Professional',
    'Friendly',
    'Festive',
    'Bold',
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

  /// true while the request was started by the Refine button, so only the
  /// Refine button shows its small loader (the bottom button stays normal).
  bool _refining = false;

  @override
  void dispose() {
    _promptCtrl.dispose();
    _refineCtrl.dispose();
    super.dispose();
  }

  String get _toneLabel => _tone ?? 'Professional';

  /// Calls the provider (API). [refine] = "This but..." instruction.
  Future<void> _generate({String? refine}) async {
    final provider = context.read<AiHubProvider>();
    if (provider.isHelpGenerating) return;

    // On the result screen (RE GENERATE / Refine) the input field is not
    // visible, so reuse the prompt that produced the current result.
    final typed = _promptCtrl.text.trim();
    final text = typed.isNotEmpty
        ? typed
        : (_showResult ? _usedPrompt.trim() : '');
    if (text.isEmpty) {
      AppToast.show(
        context,
        'Please enter what to write.',
        type: ToastType.error,
      );
      return;
    }
    FocusScope.of(context).unfocus();

    // Credits finished -> top up sheet.
    if (!await ensureAiCredits(context, provider) || !mounted) return;

    setState(() {
      _usedPrompt = text;
      _showResult = true;
      _refining = refine != null;
    });

    final ok = await provider.generateHelpText(
      prompt: text,
      toneName: _tone,
      languageName: _language,
      refine: refine,
    );
    if (!mounted) return;

    // A newer request already started -> nothing to do here.
    if (provider.isHelpGenerating) return;

    setState(() => _refining = false);

    // Clear the refine box only when the refine really worked.
    if (ok && refine != null) _refineCtrl.clear();

    if (ok) return;

    final err = provider.helpErrorMessage;
    if (err != null) {
      AppToast.show(context, err, type: ToastType.error);
    }
    // nothing generated yet -> back to the input screen
    if (provider.helpResult.isEmpty) setState(() => _showResult = false);
  }

  /// ADD TEXT: closes the page and gives the text to the template editor.
  void _addText() {
    final text = context.read<AiHubProvider>().helpResult.trim();
    if (text.isEmpty) return;
    Navigator.pop(context, text);
  }

  void _onBack() {
    if (_showResult) {
      context.read<AiHubProvider>().cancelHelpText();
      setState(() {
        _showResult = false;
        _refining = false;
      });
    } else {
      Navigator.maybePop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    syncTheme();
    final provider = context.watch<AiHubProvider>();

    return PopScope(
      canPop: !_showResult,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        backgroundColor: dkBg,
        appBar: BackAppBar(
          title: 'HELP ME TO WRITE',
          onBack: _onBack,
          trailing: _creditsBadge(provider),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: _fab(provider),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, kAiFabSpace),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(),
                const SizedBox(height: 16),
                _showResult ? _resultView(provider) : _inputView(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ───────────────────────── floating buttons ─────────────────────────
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

  /// The generate button while the text is being written: same red button,
  /// with a loader inside. No CANCEL.
  Widget _generatingFab() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        height: 48,
        width: double.infinity,
        decoration: BoxDecoration(
          color: AiColors.accent,
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        child: const SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2.4,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _fab(AiHubProvider provider) {
    // Credits finished -> the credit buttons become GET CREDITS.
    final noCredits = provider.hasNoCredits;

    // 1. input: GENERATE (faded until something is typed)
    if (!_showResult) {
      return ValueListenableBuilder<TextEditingValue>(
        valueListenable: _promptCtrl,
        builder: (_, value, __) => AiFabBar(
          children: [
            if (noCredits)
              AiFab(
                label: 'GET CREDITS',
                onTap: () => getAiCredits(context, provider),
              )
            else
              AiFab(
                label: 'GENERATE',
                creditText: '1 Credit',
                enabled: value.text.trim().isNotEmpty,
                onTap: () => _generate(),
              ),
          ],
        ),
      );
    }

    // 2. writing (first generate / RE GENERATE): the button shows a loader.
    //    While Refine is running the Refine button has its own loader.
    if (provider.isHelpGenerating && !_refining) {
      return _generatingFab();
    }

    final busy = provider.isHelpGenerating; // refine running

    // 3. result: NEW PROMPT + RE GENERATE (+ ADD TEXT from the editor)
    return AiFabBar(
      children: [
        AiFab(
          label: 'NEW PROMPT',
          outlined: true,
          neutral: true,
          onTap: () {
            context.read<AiHubProvider>().cancelHelpText();
            _promptCtrl.clear();
            setState(() {
              _showResult = false;
              _refining = false;
            });
          },
        ),
        if (noCredits)
          AiFab(
            label: 'GET CREDITS',
            onTap: () => getAiCredits(context, provider),
          )
        else
          AiFab(
            label: 'RE GENERATE',
            creditText: '1 Credit',
            outlined: true,
            enabled: !busy,
            onTap: () => _generate(),
          ),
        if (widget.fromEditor)
          AiFab(
            label: 'ADD TEXT',
            enabled: provider.helpResult.trim().isNotEmpty && !busy,
            onTap: _addText,
          ),
      ],
    );
  }

  // ───────────────────────── common header ─────────────────────────

  Widget _header() {
    return Row(
      children: [
        Image.asset('assets/images/translate.png', width: 52, height: 52),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: dkF(const Color(0xFFF5F5F5)),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: AppText(
                  'AI Content Generator',
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize10,
                    color: dkB54,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              AppText(
                'CREATE SOCIAL MEDIA CONTENT IN SECONDS',
                style: TextStyle(color: dkB87,
                  fontSize: AppFontSize.fontSize13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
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
                style: TextStyle(color: dkB87,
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
                  color: dkB54,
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
            color: dkSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: dkPinkLine(AiColors.pinkBorder)),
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
                  style: TextStyle(color: dkB87, fontSize: AppFontSize.fontSize16),
                  decoration: InputDecoration(
                    counterText: '',
                    isDense: true,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    hintText:
                    "e.g. A catchy headline for my coffee shop's weekend offer",
                    hintStyle: TextStyle(
                      fontSize: AppFontSize.fontSize16,
                      color: dkB45,
                    ),
                  ),
                ),
              ),
              /*    Row(
                children: [
                  _plusMenu(),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => _generate(),
                    child: Container(
                      height: 36,
                      width: 36,
                      decoration: const BoxDecoration(
                        color: dkF(const Color(0xFFE3E3E3)),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.arrow_forward,
                        size: 18,
                        color: dkB54,
                      ),
                    ),
                  ),
                ],
              ),*/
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
          style: TextStyle(color: dkB87,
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
                borderColor: dkPinkLine(AiColors.pinkBorder),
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
        const AiDisclaimer(),
      ],
    );
  }

  Widget _plusMenu() {
    return PopupMenuButton<String>(
      color: dkSurface,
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
                style: TextStyle(color: dkB87, fontSize: AppFontSize.fontSize12),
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
                style: TextStyle(color: dkB87, fontSize: AppFontSize.fontSize12),
              ),
            ],
          ),
        ),
      ],
      child: Container(
        height: 36,
        width: 36,
        decoration: BoxDecoration(
          color: dkF(const Color(0xFFE3E3E3)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(Icons.add, size: 20, color: dkB54),
      ),
    );
  }

  // ───────────────────────── screen 2 : writing / result ─────────────────────────

  /// Refine button (below the "This but..." box). While the refine request
  /// runs it shows a small loader and ignores taps.
  Widget _refineButton(AiHubProvider provider) {
    final refining = provider.isHelpGenerating && _refining;

    if (refining) {
      return Container(
        width: 84,
        height: 36,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFBDBDBD)),
        ),
        alignment: Alignment.center,
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: dkB87,
          ),
        ),
      );
    }

    return SizedBox(
      width: 84,
      child: AiOutlinedButton(
        label: 'Refine',
        upperCase: false,
        height: 36,
        color: dkB87,
        borderColor: const Color(0xFFBDBDBD),
        fontSize: AppFontSize.fontSize14,
        onTap: () {
          if (provider.isHelpGenerating) return;
          final r = _refineCtrl.text.trim();
          if (r.isEmpty) {
            AppToast.show(
              context,
              'Type what to change.',
              type: ToastType.error,
            );
            return;
          }
          _generate(refine: r);
        },
      ),
    );
  }

  Widget _resultView(AiHubProvider provider) {
    final loading = provider.isHelpGenerating;
    final result = provider.helpResult;

    // first request still running -> skeleton
    if (loading && result.isEmpty) return _loadingView();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (provider.hasNoCredits) ...[
          _outOfCreditsBanner(provider),
          const SizedBox(height: 12),
        ],
        _promptRow(showEdit: true),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: dkSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: dkPinkLine(AiColors.pinkBorder)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppText(
                result,
                style: TextStyle(
                  fontSize: AppFontSize.fontSize16,
                  color: dkB54,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 28),
              Align(
                alignment: Alignment.centerRight,
                child: GestureDetector(
                  onTap: () async {
                    if (result.isEmpty) return;
                    await Clipboard.setData(ClipboardData(text: result));
                    if (mounted) {
                      AppToast.show(
                        context,
                        'Content copied',
                        type: ToastType.success,
                      );
                    }
                  },
                  child: Container(
                    height: 36,
                    width: 36,
                    decoration: BoxDecoration(
                      color: dkF(const Color(0xFFE3E3E3)),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.copy_rounded,
                      size: 18,
                      color: dkB54,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: dkF(AiColors.fieldBg),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: TextField(
                  controller: _refineCtrl,
                  minLines: 2,
                  maxLines: 3,
                  style: TextStyle(color: dkB87, fontSize: AppFontSize.fontSize14),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: 'This but...',
                    hintStyle: TextStyle(
                      fontSize: AppFontSize.fontSize14,
                      color: dkB45,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Refine button now sits below the "This but..." box.
              Align(
                alignment: Alignment.centerLeft,
                child: _refineButton(provider),
              ),
            ],
          ),
        ),
        if (loading) ...[
          const SizedBox(height: 10),
          _writingText(),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            AiPill(
              label: _language ?? 'English',
              background: dkPinkFill(AiColors.pinkBg),
              borderColor: dkPinkLine(AiColors.pinkBorder),
            ),
            AiPill(
              label: _toneLabel,
              background: dkPinkFill(AiColors.pinkBg),
              borderColor: dkPinkLine(AiColors.pinkBorder),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const AiDisclaimer(),
      ],
    );
  }

  Widget _promptRow({required bool showEdit}) {
    return Row(
      children: [
        const Icon(Icons.edit_outlined, size: 16, color: AiColors.accent),
        const SizedBox(width: 6),
        Expanded(
          child: AppText(
            _usedPrompt,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: dkB87,
              fontSize: AppFontSize.fontSize16,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
        if (showEdit)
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
    );
  }

  /// Skeleton shown while the first result is being written.
  Widget _loadingView() {
    Widget bar(double factor) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: factor,
      child: Container(
        height: 8,
        decoration: BoxDecoration(
          color: dkF(const Color(0xFFEDEDED)),
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _promptRow(showEdit: false),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: dkSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: dkPinkLine(AiColors.pinkBorder)),
          ),
          child: Column(
            children: [
              bar(1),
              const SizedBox(height: 12),
              bar(1),
              const SizedBox(height: 12),
              bar(.6),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _writingText(),
        const SizedBox(height: 24),
        const AiDisclaimer(),
      ],
    );
  }

  Widget _writingText() {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: 'Writing your content... ',
            style: TextStyle(
              fontSize: AppFontSize.fontSize12,
              fontWeight: FontWeight.w500,
              color: dkB87,
            ),
          ),
          TextSpan(
            text: 'This takes a few seconds.',
            style: TextStyle(
              fontSize: AppFontSize.fontSize12,
              color: dkB54,
            ),
          ),
        ],
      ),
    );
  }

  /// Shown on the result screen when the balance is finished.
  Widget _outOfCreditsBanner(AiHubProvider provider) {
    return GestureDetector(
      onTap: () async {
        final bought = await AiTopUp.show(context);
        if (bought && mounted) provider.loadCredits();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF3CD),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(
                Icons.error_outline,
                size: 14,
                color: Color(0xFFEE1F25),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText(
                    'You are out of credits',
                    style: TextStyle(color: Colors.black87,
                      fontSize: AppFontSize.fontSize12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  AppText(
                    'Generating uses 1 credit. Tap to get more credits and continue.',
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize11,
                      color: Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}