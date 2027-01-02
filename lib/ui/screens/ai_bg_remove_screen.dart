import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mmb_app/ui/screens/widget/ai_color_theme.dart';
import 'package:mmb_app/component/ai_app_bar.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/global/native_picker.dart';
import 'package:mmb_app/network/provider/custom_theme_provider.dart';
import 'package:mmb_app/ui/screens/widget/ai_credit_gate.dart';
import 'package:mmb_app/ui/screens/widget/ai_fab.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:provider/provider.dart';
import '../../network/provider/ai_hub_provider.dart';
import '../../utils/theme/app.fonts.dart';

class AiRemoveBgPage extends StatelessWidget {
  const AiRemoveBgPage({
    super.key,
    this.startWithChangeForm = false,
    this.fromEditor = false,
  });

  /// true: opens the "Change Background" screen directly (AI Image tool).
  final bool startWithChangeForm;

  /// true: opened from the editor -> "ADD TO EDITOR" button is shown.
  final bool fromEditor;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AiHubProvider>(
      create: (_) => AiHubProvider()..loadAiOperations(),
      child: AiRemoveBgScreen(
        startWithChangeForm: startWithChangeForm,
        fromEditor: fromEditor,
      ),
    );
  }
}

class AiRemoveBgScreen extends StatefulWidget {
  const AiRemoveBgScreen({
    super.key,
    this.startWithChangeForm = false,
    this.fromEditor = false,
  });

  final bool startWithChangeForm;
  final bool fromEditor;

  @override
  State<AiRemoveBgScreen> createState() => _AiRemoveBgScreenState();
}

class _AiRemoveBgScreenState extends State<AiRemoveBgScreen> with AiThemeColors<AiRemoveBgScreen> {
  static const Color accent = Color(0xFFEE1F25);
  Color get borderColor => dkLine(const Color(0xFFE9E9E9));
  Color get pinkBorder => dkPinkLine(const Color(0xFFFFDDE0));
  Color get pinkBg => dkPinkFill(const Color(0xFFFFF1F2));
  Color get pinkPill => dkPinkFill(const Color(0xFFFFD9DC));

  // Credits shown on the "CHANGE BACKGROUND" button of the result screen.
  static const int _changeBgCredits = AiHubProvider.changeBgCredits;

  // Height of the upload / preview card.
  static const double _cardHeight = 300;

  static const List<String> _styles = [
    'Studio',
    'Outdoor',
    'Office',
    'Gradient',
    'Minimal',
  ];
  static const List<String> _ratios = ['1:1', '4:5', '9:16', '16:9'];

  late bool _showChangeForm = widget.startWithChangeForm;
  File? _changedImage; // result of the change-background API
  final TextEditingController _promptCtrl = TextEditingController();
  String _style = 'Studio';
  String _ratio = '1:1';
  String _usedPrompt = '';
  String _usedRatio = '1:1';

  // Result screen toggle: false = "Background Removed", true = "Original".
  bool _showOriginal = false;

  // true while the screen closes itself with a result (ADD TO EDITOR).
  // PopScope would otherwise block that pop on the "changed" step.
  bool _returning = false;

  @override
  void initState() {
    super.initState();
    // Rebuild so the floating button enables when text is typed.
    _promptCtrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _promptCtrl.dispose();
    super.dispose();
  }

  bool get _canCloseForm => _showChangeForm && !widget.startWithChangeForm;

  bool get _hasLocalStep => _canCloseForm || _changedImage != null;

  void _onBack() {
    if (_changedImage != null) {
      setState(() => _changedImage = null);
    } else if (_canCloseForm) {
      setState(() => _showChangeForm = false);
    } else {
      Navigator.pop(context);
    }
  }

