import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';

import '../../Api Model/plans_type.dart';

class PlanDetailScreen extends StatefulWidget {
  final Plan plan;
  const PlanDetailScreen({super.key, required this.plan});

  @override
  State<PlanDetailScreen> createState() => _PlanDetailScreenState();
}

class _PlanDetailScreenState extends State<PlanDetailScreen> {
  /// Index in the sorted billing options (1 Month / 3 Months / 12 Months).
  int _selected = 0;

  /// "199.00" -> "199", "166.5" -> "166.50"
  static String _fmt(double v) =>
      v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  /// Price to pay (discounted price when there is one).
  static double _priceOf(PlanBillingOption o) {
    final text = o.discountedPrice?.isNotEmpty == true
        ? o.discountedPrice!
        : (o.price ?? '0');
    return double.tryParse(text) ?? 0;
  }

  static int _monthsOf(PlanBillingOption o) {
    if (o.durationMonths != null && o.durationMonths! > 0) {
      return o.durationMonths!;
    }
    return o.billingCycle?.toLowerCase() == 'annual' ? 12 : 1;
  }

  static String _labelOf(PlanBillingOption o) {
    if (o.durationLabel?.isNotEmpty == true) return o.durationLabel!;
    final m = _monthsOf(o);
    return m == 1 ? '1 Month' : '$m Months';
  }

  /// "₹199/month", "₹499 every 3 months", "₹1799/year"
  static String _chargeText(PlanBillingOption o) {
    final amount = '₹${_fmt(_priceOf(o))}';
    final m = _monthsOf(o);
    if (m == 1) return '$amount/month';
    if (m == 12) return '$amount/year';
    return '$amount every $m months';
  }

