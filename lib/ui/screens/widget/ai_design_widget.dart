import 'package:flutter/material.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:mmb_app/widgets/button_widget.dart';

/// Colors shared by the AI Hub screens.
class AiColors {
  static const Color accent = Color(0xFFF51F25);
  static const Color pinkBg = Color(0xFFFFF1F2);
  static const Color pinkBorder = Color(0xFFFFD6DA);
  static const Color greyBg = Color(0xFFF3F4F6);
  static const Color fieldBg = Color(0xFFF5F5F5);
  static const Color border = Color(0xFFE9E9E9);
}

/// Black pill with crown + "20 Credits" (top right of every AI screen).
class CreditsBadge extends StatelessWidget {
  const CreditsBadge({super.key, this.credits = 20});

  final int credits;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
            '$credits Credits',
            style: TextStyle(
              fontSize: AppFontSize.fontSize14,
              fontWeight: FontWeight.w500,
              color: AppColors.appRed,
            ),
          ),
        ],
      ),
    );
  }
}

/// Filled button (red by default). `enabled: false` shows the grey look.
class AiPrimaryButton extends StatelessWidget {
  const AiPrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.subTitle,
    this.icon,
    this.iconData,
    this.enabled = true,
    this.upperCase = true,
    this.height = 46,
    this.radius = 8,
    this.backgroundColor,
    this.textColor,
  });

  final String label;
  final VoidCallback onTap;
  final String? subTitle;

  /// png / svg asset path
  final String? icon;

  /// material icon
  final IconData? iconData;
  final bool enabled;
  final bool upperCase;
  final double height;
  final double radius;
  final Color? backgroundColor;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final bg = !enabled
        ? const Color(0xFFE3E3E3)
        : (backgroundColor ?? AiColors.accent);
    final fg = !enabled ? Colors.black38 : (textColor ?? Colors.white);

    return ButtonWidget(
      buttonPress: enabled ? onTap : null,
      height: height,
      title: label,
      subTitle: subTitle,
      icon: icon,
      isLeftIconVisible: icon != null,
      iconHeight: 16,
      iconWidth: 16,
      isUpperCase: upperCase,
      leadingWidget: iconData == null
          ? null
          : Icon(iconData, size: 18, color: fg),
      textStyle: TextStyle(
        color: fg,
        fontSize: AppFontSize.fontSize14,
        fontWeight: FontWeight.w600,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// White button with a coloured border.
class AiOutlinedButton extends StatelessWidget {
  const AiOutlinedButton({
    super.key,
    required this.label,
    required this.onTap,
    this.subTitle,
    this.color = AiColors.accent,
    this.borderColor,
    this.height = 46,
    this.radius = 8,
    this.upperCase = true,
    this.fontSize,
  });

  final String label;
  final VoidCallback onTap;
  final String? subTitle;
  final Color color;
  final Color? borderColor;
  final double height;
  final double radius;
  final bool upperCase;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    return ButtonWidget(
      buttonPress: onTap,
      height: height,
      title: label,
      subTitle: subTitle,
      isUpperCase: upperCase,
      textStyle: TextStyle(
        color: color,
        fontSize: fontSize ?? AppFontSize.fontSize14,
        fontWeight: FontWeight.w700,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: borderColor ?? color),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Rounded label: idea chips, English / Energetic chips, platform chips...
class AiPill extends StatelessWidget {
  const AiPill({
    super.key,
    required this.label,
    this.onTap,
    this.background = Colors.white,
    this.borderColor,
    this.textColor = Colors.black87,
    this.horizontal = 14,
    this.vertical = 7,
    this.radius = 20,
    this.fontSize,
    this.fontWeight = FontWeight.w400,
  });

  final String label;
  final VoidCallback? onTap;
  final Color background;
  final Color? borderColor;
  final Color textColor;
  final double horizontal;
  final double vertical;
  final double radius;
  final double? fontSize;
  final FontWeight fontWeight;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: horizontal,
          vertical: vertical,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(radius),
          border: borderColor == null ? null : Border.all(color: borderColor!),
        ),
        child: AppText(
          label,
          style: TextStyle(
            fontSize: fontSize ?? AppFontSize.fontSize13,
            fontWeight: fontWeight,
            color: textColor,
          ),
        ),
      ),
    );
  }
}

/// Grey field with a dropdown arrow (Tone, Language, English, Energetic...).
class AiDropdown extends StatelessWidget {
  const AiDropdown({
    super.key,
    required this.items,
    required this.onChanged,
    this.value,
    this.hint = '',
    this.expanded = true,
    this.height = 40,
    this.background = AiColors.fieldBg,
  });

  final List<String> items;
  final ValueChanged<String?> onChanged;
  final String? value;
  final String hint;
  final bool expanded;
  final double height;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AiColors.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: expanded,
          value: value,
          icon: const Icon(Icons.keyboard_arrow_down, size: 20),
          hint: AppText(
            hint,
            style: TextStyle(
              fontSize: AppFontSize.fontSize14,
              color: Colors.black54,
            ),
          ),
          style: TextStyle(
            fontSize: AppFontSize.fontSize14,
            color: Colors.black87,
          ),
          items: items
              .map((s) => DropdownMenuItem(value: s, child: Text(s)))
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}

/// Grey pill with a white selected segment (Pacing speed, Length).
class AiSegmented extends StatelessWidget {
  const AiSegmented({
    super.key,
    required this.options,
    required this.selectedIndex,
    required this.onChanged,
    this.fontSize,
  });

  final List<String> options;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AiColors.greyBg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < options.length; i++)
            GestureDetector(
              onTap: () => onChanged(i),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: i == selectedIndex ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: AppText(
                  options[i],
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: fontSize ?? AppFontSize.fontSize12,
                    fontWeight: i == selectedIndex
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: i == selectedIndex
                        ? AiColors.accent
                        : Colors.black54,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "AI can make mistakes. Check before you publish. · Share feedback"
class AiDisclaimer extends StatelessWidget {
  const AiDisclaimer({super.key, this.onFeedback});

  final VoidCallback? onFeedback;

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(
      fontSize: AppFontSize.fontSize14,
      color: Colors.black54,
      height: 1.4,
    );
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          const TextSpan(text: 'AI can make mistakes. Check before you publish. · '),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: GestureDetector(
              onTap: onFeedback,
              child: Text(
                'Share feedback',
                style: base.copyWith(
                  color: Colors.black87,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small red dot used before "RESULT" labels.
class AiDot extends StatelessWidget {
  const AiDot({super.key, this.size = 9});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: AiColors.accent,
        shape: BoxShape.circle,
      ),
    );
  }
}