  /// ADD TO EDITOR: close this screen and hand the image path to the editor.
  void _addToEditor(String path) {
    if (path.isEmpty) return;
    setState(() => _returning = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context, path);
    });
  }

  @override
  Widget build(BuildContext context) {
    syncTheme();
    return Consumer<AiHubProvider>(
      builder: (context, provider, _) {
        return PopScope(
          canPop: !_hasLocalStep || _returning,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _onBack();
          },
          child: Scaffold(
            backgroundColor: dkBg,
            appBar: BackAppBar(
              title: widget.startWithChangeForm ? 'MAGIC MEDIA' : 'REMOVE BG',
              onBack: _onBack,
              trailing: _creditsBadge(provider),
            ),
            floatingActionButtonLocation:
            FloatingActionButtonLocation.centerFloat,
            floatingActionButton: _fab(provider),
            body: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, kAiFabSpace),
                child: _body(context, provider),
              ),
            ),
          ),
        );
      },
    );
  }

  // ───────────────────────── floating buttons ─────────────────────────

  Widget _fab(AiHubProvider provider) {
    // Credits finished -> the credit buttons become GET CREDITS
    // (DOWNLOAD / ADD TO EDITOR stay, they cost nothing).
    final noBgCredits = provider.hasNoCredits;
    final noChangeCredits = provider.hasNoChangeBgCredits;

    // 5. changed result
    if (_changedImage != null) {
      final busy = provider.isChangingBg;
      return AiFabBar(
        children: [
          if (noChangeCredits && !busy)
            AiFab(
              label: 'GET CREDITS',
              onTap: () => getAiCredits(context, provider),
            )
          else
            AiFab(
              label: 'REGENERATE',
              creditText: '1 Credit',
              outlined: true,
              loading: busy,
              loadingText: provider.changeBgStatus,
              onTap: () {
                final image =
                    provider.removedBgImage ?? provider.selectedBgImage;
                if (image == null) return;
                _changeBackground(provider, image, _usedPrompt);
              },
            ),
          AiFab(
            label: 'DOWNLOAD',
            enabled: !busy,
            onTap: () => _downloadChanged(context, provider),
          ),
          if (widget.fromEditor)
            AiFab(
              label: 'ADD TO EDITOR',
              enabled: !busy,
              onTap: () => _addToEditor(_changedImage!.path),
            ),
        ],
      );
    }

    // 4. change background form: needs an image AND prompt text
    if (_showChangeForm) {
      final image = provider.removedBgImage ?? provider.selectedBgImage;
      final hasText = _promptCtrl.text.trim().isNotEmpty;
      return AiFabBar(
        perRow: 1,
        children: [
          if (noChangeCredits && !provider.isChangingBg)
            AiFab(
              label: 'GET CREDITS',
              onTap: () => getAiCredits(context, provider),
            )
          else
            AiFab(
              label: 'CHANGE BACKGROUND',
              creditText: '$_changeBgCredits Credits',
              enabled: image != null && hasText,
              loading: provider.isChangingBg,
              loadingText: provider.changeBgStatus,
              onTap: () {
                FocusScope.of(context).unfocus();
                if (image == null) return;
                _changeBackground(provider, image, _promptCtrl.text.trim());
              },
            ),
        ],
      );
    }

    // 3. background removed (buttons stacked, full width)
    if (provider.removedBgImage != null) {
      final result = provider.removedBgImage!;
      return AiFabBar(
        perRow: 1,
        children: [
          if (noChangeCredits)
            AiFab(
              label: 'GET CREDITS',
              onTap: () => getAiCredits(context, provider),
            )
          else
            AiFab(
              label: 'CHANGE BACKGROUND',
              creditText: '$_changeBgCredits Credits',
              outlined: true,
              onTap: () => setState(() {
                _promptCtrl.clear();
                _showChangeForm = true;
              }),
            ),
          AiFab(label: 'DOWNLOAD', onTap: () => _download(context, provider)),
          if (widget.fromEditor)
            AiFab(
              label: 'ADD TO EDITOR',
              onTap: () => _addToEditor(result.path),
            ),
        ],
      );
    }

    // 1 & 2. upload: faded until an image is picked
    return AiFabBar(
      perRow: 1,
      children: [
        if (noBgCredits && !provider.isRemovingBackground)
          AiFab(
            label: 'GET CREDITS',
            onTap: () => getAiCredits(context, provider),
          )
        else
          AiFab(
            label: 'REMOVE BACKGROUND',
            creditText: '${provider.bgCredits ?? 1} Credit',
            enabled: provider.selectedBgImage != null,
            loading: provider.isRemovingBackground,
            loadingText: provider.bgStatus,
            onTap: () => _removeBackground(provider),
          ),
      ],
    );
  }

  Widget _body(BuildContext context, AiHubProvider provider) {
    if (_changedImage != null) return _changedView(context, provider);
    if (_showChangeForm) return _changeFormView(context, provider);
    if (provider.removedBgImage != null) return _removedView(context, provider);
    return _uploadView(context, provider);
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
          Image.asset("assets/images/crown.png", width: 25, height: 25),
          const SizedBox(width: 4),
          AppText(
            '${provider.availableCredits} Credits',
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

  /// Icon + "Background Remover" pill + title, then a thin divider.
  Widget _header({
    String badge = 'Background Remover',
    String title = 'REMOVE IMAGE BACKGROUNDS\nINSTANTLY',
    String asset = 'assets/images/bg_remover.png',
    IconData icon = Icons.content_cut_rounded,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            // Put your header illustration at this path (falls back to an icon).
            Image.asset(
              asset,
              width: 64,
              height: 64,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAE8FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  color: Color(0xFF6C63FF),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: dkF(const Color(0xFFF3F3F3)),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: AppText(
                      badge,
                      style: TextStyle(
                        fontSize: AppFontSize.fontSize10,
                        color: dkB87,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  AppText(
                    title,
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize12,
                      fontWeight: FontWeight.w600,
                      color: dkBlack,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Divider(height: 1, color: dkF(const Color(0xFFF1F1F1))),
        const SizedBox(height: 16),
      ],
    );
  }

  // ───────────────────────── screen 1 & 2 : upload / selected ─────────────────────────

  Widget _uploadView(BuildContext context, AiHubProvider provider) {
    final image = provider.selectedBgImage;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(),
        if (image == null) ...[
          _uploadBox(context, provider),
          const SizedBox(height: 8),
          _tipBox(),
        ] else ...[
          _selectedImageCard(image),
          const SizedBox(height: 8),
          Center(
            child: GestureDetector(
              onTap: provider.clearBackgroundImage,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: pinkPill,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(
                      'Remove',
                      style: TextStyle(
                        fontSize: AppFontSize.fontSize13,
                        fontWeight: FontWeight.w500,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.close, size: 16, color: accent),
                  ],
                ),
              ),
            ),
          ),
        ],
        if (provider.bgErrorMessage != null) _errorText(provider.bgErrorMessage!),
      ],
    );
  }

  Future<void> _removeBackground(AiHubProvider provider) async {
    if (provider.isRemovingBackground) return;
    if (provider.selectedBgImage == null) return;
    // Credits finished -> plan screen.
    if (!await ensureAiCredits(context, provider) || !mounted) return;
    setState(() => _showOriginal = false);
    await provider.removeImageBackground();
  }

  Widget _tipBox() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        border: Border.all(color: pinkBorder),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'Tip: ',
              style: TextStyle(
                fontSize: AppFontSize.fontSize10,
                fontWeight: FontWeight.w700,
                color: dkB87,
              ),
            ),
            TextSpan(
              text:
              'Photos where the product is well lit and clearly in focus '
                  'give cleaner edges.',
              style: TextStyle(
                fontSize: AppFontSize.fontSize10,
                color: dkB54,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _uploadBox(
      BuildContext context,
      AiHubProvider provider, {
        String title = 'Drag & drop your image',
        double height = _cardHeight,
      }) {
    return InkWell(
      onTap: () => _showImagePicker(context, provider),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: dkSurface,
          border: Border.all(color: pinkBorder),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              'assets/images/bg_remove_image.png',
              height: 28,
              width: 28,
            ),
            const SizedBox(height: 14),
            AppText(
              title,
              style: TextStyle(
                fontSize: AppFontSize.fontSize13,
                fontWeight: FontWeight.w600,
                color: dkBlack,
              ),
            ),
            const SizedBox(height: 6),
            AppText(
              'or click to Upload Image · JPG, PNG,\nWEBP up to 10MB',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: dkB26,
                fontSize: AppFontSize.fontSize11,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _selectedImageCard(File image) {
    return Container(
      height: _cardHeight,
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: dkSurface,
        border: Border.all(color: pinkBorder),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Center(child: Image.file(image, fit: BoxFit.contain)),
    );
  }

  // ───────────────────────── screen 3 : background removed ─────────────────────────

  Widget _removedView(BuildContext context, AiHubProvider provider) {
    final File result = provider.removedBgImage!;
    final File? original = provider.selectedBgImage;
    final showOriginal = _showOriginal && original != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(),
        _resultToggle(),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: _cardHeight,
            decoration: BoxDecoration(
              border: Border.all(color: borderColor),
              borderRadius: BorderRadius.circular(12),
            ),
            child: showOriginal
                ? Padding(
              padding: const EdgeInsets.all(12),
              child: Image.file(original, fit: BoxFit.contain),
            )
                : CustomPaint(
              painter: _CheckerPainter(),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Image.file(result, fit: BoxFit.contain),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFFCFEBC9),
            borderRadius: BorderRadius.circular(6),
          ),
          child: AppText(
            'Saved to your Uploads, under AI generated',
            style: TextStyle(
              fontSize: AppFontSize.fontSize10,
              color: const Color(0xFF2E7D32),
            ),
          ),
        ),
      ],
    );
  }

  /// "Original | Background Removed" switch.
  Widget _resultToggle() {
    Widget tab(String label, bool selected, VoidCallback onTap) {
      return Expanded(
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? dkChipOn : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              boxShadow: selected
                  ? const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 3,
                  offset: Offset(0, 1),
                ),
              ]
                  : null,
            ),
            child: AppText(
              label,
              style: TextStyle(
                fontSize: AppFontSize.fontSize10,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? accent : dkB54,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: dkF(const Color(0xFFF1F1F1)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          tab('Original', _showOriginal, () {
            setState(() => _showOriginal = true);
          }),
          tab('Background Removed', !_showOriginal, () {
            setState(() => _showOriginal = false);
          }),
        ],
      ),
    );
  }

  Future<void> _download(BuildContext context, AiHubProvider provider) async {
    final overlay = Overlay.of(context, rootOverlay: true);
    final saved = await provider.downloadRemovedBackground();
    AppToast.showOn(
      overlay,
      saved ? 'Image saved to gallery' : 'Failed to save image',
      type: saved ? ToastType.success : ToastType.error,
    );
  }

  // ───────────────────────── screen 4 : change background form ─────────────────────────

  /// Header used by the "Change Background" form and its result.
  Widget _productHeader() => _header(
    badge: 'AI Product Background',
    title: 'CREATE PROFESSIONAL PRODUCT\nBACKGROUNDS',
    // Put your header illustration at this path (falls back to an icon).
    asset: 'assets/images/magic_media.png',
    icon: Icons.photo_filter_rounded,
  );

  Widget _changeFormView(BuildContext context, AiHubProvider provider) {
    // BG removed image first; a newly picked image if the old one was closed.
    final File? image = provider.removedBgImage ?? provider.selectedBgImage;
    // The chip shows the file the user picked, not the temp result file.
    final File? named = provider.selectedBgImage ?? image;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _productHeader(),
        if (image == null)
          _uploadBox(
            context,
            provider,
            title: 'Select from gallery',
            height: 150,
          )
        else
          Center(child: _fileChip(provider, named!)),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: dkSurface,
            border: Border.all(color: pinkBorder),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              TextField(
                controller: _promptCtrl,
                maxLines: 4,
                minLines: 3,
                style: TextStyle(
                  fontSize: AppFontSize.fontSize13,
                  color: dkB87,
                  height: 1.4,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  hintText:
                  'A premium coffee shop interior with warm lighting, '
                      'modern furniture and a cup of cappuccino on the table',
                  hintStyle: TextStyle(
                    fontSize: AppFontSize.fontSize13,
                    color: dkB26,
                    height: 1.4,
                  ),
                ),
              ),
              Divider(height: 22, color: borderColor),
              Row(
                children: [
                  _styleDropdown(),
                  const SizedBox(width: 10),
                  _ratioGroup(),
                ],
              ),
            ],
          ),
        ),
        if (provider.changeBgError != null)
          _errorText(provider.changeBgError!),
      ],
    );
  }

  Future<void> _changeBackground(
      AiHubProvider provider,
      File image,
      String prompt,
      ) async {
    if (provider.isChangingBg) return;
    // CHANGE BACKGROUND and REGENERATE both come through here.
    if (!await ensureAiCredits(
      context,
      provider,
      required: AiHubProvider.changeBgCredits,
    ) ||
        !mounted) {
      return;
    }
    final previous = _changedImage;
    final ratio = _ratio;
    final file = await provider.changeBackground(
      image: image,
      prompt: prompt,
      style: _style,
      aspectRatio: ratio,
    );
// Ignore the result if the user went back or changed the image meanwhile.
    if (file == null || !mounted || !_showChangeForm) return;
    if (_changedImage != previous) return;
    if (image != (provider.removedBgImage ?? provider.selectedBgImage)) return;
    setState(() {
      _usedPrompt = prompt;
      _usedRatio = ratio;
      _changedImage = file;
    });
  }

  Widget _errorText(String message) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(color: accent, fontSize: AppFontSize.fontSize12),
      ),
    );
  }

  /// Pink "product-image.png  x" pill. The x clears the image and the screen
  /// shows "Select from gallery" again.
  Widget _fileChip(AiHubProvider provider, File image) {
    final name = image.path.split(Platform.pathSeparator).last;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 14, 9),
      decoration: BoxDecoration(
        color: dkPinkFill(const Color(0xFFFFE4E6)),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/images/bg_remove_image.png',
            width: 24,
            height: 24,
            errorBuilder: (_, __, ___) =>
            const Icon(Icons.image_outlined, size: 22, color: accent),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: AppFontSize.fontSize13,
                fontWeight: FontWeight.w500,
                color: dkB87,
              ),
            ),
          ),
          const SizedBox(width: 14),
          GestureDetector(
            onTap: provider.clearBackgroundImage,
            behavior: HitTestBehavior.opaque,
            child: const Icon(Icons.close, size: 16, color: accent),
          ),
        ],
      ),
    );
  }

  Widget _styleDropdown() {
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(6),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _style,
          isDense: true,
          dropdownColor: dkSurface,
          icon: const Icon(Icons.keyboard_arrow_down, size: 16),
          style: TextStyle(
            fontSize: AppFontSize.fontSize11,
            color: dkB87,
          ),
          items: _styles
              .map((s) => DropdownMenuItem(value: s, child: Text(s)))
              .toList(),
          onChanged: (v) => setState(() => _style = v ?? _style),
        ),
      ),
    );
  }

  /// "1:1 | 4:5 | 9:16 | 16:9" switch in one grey pill.
  Widget _ratioGroup() {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: dkF(const Color(0xFFF5F5F5)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: _ratios.map(_ratioChip).toList(),
      ),
    );
  }

  Widget _ratioChip(String r) {
    final selected = r == _ratio;
    return GestureDetector(
      onTap: () => setState(() => _ratio = r),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? dkChipOn : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          boxShadow: selected
              ? const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
          ]
              : null,
        ),
        child: Text(
          r,
          style: TextStyle(
            fontSize: AppFontSize.fontSize10,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? accent : dkB54,
          ),
        ),
      ),
    );
  }

  // ───────────────────────── screen 5 : changed result ─────────────────────────

  Widget _changedView(BuildContext context, AiHubProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _productHeader(),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: pinkBg,
            border: Border.all(color: pinkBorder),
            borderRadius: BorderRadius.circular(10),
          ),
          child: AppText(
            _usedPrompt,
            style: TextStyle(
              fontSize: AppFontSize.fontSize12,
              color: dkB87,
              height: 1.4,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: dkSurface,
            border: Border.all(color: pinkBorder),
            borderRadius: BorderRadius.circular(12),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: AspectRatio(
              aspectRatio: _ratioValue(_ratio),
              child: Image.file(_changedImage!, fit: BoxFit.contain),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: pinkBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: AppText(
              _style,
              style: TextStyle(
                fontSize: AppFontSize.fontSize11,
                fontWeight: FontWeight.w500,
                color: dkB87,
              ),
            ),
          ),
        ),
        if (provider.changeBgError != null) _errorText(provider.changeBgError!),
      ],
    );
  }

  Future<void> _downloadChanged(
      BuildContext context,
      AiHubProvider provider,
      ) async {
    final image = _changedImage;
    if (image == null) return;
    final overlay = Overlay.of(context, rootOverlay: true);
    final saved = await provider.saveImage(image);
    AppToast.showOn(
      overlay,
      saved ? 'Image saved to gallery' : 'Failed to save image',
      type: saved ? ToastType.success : ToastType.error,
    );
  }

  double _ratioValue(String r) {
    switch (r) {
      case '4:5':
        return 4 / 5;
      case '9:16':
        return 9 / 16;
      case '16:9':
        return 16 / 9;
      default:
        return 1;
    }
  }

  /// Same look as the template editor's Media sheet: CAMERA and GALLERY tiles.
  void _showImagePicker(BuildContext context, AiHubProvider provider) {
    final isDark = context.read<CustomThemeProvider>().isDarkMode;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        void pick(VoidCallback action) {
          Navigator.pop(sheetContext);
          action();
        }

        return Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF17191E) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: AppText(
                          'Media',
                          style: TextStyle(
                            fontSize: AppFontSize.fontSize18,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: Icon(
                          Icons.close,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _mediaTile(
                        isDark,
                        Icons.camera_alt,
                        'CAMERA',
                            () => pick(
                              () => provider.pickBackgroundImage(
                            source: ImageSource.camera,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      _mediaTile(
                        isDark,
                        Icons.photo_library,
                        'GALLERY',
                            () => pick(() => provider.pickBackgroundImage()),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _mediaTile(
      bool isDark,
      IconData icon,
      String title,
      VoidCallback onTap,
      ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 95,
        height: 95,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF2A1A1C) : const Color(0xFFFFECEE),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.red, size: 28),
            const SizedBox(height: 6),
            AppText(
              title,
              style: TextStyle(
                color: Colors.red,
                fontSize: AppFontSize.fontSize10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── painters ─────────────────────────

class _CheckerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const cell = 10.0;
    final light = Paint()..color = Colors.white;
    final dark = Paint()..color = const Color(0xFFEFEFEF);

    canvas.drawRect(Offset.zero & size, light);
    for (double y = 0; y < size.height; y += cell) {
      for (double x = 0; x < size.width; x += cell) {
        final isDark = ((x / cell).floor() + (y / cell).floor()).isOdd;
        if (isDark) canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), dark);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}