  @override
  Widget build(BuildContext context) {
    final options =
    widget.plan.planBillingOptions.where((o) => o.isActive != '0').toList()
      ..sort((a, b) => _monthsOf(a).compareTo(_monthsOf(b)));

    final PlanBillingOption? selected = options.isEmpty
        ? null
        : options[_selected.clamp(0, options.length - 1)];

    // Features of the selected billing option, else of the plan.
    final features = List<PlanFeature>.from(
      selected != null && selected.features.isNotEmpty
          ? selected.features
          : widget.plan.features,
    )..sort(
          (a, b) => (int.tryParse(a.displayOrder ?? '') ?? 0).compareTo(
        int.tryParse(b.displayOrder ?? '') ?? 0,
      ),
    );

    // Plan-ku ஏற்ற maathiri color styling
    final String planName = widget.plan.name?.toLowerCase() ?? "";
    Color themeColor;
    List<Color> bgGradient;

    if (planName.contains("basic")) {
      themeColor = const Color(0xFF96C63F);
      bgGradient = const [Color(0xFFE2F3CB), Color(0xFFF9FCF5)];
    } else if (planName.contains("elite")) {
      themeColor = const Color(0xFF9985ED);
      bgGradient = const [Color(0xFFE5DEFF), Color(0xFFFAF8FF)];
    } else {
      // Premium & others
      themeColor = const Color(0xFFF47BC5);
      bgGradient = const [Color(0xFFFFD6EE), Color(0xFFFFF7FC)];
    }

    final description = widget.plan.description?.trim() ?? '';

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: bgGradient,
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Back Button
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 38.w,
                        height: 38.h,
                        decoration: BoxDecoration(
                          color: AppColors.appWhite,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.arrow_back,
                          color: Colors.red,
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 16.h),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Column(
                      children: [
                        // API: is_popular = 1
                        if (widget.plan.isPopular == '1')
                          const MostPopularBadge(),
                        AppText(
                          widget.plan.name ?? "Plan Details",
                          style: TextStyle(
                            fontSize: AppFontSize.fontSize24,
                            fontWeight: FontWeight.w700,
                            color: Colors.black,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Pricing cards: 1 Month / 3 Months / 12 Months
                if (options.isNotEmpty)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < options.length; i++) ...[
                        if (i > 0) SizedBox(width: 8.w),
                        Expanded(
                          child: _buildPricingCard(
                            option: options[i],
                            isSelected: options[i] == selected,
                            themeColor: themeColor,
                            onTap: () => setState(() => _selected = i),
                          ),
                        ),
                      ],
                    ],
                  )
                else
                  Center(
                    child: Text(
                      "Free Plan",
                      style: TextStyle(
                        fontSize: 20.sp,
                        fontWeight: FontWeight.w600,
                        color: themeColor,
                      ),
                    ),
                  ),
                SizedBox(height: 20.h),

                // Plan Description (null for some plans)
                if (description.isNotEmpty) ...[
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10.w),
                    child: Center(
                      child: Text(
                        description,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5.sp,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 20.h),
                ],

                Text(
                  "Features & Benefits",
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                SizedBox(height: 10.h),

                // Features List
                Column(
                  children: features.map((feature) {
                    final bool isAvailable = feature.enabled;
                    return Padding(
                      padding: EdgeInsets.only(bottom: 10.h),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: isAvailable
                                  ? themeColor
                                  : Colors.grey.shade400,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isAvailable ? Icons.check : Icons.close,
                              color: Colors.white,
                              size: 12,
                            ),
                          ),
                          SizedBox(width: 10.w),
                          Expanded(
                            child: AppText(
                              feature.displayLabel ?? feature.label ?? "",
                              style: TextStyle(
                                fontSize: AppFontSize.fontSize13,
                                fontWeight: FontWeight.w600,
                                color: isAvailable
                                    ? Colors.black87
                                    : Colors.grey.shade600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),

                SizedBox(height: 24.h),

                // Start Button
                SizedBox(
                  width: double.infinity,
                  height: 52.h,
                  child: ElevatedButton(
                    onPressed: selected == null
                        ? null
                        : () {
                      Navigator.pushNamed(
                        context,
                        "/ConfirmPlanScreen",
                        arguments: {
                          "plan": widget.plan,
                          "billing": selected,
                        },
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16.r),
                      ),
                      elevation: 0,
                    ),
                    child: AppText(
                      'START ${widget.plan.name?.toUpperCase() ?? "PLAN"}',
                      style: TextStyle(
                        fontSize: AppFontSize.fontSize16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 16.h),

                // Footer Information
                Center(
                  child: Column(
                    children: [
                      Text(
                        selected == null
                            ? "This is a free plan. Enjoy your benefits!"
                            : "You'll be charged ${_chargeText(selected)} until cancelled.",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: AppFontSize.fontSize11,
                          fontWeight: FontWeight.w500,
                          color: Colors.grey.shade700,
                        ),
                      ),
                      SizedBox(height: 6.h),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          GestureDetector(
                            onTap: () {},
                            child: const TextStyleLink(text: 'Terms of Use'),
                          ),
                          AppText(
                            ' | ',
                            style: TextStyle(
                              fontSize: AppFontSize.fontSize12,
                              color: Colors.grey.shade700,
                            ),
                          ),
                          GestureDetector(
                            onTap: () {},
                            child: const TextStyleLink(text: 'Refund Policy'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 16.h),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPricingCard({
    required PlanBillingOption option,
    required bool isSelected,
    required Color themeColor,
    required VoidCallback onTap,
  }) {
    final months = _monthsOf(option);
    final price = _priceOf(option);
    final hasDiscount = option.discountedPrice?.isNotEmpty == true;
    final original = double.tryParse(option.price ?? '');
    final discountText = option.discountLabel;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(vertical: 12.h, horizontal: 6.w),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14.r),
              border: Border.all(
                color: isSelected ? themeColor : Colors.transparent,
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                // "1 Month" / "3 Months" / "12 Months"
                AppText(
                  _labelOf(option),
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize12,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
                SizedBox(height: 4.h),
                if (hasDiscount && original != null && original != price)
                  AppText(
                    '₹${_fmt(original)}',
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize12,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey.shade500,
                      decoration: TextDecoration.lineThrough,
                      decorationThickness: 1.5,
                    ),
                  ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: AppText(
                    '₹${_fmt(price)}',
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize20,
                      fontWeight: FontWeight.w700,
                      color: Colors.black,
                    ),
                  ),
                ),
                // per month price for the 3 / 12 month plans
                if (months > 1) ...[
                  SizedBox(height: 2.h),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: AppText(
                      '₹${_fmt(price / months)}/month',
                      style: TextStyle(
                        fontSize: AppFontSize.fontSize10,
                        fontWeight: FontWeight.w500,
                        color: Colors.black54,
                      ),
                    ),
                  ),
                ],
                if (discountText != null && discountText.isNotEmpty) ...[
                  SizedBox(height: 2.h),
                  AppText(
                    discountText,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize10,
                      fontWeight: FontWeight.w500,
                      color: themeColor,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (isSelected)
          Positioned(
            top: -6,
            right: -4,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: themeColor,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check, color: Colors.white, size: 14),
            ),
          ),
      ],
    );
  }
}

/// "MOST POPULAR" badge: slides in from the top once, then keeps blinking.
class MostPopularBadge extends StatefulWidget {
  const MostPopularBadge({super.key});

  @override
  State<MostPopularBadge> createState() => _MostPopularBadgeState();
}

class _MostPopularBadgeState extends State<MostPopularBadge>
    with TickerProviderStateMixin {
  late final AnimationController _entry;
  late final AnimationController _blink;
  late final Animation<Offset> _slide;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();

    _entry = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _blink = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _slide = Tween<Offset>(begin: const Offset(0, -2), end: Offset.zero)
        .animate(CurvedAnimation(parent: _entry, curve: Curves.easeOutBack));

    // 1.0 -> 0.2 -> 1.0
    _opacity = Tween<double>(begin: 1, end: 0.2)
        .animate(CurvedAnimation(parent: _blink, curve: Curves.easeInOut));

    // Entry mudinja apram blink start aagum
    _entry.forward().whenComplete(() {
      if (mounted) _blink.repeat(reverse: true);
    });
  }

  @override
  void dispose() {
    _entry.dispose();
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _slide,
      child: FadeTransition(
        opacity: _opacity,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.appWhite,
            borderRadius: BorderRadius.circular(10),
          ),
          child: AppText(
            "MOST POPULAR",
            style: TextStyle(
              fontSize: AppFontSize.fontSize12,
              fontWeight: FontWeight.w500,
              color: Colors.black,
            ),
          ),
        ),
      ),
    );
  }
}

class TextStyleLink extends StatelessWidget {
  final String text;
  const TextStyleLink({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12.sp,
        fontWeight: FontWeight.w600,
        color: const Color(0xFF385A80),
      ),
    );
  }
}