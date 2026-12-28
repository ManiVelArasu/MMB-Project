import 'package:mmb_app/component/app_toast.dart';
import 'package:flutter/material.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:mmb_app/widgets/button_widget.dart';
import 'package:provider/provider.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

import '../../Api Model/ai_top_up_model.dart' show AiTopUpData;
import '../../Api Model/plan_usage.dart';
import '../../component/appbar_widget.dart';
import '../../component/custom_widget.dart';
import '../../core/api/api_endpoints.dart';
import '../../network/provider/plan_provider.dart';
import '../shimmer/plan_usage_shimmer.dart';

class PlanUsageScreen extends StatefulWidget {
  const PlanUsageScreen({super.key});

  @override
  State<PlanUsageScreen> createState() => _PlanUsageScreenState();
}

class _PlanUsageScreenState extends State<PlanUsageScreen> {
  late Razorpay _razorpay;

  /// Owned here so the payment callbacks and the view use the same instance.
  final PlanProvider _planProvider = PlanProvider();

  @override
  void initState() {
    super.initState();

    _planProvider.fetchPlanUsage();

    _razorpay = Razorpay();

    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);

    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);

    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
  }

  Future<void> _handlePaymentSuccess(PaymentSuccessResponse response) async {
    debugPrint("✅ Razorpay payment success");

    if (response.orderId == null ||
        response.paymentId == null ||
        response.signature == null) {
      debugPrint("❌ Razorpay response data missing");
      return;
    }

    final provider = _planProvider;

    // Verify API call
    final success = await provider.verifyAiPayment(
      razorpayOrderId: response.orderId!,
      razorpayPaymentId: response.paymentId!,
      razorpaySignature: response.signature!,
    );

    if (!mounted) return;

    if (success) {
      // Close only the AI Credits bottom sheet
      Navigator.of(context, rootNavigator: true).pop();

      // Refresh updated AI credits
      await provider.fetchPlanUsage();

      if (!mounted) return;

      AppToast.show(
        context,
        "AI Credits added successfully",
        type: ToastType.success,
      );
    } else {
      AppToast.show(
        context,
        provider.cancelPlanError ?? "Payment verification failed",
        type: ToastType.error,
      );
    }
  }

  void _handlePaymentError(PaymentFailureResponse response) {
    debugPrint("================================");
    debugPrint("❌ AI CREDIT PAYMENT FAILED");
    debugPrint("Code: ${response.code}");
    debugPrint("Message: ${response.message}");
    debugPrint("================================");
  }

  void _handleExternalWallet(ExternalWalletResponse response) {
    debugPrint("External Wallet: ${response.walletName}");
  }

  @override
  void dispose() {
    _razorpay.clear();
    _planProvider.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<PlanProvider>.value(
      value: _planProvider,
      child: _PlanUsageView(razorpay: _razorpay),
    );
  }
}

class _PlanUsageView extends StatelessWidget {
  final Razorpay razorpay;

  const _PlanUsageView({required this.razorpay});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PlanProvider>();

    final features = provider.planUsageData?.data?.features ?? [];

    final period = provider.planUsageData?.data?.period;

