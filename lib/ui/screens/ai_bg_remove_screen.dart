import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mmb_app/component/ai_app_bar.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/global/native_picker.dart';
import 'package:mmb_app/ui/screens/widget/ai_credit_gate.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/widgets/button_widget.dart';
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

class _AiRemoveBgScreenState extends State<AiRemoveBgScreen> {
  static const Color accent = Color(0xFFF51F25);
  static const Color borderColor = Color(0xFFE9E9E9);
  static const Color pinkBg = Color(0xFFFFF1F2);
  static const Color pinkBorder = Color(0xFFFFD6DA);

  static const List<String> _styles = [
    'Studio',
    'Outdoor',
    'Office',
    'Gradient',
    'Minimal',
  ];
  static const List<String> _ratios = ['1:1', '4:5', '9:16', '16:9'];

  // Design-only state for the "Change Background" screens.
  // The upload / remove / download screens are driven by AiHubProvider.
  late bool _showChangeForm = widget.startWithChangeForm;
  File? _changedImage; // result of the change-background API
  final TextEditingController _promptCtrl = TextEditingController();
  String _style = 'Studio';
  String _ratio = '1:1';
  String _usedPrompt = '';

  // true while the screen closes itself with a result (ADD TO EDITOR).
  // PopScope would otherwise block that pop on the "changed" step.
  bool _returning = false;

  @override
  void dispose() {
    _promptCtrl.dispose();
    super.dispose();
  }

