import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:provider/provider.dart';
import '../../component/appbar_widget.dart';
import '../../component/custom_widget.dart';
import '../../network/provider/support_provider.dart';
import '../../network/provider/custom_theme_provider.dart';
import '../industry/widgets/scaffold_widget.dart';

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // SupportProvider is kept here so the submit API can be wired to it.
    return ChangeNotifierProvider(
      create: (_) => SupportProvider(),
      child: const _HelpSupportView(),
    );
  }
}

class _HelpSupportView extends StatefulWidget {
  const _HelpSupportView();

  @override
  State<_HelpSupportView> createState() => _HelpSupportViewState();
}

class _HelpSupportViewState extends State<_HelpSupportView> {
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _messageCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;

    final title = _titleCtrl.text.trim();
    final message = _messageCtrl.text.trim();

    if (title.isEmpty) {
      AppToast.show(context, 'Please enter a title.', type: ToastType.error);
      return;
    }
    if (message.isEmpty) {
      AppToast.show(
        context,
        'Please explain the problem.',
        type: ToastType.error,
      );
      return;
    }
    FocusScope.of(context).unfocus();

    setState(() => _submitting = true);
    try {
      // TODO: connect the grievance API here, e.g. through SupportProvider:
      //   final ok = await context.read<SupportProvider>().submit(title, message);
      //   if (!ok) { show error toast; return; }
      debugPrint('Grievance -> title: $title | message: $message');

      if (!mounted) return;
      _titleCtrl.clear();
      _messageCtrl.clear();
      AppToast.show(
        context,
        'Your query has been submitted.',
        type: ToastType.success,
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<CustomThemeProvider>().isDarkMode;
    final Color textColor = isDark ? Colors.white : const Color(0xFF1F2937);

    return CommonScaffold(
      isDarkMode: isDark,
      extendBodyBehindAppBar: false,
      // same app bar as before: back arrow + "Help & Support"
      appBar: CustomAppBar(
        title: "Help & Support",
        showRightIcon: false,
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: AppText(
                      'If you are experiencing any issues, please\n'
                          'let us know. We will try to solve them as\n'
                          'soon as possible.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: AppFontSize.fontSize15,
                        fontWeight: FontWeight.w400,
                        height: 1.5,
                        color: textColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 26),

                  // ── Title ──
                  _label('Title', textColor),
                  const SizedBox(height: 8),
                  _field(
                    controller: _titleCtrl,
                    hint: 'Add you grievance title here',
                    isDark: isDark,
                    maxLength: 100,
                    maxLines: 1,
                    textInputAction: TextInputAction.next,
                  ),

                  const SizedBox(height: 20),

                  // ── Explain the problem ──
                  _label('Explain the problem', textColor),
                  const SizedBox(height: 8),
                  _field(
                    controller: _messageCtrl,
                    hint: 'Type your query here',
                    isDark: isDark,
                    maxLength: 1000,
                    minLines: 7,
                    maxLines: 7,
                    keyboardType: TextInputType.multiline,
                  ),
                ],
              ),
            ),
          ),

          // ── SUBMIT (pinned at the bottom) ──
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.appRed,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                    AppColors.appRed.withValues(alpha: .6),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: _submitting
                      ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.white,
                    ),
                  )
                      : AppText(
                    'SUBMIT',
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String text, Color color) {
    return AppText(
      text,
      style: TextStyle(
        fontSize: AppFontSize.fontSize15,
        fontWeight: FontWeight.w500,
        color: color,
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String hint,
    required bool isDark,
    int? maxLength,
    int? minLines,
    int maxLines = 1,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  }) {
    // red outer line
    final OutlineInputBorder border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: AppColors.appRed, width: 1),
    );

    return TextField(
      controller: controller,
      minLines: minLines,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      textAlignVertical: TextAlignVertical.top,
      inputFormatters: [LengthLimitingTextInputFormatter(maxLength)],
      style: TextStyle(
        fontSize: AppFontSize.fontSize15,
        color: isDark ? Colors.white : const Color(0xFF1F2937),
      ),
      decoration: InputDecoration(
        counterText: '',
        hintText: hint,
        hintStyle: TextStyle(
          fontSize: AppFontSize.fontSize15,
          color: isDark ? Colors.white38 : const Color(0xFFBDBDBD),
        ),
        filled: true,
        fillColor: isDark ? const Color(0xFF252525) : const Color(0xFFF5F5F5),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 16,
        ),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: AppColors.appRed, width: 1.6),
        ),
      ),
    );
  }
}