    return Scaffold(
      backgroundColor: const Color(0xFFFAF9F6),
      appBar: CustomAppBar(title: "Plan Usage", showRightIcon: false),
      body: provider.isLoadingPlanUsage && provider.planUsageData == null
          ? const CommonPlanUsageShimmer()
          : provider.planUsageError != null && provider.planUsageData == null
          ? Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: AppText(
            provider.planUsageError!,
            style: const TextStyle(color: Colors.red, fontSize: 13),
          ),
        ),
      )
          : features.isEmpty
          ? const Center(child: AppText("No usage data found"))
          : RefreshIndicator(
        color: Colors.red,
        onRefresh: () async {
          await provider.fetchPlanUsage();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 20),
          children: [
            if (period?.end != null) _buildResetText(period!.end!),
            ..._buildFeatureCards(features),
            const SizedBox(height: 12),
            _buildCalculationText(context, features),
            const SizedBox(height: 28),
            _buildTopUpButton(context),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // RESET TEXT
  // ------------------------------------------------------------

  Widget _buildResetText(DateTime endDate) {
    return Padding(
      padding: const EdgeInsets.only(left: 12, right: 12, bottom: 10),
      child: AppText(
        "EVERYTHING INCLUDED IN PREMIUM RESETS "
            "${_formatDate(endDate).toUpperCase()}",
        style: TextStyle(
          fontSize: AppFontSize.fontSize12,
          color: AppColors.lightedGrey,
          fontWeight: FontWeight.w400,
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // FEATURE CARDS
  // ------------------------------------------------------------

  List<Widget> _buildFeatureCards(List<Feature> features) {
    final List<Widget> widgets = [];

    for (final feature in features) {
      final limit = feature.effectiveLimit ?? feature.limit;

      // Limit data இல்லாத features hide ஆகும்
      final hasLimit = limit != null && limit.trim().isNotEmpty;

      if (!hasLimit) continue;

      if (_isAiCredits(feature)) {
        widgets.add(_buildAiCreditsCard(feature));
      } else {
        widgets.add(_buildNormalFeatureCard(feature));
      }

      widgets.add(const SizedBox(height: 8));
    }

    if (widgets.isNotEmpty) {
      widgets.removeLast();
    }

    return widgets;
  }

  // ------------------------------------------------------------
  // NORMAL FEATURE CARD
  // ------------------------------------------------------------

  Widget _buildNormalFeatureCard(Feature feature) {
    final bool unlimited = feature.unlimited == true;

    final String? limitString = feature.effectiveLimit ?? feature.limit;

    final bool hasLimit =
        !unlimited && limitString != null && limitString.trim().isNotEmpty;

    final double used = _toDouble(feature.used);
    final double limit = _toDouble(limitString);

    final double progress = hasLimit ? _calculateProgress(used, limit) : 0;

    final String title = feature.label ?? feature.key ?? "Feature";

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: const Color(0xFFE6E1DC)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: AppText(
                  title,
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.appBlack,
                  ),
                ),
              ),

              // Unlimited
              if (unlimited)
                AppText(
                  "Unlimited",
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize10,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF171A2B),
                  ),
                )
              // Limit available
              else if (hasLimit)
                AppText(
                  "${_formatNumber(used)} / ${_formatNumber(limit)}",
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.appBlack,
                  ),
                ),
            ],
          ),

          // Progress line ONLY when limit exists
          if (hasLimit) ...[
            const SizedBox(height: 6),
            _buildProgressLine(progress),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // AI CREDITS CARD
  // ------------------------------------------------------------

  Widget _buildAiCreditsCard(Feature feature) {
    final double used = _toDouble(feature.used);
    final double limit = _toDouble(feature.effectiveLimit ?? feature.limit);
    final double remaining = _toDouble(feature.remaining);
    final double topupGranted = _toDouble(feature.topupGranted);
    final double progress = _calculateProgress(used, limit);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE6E1DC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // TITLE + REMAINING
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: AppText(
                  feature.label ?? "AI Credits",
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.appBlack,
                  ),
                ),
              ),
              AppText(
                "Remaining ${_formatNumber(remaining)}",
                style: TextStyle(
                  fontSize: AppFontSize.fontSize24,
                  fontWeight: FontWeight.w700,
                  color: Colors.red,
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // PROGRESS
          _buildProgressLine(progress),

          const SizedBox(height: 8),

          // USED THIS CYCLE
          Row(
            children: [
              AppText(
                "Used this cycle",
                style: TextStyle(
                  fontSize: AppFontSize.fontSize13,
                  fontWeight: FontWeight.w400,
                  color: AppColors.lightedShadedGrey,
                ),
              ),
              const Spacer(),
              AppText(
                "${_formatNumber(used)} / ${_formatNumber(limit)}",
                style: TextStyle(
                  fontSize: AppFontSize.fontSize13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.appBlack,
                ),
              ),
            ],
          ),

          // TOP UP
          if (topupGranted > 0) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFFFE5E7),
                borderRadius: BorderRadius.circular(4),
              ),
              child: AppText(
                "Additional Credits Purchased "
                    "+${_formatNumber(topupGranted)}",
                style: TextStyle(
                  fontSize: AppFontSize.fontSize10,
                  color: const Color(0xFF555555),
                ),
              ),
            ),
          ],

          // BREAKDOWN
          if (feature.breakdown != null && feature.breakdown!.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildBreakdown(feature.breakdown!),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // AI BREAKDOWN
  // ------------------------------------------------------------

  Widget _buildBreakdown(List<dynamic> breakdown) {
    final List<Widget> children = [];

    for (final item in breakdown) {
      if (item is! Map) {
        continue;
      }

      final String label =
          item["label"]?.toString() ??
              item["name"]?.toString() ??
              item["title"]?.toString() ??
              "";

      final String credits =
          item["credits"]?.toString() ??
              item["amount"]?.toString() ??
              item["limit"]?.toString() ??
              item["value"]?.toString() ??
              "";

      if (label.isEmpty) {
        continue;
      }

      children.add(_buildBreakdownItem(label: label, credits: credits));
    }

    return Wrap(spacing: 5, runSpacing: 5, children: children);
  }

  Widget _buildBreakdownItem({required String label, required String credits}) {
    return Container(
      width: 102,
      constraints: const BoxConstraints(minHeight: 47),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFFD7DA)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AppText(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: AppFontSize.fontSize10,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF171A2B),
            ),
          ),
          const SizedBox(height: 3),
          AppText(
            credits.isEmpty ? "Credits" : "$credits Credits",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppFontSize.fontSize10,
              color: const Color(0xFF333333),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // PROGRESS LINE
  // ------------------------------------------------------------

  Widget _buildProgressLine(double progress) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        height: 4,
        child: LinearProgressIndicator(
          value: progress,
          backgroundColor: const Color(0xFFEAE7E3),
          valueColor: const AlwaysStoppedAnimation<Color>(Colors.red),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // CALCULATION
  // ------------------------------------------------------------

  Widget _buildCalculationText(BuildContext context, List<Feature> features) {
    return Center(
      child: GestureDetector(
        onTap: () => _showAiCreditsBreakdown(context, features),
        child: AppText(
          "AI Credits Usage Calculation",
          style: TextStyle(
            fontSize: AppFontSize.fontSize12,
            color: const Color(0xFF555555),
            decoration: TextDecoration.underline,
          ),
        ),
      ),
    );
  }

  /// Rows for the AI credits breakdown: (label, credits).
  List<MapEntry<String, String>> _aiBreakdownRows(List<Feature> features) {
    final rows = <MapEntry<String, String>>[];

    for (final feature in features) {
      if (!_isAiCredits(feature)) continue;

      for (final item in feature.breakdown ?? const <dynamic>[]) {
        if (item is! Map) continue;

        final String label =
            item["label"]?.toString() ??
                item["name"]?.toString() ??
                item["title"]?.toString() ??
                "";

        final String credits =
            item["credits"]?.toString() ??
                item["amount"]?.toString() ??
                item["limit"]?.toString() ??
                item["value"]?.toString() ??
                item["used"]?.toString() ??
                "";

        if (label.trim().isEmpty) continue;

        rows.add(MapEntry(label.trim(), credits.trim()));
      }
    }

    return rows;
  }

  void _showAiCreditsBreakdown(BuildContext context, List<Feature> features) {
    final rows = _aiBreakdownRows(features);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // HANDLE
                Center(
                  child: Container(
                    width: 70,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),

                const SizedBox(height: 22),

                // TITLE + CLOSE
                Row(
                  children: [
                    Expanded(
                      child: AppText(
                        "AI Credits",
                        style: TextStyle(
                          fontSize: AppFontSize.fontSize18,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF171A2B),
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pop(sheetContext),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFFE5E7),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close,
                          size: 18,
                          color: Color(0xFFE53935),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                if (rows.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE6E1DC)),
                    ),
                    child: Center(
                      child: AppText(
                        "No AI found",
                        style: TextStyle(
                          fontSize: AppFontSize.fontSize14,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF777777),
                        ),
                      ),
                    ),
                  )
                else
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE6E1DC)),
                    ),
                    child: Column(
                      children: [
                        for (final row in rows)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: AppText(
                                    row.key,
                                    style: TextStyle(
                                      fontSize: AppFontSize.fontSize13,
                                      fontWeight: FontWeight.w400,
                                      color: const Color(0xFF555555),
                                    ),
                                  ),
                                ),
                                AppText(
                                  row.value.isEmpty
                                      ? "Credits"
                                      : "${row.value} Credits",
                                  style: TextStyle(
                                    fontSize: AppFontSize.fontSize13,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF171A2B),
                                  ),
                                ),
                              ],
                            ),
                          ),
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

  // ------------------------------------------------------------
  // TOP UP BUTTON
  // ------------------------------------------------------------

  Widget _buildTopUpButton(BuildContext context) {
    final loading = context.read<PlanProvider>().isLoadingAiTopUp;

    return SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton(
        onPressed: loading
            ? null
            : () async {
          final provider = context.read<PlanProvider>();

          final success = await provider.fetchAiTopUp();

          if (!context.mounted) return;

          if (success) {
            _showSelectPlanBottomSheet(context);
          } else {
            AppToast.show(
              context,
              provider.aiTopUpError ?? "Unable to load AI credits",
              type: ToastType.error,
            );
          }
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFF51F29),
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFFF51F29),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: loading
            ? const SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: Colors.white,
          ),
        )
            : AppText(
          "TOP UP AI CREDITS",
          style: TextStyle(
            fontSize: AppFontSize.fontSize16,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Future<void> _showSelectPlanBottomSheet(BuildContext context) async {
    final provider = context.read<PlanProvider>();

    // API data load
    if (provider.aiTopUpData.isEmpty) {
      final success = await provider.fetchAiTopUp();

      if (!context.mounted) return;

      if (!success) {
        AppToast.show(
          context,
          provider.aiTopUpError ?? 'Unable to load AI credit plans',
          type: ToastType.error,
        );
        return;
      }
    }

    final List<AiTopUpData> plans = provider.aiTopUpData;

    if (plans.isEmpty) {
      AppToast.show(
        context,
        'No AI credit plans available',
        type: ToastType.info,
      );
      return;
    }

    int selectedIndex = 0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Container(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 45,
                        height: 5,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    Row(
                      children: [
                        Expanded(
                          child: AppText(
                            'Top Up AI Credits',
                            style: TextStyle(
                              fontSize: AppFontSize.fontSize18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(sheetContext),
                          icon: const Icon(Icons.close, color: Colors.red),
                        ),
                      ],
                    ),

                    const SizedBox(height: 8),

                    AppText(
                      'Purchase additional credits. Top up credits persist '
                          'even if your subscription is cancelled.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: AppFontSize.fontSize12,
                        fontWeight: FontWeight.w400,
                        color: Colors.black54,
                      ),
                    ),

                    const SizedBox(height: 24),

                    AppText(
                      'SELECT THE PLAN',
                      style: TextStyle(
                        color: Colors.red,
                        fontSize: AppFontSize.fontSize12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),

                    const SizedBox(height: 12),

                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: plans.length,
                      gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        childAspectRatio: 1,
                      ),
                      itemBuilder: (context, index) {
                        final plan = plans[index];
                        final isSelected = selectedIndex == index;

                        return GestureDetector(
                          onTap: () {
                            setSheetState(() {
                              selectedIndex = index;
                            });
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isSelected
                                    ? Colors.red
                                    : const Color(0xFFFFDFDF),
                                width: isSelected ? 2.5 : 2,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.all(8.0),
                                  // Big price vandhalum card ulla fit aagum
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        AppText(
                                          '₹${plan.totalPrice ?? '0'}',
                                          style: TextStyle(
                                            fontSize: AppFontSize.fontSize16,
                                            fontWeight: FontWeight.w700,
                                            color: const Color(0xFF171A2B),
                                          ),
                                        ),
                                        if (_hasStrikePrice(
                                            plan.strikePrice)) ...[
                                          const SizedBox(width: 4),
                                          AppText(
                                            '₹${plan.strikePrice}',
                                            style: TextStyle(
                                              fontSize: AppFontSize.fontSize14,
                                              fontWeight: FontWeight.w500,
                                              color: const Color(0xFF9A9CA8),
                                              decoration:
                                              TextDecoration.lineThrough,
                                              decorationColor:
                                              const Color(0xFF9A9CA8),
                                              decorationThickness: 2,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                AppText(
                                  '${plan.quantity ?? '0'} Credits',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: AppFontSize.fontSize14,
                                    fontWeight: FontWeight.w400,
                                    color: const Color(0xFF171A2B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),

                    const SizedBox(height: 32),
                    ButtonWidget(
                      buttonPress: () {
                        final AiTopUpData selectedPlan = plans[selectedIndex];
                        Navigator.pop(sheetContext);

                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!context.mounted) return;

                          _showAiTopUpBottomSheet(context, selectedPlan);
                        });
                      },
                      title: "CONTINUE",
                      textStyle: TextStyle(
                        fontSize: AppFontSize.fontSize18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.appWhite,
                      ),
                      textColor: AppColors.appWhite,
                      decoration: BoxDecoration(
                        color: AppColors.appRed,
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showAiTopUpBottomSheet(BuildContext context, AiTopUpData topUp) {
    final provider = context.read<PlanProvider>();
    bool starting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 25),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // HANDLE
                Center(
                  child: Container(
                    width: 45,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                // TITLE
                Row(
                  children: [
                    Expanded(
                      child: AppText(
                        "Top Up AI Credits",
                        style: TextStyle(
                          fontSize: AppFontSize.fontSize16,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF171A2B),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        Navigator.pop(context);
                      },
                      icon: Icon(
                        Icons.close,
                        size: 21,
                        color: AppColors.appRed,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 15),

                // =================================================
                // AI CREDIT CARD
                // =================================================
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7F7),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFFFD7DA)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // BADGE
                      if (topUp.badge != null &&
                          topUp.badge!.toString().isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF2027),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: AppText(
                            topUp.badge!.toString().toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 8,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),

                      const SizedBox(height: 12),

                      // NAME
                      AppText(
                        topUp.name ?? "AI Credits",
                        style: TextStyle(
                          fontSize: AppFontSize.fontSize16,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF171A2B),
                        ),
                      ),

                      const SizedBox(height: 5),

                      // DESCRIPTION
                      if (topUp.description != null &&
                          topUp.description!.isNotEmpty)
                        AppText(
                          topUp.description!,
                          style: TextStyle(
                            fontSize: AppFontSize.fontSize12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF666666),
                          ),
                        ),

                      const SizedBox(height: 16),

                      // CREDITS
                      Row(
                        children: [
                          const Icon(
                            Icons.auto_awesome,
                            color: Color(0xFFFF2027),
                            size: 20,
                          ),
                          const SizedBox(width: 7),
                          AppText(
                            "${topUp.quantity ?? 0} AI Credits",
                            style: TextStyle(
                              fontSize: AppFontSize.fontSize16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 18),

                      // =================================================
                      // ORIGINAL PRICE (0 / null na hide)
                      // =================================================
                      if (_hasStrikePrice(topUp.strikePrice)) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            AppText(
                              "Original Price",
                              style: TextStyle(
                                fontSize: AppFontSize.fontSize16,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF777777),
                              ),
                            ),
                            AppText(
                              "₹${topUp.strikePrice}",
                              style: TextStyle(
                                fontSize: AppFontSize.fontSize16,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF888888),
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 9),
                      ],

                      // =================================================
                      // ACTUAL PRICE
                      // =================================================
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          AppText(
                            "Actual Price",
                            style: TextStyle(
                              fontSize: AppFontSize.fontSize16,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF171A2B),
                            ),
                          ),
                          AppText(
                            "₹${topUp.price ?? "0"}",
                            style: TextStyle(
                              fontSize: AppFontSize.fontSize16,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFFFF2027),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 10),

                      // GST
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          AppText(
                            "GST",
                            style: TextStyle(
                              fontSize: AppFontSize.fontSize10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          AppText(
                            "₹${topUp.gstAmount ?? "0"}",
                            style: TextStyle(
                              fontSize: AppFontSize.fontSize10,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF555555),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 12),

                      const Divider(),

                      const SizedBox(height: 8),

                      // TOTAL
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          AppText(
                            "Total Price",
                            style: TextStyle(
                              fontSize: AppFontSize.fontSize13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          AppText(
                            "₹${topUp.totalPrice ?? "0"}",
                            style: TextStyle(
                              fontSize: AppFontSize.fontSize18,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFFFF2027),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // =================================================
                // BUY BUTTON
                // =================================================
                StatefulBuilder(
                  builder: (context, setButtonState) => SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: starting
                          ? null
                          : () async {
                        setButtonState(() => starting = true);
                        final paymentData = await provider.quotaAiPack(
                          topUp.uid ?? '',
                        );
                        if (context.mounted) {
                          setButtonState(() => starting = false);
                        }
                        final orderId = paymentData?.orderId;
                        if (orderId == null) {
                          if (!context.mounted) return;
                          AppToast.show(
                            context,
                            'Unable to start payment',
                            type: ToastType.error,
                          );
                          return;
                        }

                        final total = num.tryParse('${topUp.totalPrice}');
                        final options = {
                          'key': ApiEndpoints.razorpayKey,
                          // paise
                          if (total != null) 'amount': (total * 100).round(),
                          'currency': 'INR',
                          'order_id': orderId,
                          'name': 'MMB',
                          'description': 'AI Credits',
                        };

                        debugPrint("========== RAZORPAY OPTIONS ==========");
                        debugPrint("KEY: ${options['key']}");
                        debugPrint("AMOUNT: ${options['amount']}");
                        debugPrint("CURRENCY: ${options['currency']}");
                        debugPrint("ORDER ID: ${options['order_id']}");
                        debugPrint("======================================");

                        razorpay.open(options);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFF2027),
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: const Color(0xFFFF2027),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: starting
                          ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                          : AppText(
                        "BUY NOW",
                        style: TextStyle(
                          fontSize: AppFontSize.fontSize18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------
  // AI CREDIT CHECK
  // ------------------------------------------------------------

  bool _isAiCredits(Feature feature) {
    final label = feature.label?.trim().toLowerCase() ?? "";

    final key = feature.key?.trim().toLowerCase() ?? "";

    return label.contains("ai credit") ||
        key.contains("ai_credit") ||
        key.contains("ai-credits");
  }

  // ------------------------------------------------------------
  // HELPERS
  // ------------------------------------------------------------

  bool _hasStrikePrice(Object? value) {
    final price = num.tryParse('${value ?? ''}'.replaceAll(',', '')) ?? 0;
    return price > 0;
  }

  double _toDouble(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 0;
    }

    return double.tryParse(value.replaceAll(",", "")) ?? 0;
  }

  double _calculateProgress(double used, double limit) {
    if (limit <= 0) {
      return 0;
    }

    return (used / limit).clamp(0.0, 1.0);
  }

  String _formatNumber(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }

    return value.toStringAsFixed(1);
  }

  String _formatDate(DateTime date) {
    const months = [
      "Jan",
      "Feb",
      "Mar",
      "Apr",
      "May",
      "Jun",
      "Jul",
      "Aug",
      "Sep",
      "Oct",
      "Nov",
      "Dec",
    ];

    return "${date.day.toString().padLeft(2, '0')} "
        "${months[date.month - 1]} "
        "${date.year}";
  }
}