  /// The form is a step to go back from only when it was opened from
  /// the "background removed" screen.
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
    return Consumer<AiHubProvider>(
      builder: (context, provider, _) {
        return PopScope(
          canPop: !_hasLocalStep || _returning,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _onBack();
          },
          child: Scaffold(
            backgroundColor: Colors.white,
            appBar: BackAppBar(
              title: widget.startWithChangeForm ? 'AI IMAGE' : 'REMOVE BG',
              onBack: _onBack,
              trailing: _creditsBadge(provider),
            ),
            body: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                child: _body(context, provider),
              ),
            ),
          ),
        );
      },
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

  // ───────────────────────── screen 1 & 2 : upload / selected ─────────────────────────

  Widget _uploadView(BuildContext context, AiHubProvider provider) {
    final image = provider.selectedBgImage;
    final credits = provider.bgCredits ?? 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        image == null
            ? _uploadBox(context, provider)
            : _selectedImageCard(provider, image),
        if (provider.bgErrorMessage != null) ...[
          const SizedBox(height: 10),
          Text(
            provider.bgErrorMessage!,
            textAlign: TextAlign.center,
            style: TextStyle(color: accent, fontSize: AppFontSize.fontSize12),
          ),
        ],
        const SizedBox(height: 14),
        _primaryButton(
          label: image == null ? 'GENERATE' : 'REMOVE BACKGROUND',
          creditText: image == null ? '$credits Credit' : '${credits}credit',
          icon: image == null ? 'assets/images/star.png' : null,
          loading: provider.isRemovingBackground,
          loadingText: provider.bgStatus,
          onTap: () => _removeBackground(provider),
        ),
      ],
    );
  }

  Future<void> _removeBackground(AiHubProvider provider) async {
    if (provider.isRemovingBackground) return;
    // Credits finished -> plan screen. With no image picked, the provider
    // shows its own "select an image" message.
    if (provider.selectedBgImage != null) {
      if (!await ensureAiCredits(context, provider) || !mounted) return;
    }
    await provider.removeImageBackground();
  }

  Widget _uploadBox(
    BuildContext context,
    AiHubProvider provider, {
    String title = 'Drag & drop your image',
  }) {
    return InkWell(
      onTap: () => _showImagePicker(context, provider),
      borderRadius: BorderRadius.circular(14),
      child: CustomPaint(
        painter: _DashedBorderPainter(color: borderColor, radius: 14),
        child: SizedBox(
          height: 150,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Image.asset(
                'assets/images/bg_remove_image.png',
                height: 35,
                width: 35,
              ),
              const SizedBox(height: 10),
              AppText(
                title,
                style: TextStyle(
                  fontSize: AppFontSize.fontSize13,
                  fontWeight: FontWeight.w600,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 6),
              AppText(
                'or click to Upload Image · JPG,\nPNG, WEBP up to 10MB',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.black38,
                  fontSize: AppFontSize.fontSize11,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _selectedImageCard(AiHubProvider provider, File image) {
    return Container(
      height: 190,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Stack(
        children: [
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.file(image, fit: BoxFit.contain),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            child: GestureDetector(
              onTap: provider.clearBackgroundImage,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, size: 16, color: accent),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── screen 3 : background removed ─────────────────────────

  Widget _removedView(BuildContext context, AiHubProvider provider) {
    final File result = provider.removedBgImage!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 250,
            decoration: BoxDecoration(
              border: Border.all(color: borderColor),
              borderRadius: BorderRadius.circular(14),
            ),
            child: CustomPaint(
              painter: _CheckerPainter(),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Image.file(result, fit: BoxFit.contain),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        _outlinedButton(
          label: 'CHANGE BACKGROUND',
          onTap: () => setState(() {
            _promptCtrl.clear();
            _showChangeForm = true;
          }),
        ),
        const SizedBox(height: 10),
        _primaryButton(
          label: 'DOWNLOAD',
          onTap: () => _download(context, provider),
        ),
        // Only when the editor opened this tool.
        if (widget.fromEditor) ...[
          const SizedBox(height: 10),
          _primaryButton(
            label: 'ADD TO EDITOR',
            onTap: () => _addToEditor(result.path),
          ),
        ],
      ],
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

  Widget _changeFormView(BuildContext context, AiHubProvider provider) {
    // BG removed image first; a newly picked image if the old one was closed.
    final File? image = provider.removedBgImage ?? provider.selectedBgImage;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        image == null
            ? _uploadBox(context, provider, title: 'Select from gallery')
            : _formImageCard(provider, image),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: borderColor),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              TextField(
                controller: _promptCtrl,
                maxLines: 4,
                minLines: 3,
                style: TextStyle(fontSize: AppFontSize.fontSize12),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  hintText:
                      'Describe the new background, e.g. a premium coffee shop interior…',
                  hintStyle: TextStyle(
                    fontSize: AppFontSize.fontSize12,
                    color: Colors.black38,
                  ),
                ),
              ),
              const Divider(height: 18, color: borderColor),
              Row(
                children: [
                  _styleDropdown(),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _ratios.map(_ratioChip).toList(),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (provider.changeBgError != null) _errorText(provider.changeBgError!),
        const SizedBox(height: 14),
        _primaryButton(
          label: 'CHANGE BACKGROUND',
          creditText: '1 Credit',
          loading: provider.isChangingBg,
          loadingText: provider.changeBgStatus,
          onTap: () {
            FocusScope.of(context).unfocus();
            final prompt = _promptCtrl.text.trim();
            if (image == null) {
              _showError(context, 'Please select an image');
              return;
            }
            if (prompt.isEmpty) {
              _showError(context, 'Please describe the new background');
              return;
            }
            _changeBackground(provider, image, prompt);
          },
        ),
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
    if (!await ensureAiCredits(context, provider) || !mounted) return;
    final previous = _changedImage;
    final file = await provider.changeBackground(
      image: image,
      prompt: prompt,
      style: _style,
    );
    // Ignore the result if the user went back or changed the image meanwhile.
    if (file == null || !mounted || !_showChangeForm) return;
    if (_changedImage != previous) return;
    if (image != (provider.removedBgImage ?? provider.selectedBgImage)) return;
    setState(() {
      _usedPrompt = prompt;
      _changedImage = file;
    });
  }

  void _showError(BuildContext context, String message) {
    AppToast.showOn(
      Overlay.of(context, rootOverlay: true),
      message,
      type: ToastType.error,
    );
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

  Widget _formImageCard(AiHubProvider provider, File image) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 220,
        foregroundDecoration: BoxDecoration(
          border: Border.all(color: borderColor),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(
              painter: _CheckerPainter(),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Image.file(image, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: GestureDetector(
                // Stays on this screen and shows "Select from gallery".
                onTap: provider.clearBackgroundImage,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: Colors.black12, blurRadius: 4),
                    ],
                  ),
                  child: const Icon(Icons.close, size: 16, color: accent),
                ),
              ),
            ),
          ],
        ),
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
          icon: const Icon(Icons.keyboard_arrow_down, size: 16),
          style: TextStyle(
            fontSize: AppFontSize.fontSize11,
            color: Colors.black87,
          ),
          items: _styles
              .map((s) => DropdownMenuItem(value: s, child: Text(s)))
              .toList(),
          onChanged: (v) => setState(() => _style = v ?? _style),
        ),
      ),
    );
  }

  Widget _ratioChip(String r) {
    final selected = r == _ratio;
    return GestureDetector(
      onTap: () => setState(() => _ratio = r),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? pinkBg : const Color(0xFFF5F5F5),
          border: Border.all(color: selected ? accent : Colors.transparent),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          r,
          style: TextStyle(
            fontSize: AppFontSize.fontSize10,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? accent : Colors.black54,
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
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: pinkBg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: AppText(
            _usedPrompt,
            style: TextStyle(
              fontSize: AppFontSize.fontSize12,
              color: Colors.black87,
              height: 1.4,
            ),
          ),
        ),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: _ratioValue(_ratio),
            child: Image.file(_changedImage!, fit: BoxFit.contain),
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
                color: Colors.black87,
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (provider.changeBgError != null) ...[
          _errorText(provider.changeBgError!),
          const SizedBox(height: 10),
        ],
        _outlinedButton(
          label: 'REGENERATE',
          creditText: '1 Credit',
          loading: provider.isChangingBg,
          loadingText: provider.changeBgStatus,
          onTap: () {
            final image = provider.removedBgImage ?? provider.selectedBgImage;
            if (image == null) return;
            _changeBackground(provider, image, _usedPrompt);
          },
        ),
        const SizedBox(height: 10),
        _primaryButton(
          label: 'DOWNLOAD',
          onTap: () => _downloadChanged(context, provider),
        ),
        // Only when the editor opened this tool.
        if (widget.fromEditor) ...[
          const SizedBox(height: 10),
          _primaryButton(
            label: 'ADD TO EDITOR',
            onTap: () => _addToEditor(_changedImage!.path),
          ),
        ],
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

  // ───────────────────────── shared widgets ─────────────────────────

  Widget _primaryButton({
    required String label,
    String? creditText,
    String? icon,
    bool loading = false,
    String? loadingText,
    required VoidCallback onTap,
  }) {
    return ButtonWidget(
      buttonPress: onTap,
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
        fontSize: AppFontSize.fontSize14,
        fontWeight: FontWeight.w700,
      ),
      decoration: BoxDecoration(
        color: loading ? Colors.red.shade200 : accent,
        borderRadius: BorderRadius.circular(8),
      ),
    );
  }

  Widget _outlinedButton({
    required String label,
    String? creditText,
    bool loading = false,
    String? loadingText,
    required VoidCallback onTap,
  }) {
    return ButtonWidget(
      buttonPress: onTap,
      width: double.infinity,
      height: 46,
      title: label,
      subTitle: creditText,
      loaderColor: accent,
      isLoading: loading,
      loadingText: loadingText,
      textStyle: TextStyle(
        color: accent,
        fontSize: AppFontSize.fontSize14,
        fontWeight: FontWeight.w700,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: accent),
        borderRadius: BorderRadius.circular(8),
      ),
    );
  }

  void _showImagePicker(BuildContext context, AiHubProvider provider) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: const AppText('Choose from gallery'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  provider.pickBackgroundImage();
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt),
                title: const AppText('Take a photo'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  provider.pickBackgroundImage(source: ImageSource.camera);
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

// ───────────────────────── painters ─────────────────────────

class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );

    const dash = 6.0;
    const gap = 4.0;
    for (final metric in path.computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter old) =>
      old.color != color || old.radius != radius;
}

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
