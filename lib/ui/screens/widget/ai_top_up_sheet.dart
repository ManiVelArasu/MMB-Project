import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/core/api/api_endpoints.dart';
import 'package:mmb_app/network/provider/plan_provider.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:mmb_app/widgets/button_widget.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

import '../../../Api Model/ai_top_up_model.dart' show AiTopUpData;

/// Same "Top Up AI Credits" flow as the Plan Usage screen, reusable anywhere.
///
/// ```dart
/// final bought = await AiTopUp.show(context);
/// ```
/// Returns true when the payment was verified and credits were added.
class AiTopUp {
  AiTopUp._();

  static bool _open = false;

  static Future<bool> show(BuildContext context) async {
    if (_open) return false; // ignore double taps
    _open = true;
    try {
      return await _AiTopUpFlow(context).start();
    } finally {
      _open = false;
    }
  }
}

class _AiTopUpFlow {
  _AiTopUpFlow(this._context)
      : _overlay = Overlay.of(_context, rootOverlay: true);

  final BuildContext _context;
  final OverlayState _overlay;

  final PlanProvider _plan = PlanProvider();
  Razorpay? _razorpay;

  BuildContext? _buyContext;
  bool _purchased = false;

  /// Small dialog instead of the red error toast.
  Future<void> _showNoPacksDialog() {
    return showDialog<void>(
      context: _context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
        content: const Text(
          'No credit packs are on sale right now.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: Colors.black87),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'OK',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Future<bool> start() async {
    try {
      final ok = await _plan.fetchAiTopUp();
      if (!_context.mounted) return false;
      if (!ok) {
        AppToast.showOn(
          _overlay,
          _plan.aiTopUpError ?? 'Unable to load AI credit plans',
          type: ToastType.error,
        );
        return false;
      }

      final plans = _plan.aiTopUpData;
      if (plans.isEmpty) {
        await _showNoPacksDialog();
        return false;
      }

      final selected = await _showSelectSheet(plans);
      if (selected == null || !_context.mounted) return false;

      _razorpay = Razorpay()
        ..on(Razorpay.EVENT_PAYMENT_SUCCESS, _onSuccess)
        ..on(Razorpay.EVENT_PAYMENT_ERROR, _onError)
        ..on(Razorpay.EVENT_EXTERNAL_WALLET, _onWallet);

      await _showBuySheet(selected);
      return _purchased;
    } finally {
      _razorpay?.clear();
      _plan.dispose();
    }
  }

  // ───────────────────────── payment callbacks ─────────────────────────

  Future<void> _onSuccess(PaymentSuccessResponse r) async {
    if (r.orderId == null || r.paymentId == null || r.signature == null) {
      debugPrint('Razorpay response data missing');
      return;
    }

    final ok = await _plan.verifyAiPayment(
      razorpayOrderId: r.orderId!,
      razorpayPaymentId: r.paymentId!,
      razorpaySignature: r.signature!,
    );

    if (ok) {
      _purchased = true;
      final ctx = _buyContext;
      if (ctx != null && ctx.mounted) Navigator.of(ctx).pop();
      AppToast.showOn(
        _overlay,
        'AI Credits added successfully',
        type: ToastType.success,
      );
    } else {
      AppToast.showOn(
        _overlay,
        _plan.cancelPlanError ?? 'Payment verification failed',
        type: ToastType.error,
      );
    }
  }

  void _onError(PaymentFailureResponse r) {
    debugPrint('AI credit payment failed: ${r.code} ${r.message}');
  }

  void _onWallet(ExternalWalletResponse r) {
    debugPrint('External wallet: ${r.walletName}');
  }

  // ───────────────────────── sheet 1 : select plan ─────────────────────────

  Future<AiTopUpData?> _showSelectSheet(List<AiTopUpData> plans) {
    int selectedIndex = 0;

    return showModalBottomSheet<AiTopUpData>(
      context: _context,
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
                    _handle(5),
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
                          onTap: () =>
                              setSheetState(() => selectedIndex = index),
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
                                        if (plan.strikePrice != null) ...[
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
                      buttonPress: () =>
                          Navigator.pop(sheetContext, plans[selectedIndex]),
                      title: 'CONTINUE',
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

  // ───────────────────────── sheet 2 : buy ─────────────────────────

  Future<void> _showBuySheet(AiTopUpData topUp) {
    bool starting = false;

    return showModalBottomSheet<void>(
      context: _context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        _buyContext = sheetContext;
        return StatefulBuilder(
          builder: (context, setSheetState) {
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
                    _handle(4),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: AppText(
                            'Top Up AI Credits',
                            style: TextStyle(
                              fontSize: AppFontSize.fontSize16,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF171A2B),
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(sheetContext),
                          icon: Icon(
                            Icons.close,
                            size: 21,
                            color: AppColors.appRed,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 15),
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
                          if (topUp.badge != null &&
                              topUp.badge!.toString().isNotEmpty)
                            Container(
                              margin: const EdgeInsets.only(bottom: 12),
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
                          AppText(
                            topUp.name ?? 'AI Credits',
                            style: TextStyle(
                              fontSize: AppFontSize.fontSize16,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF171A2B),
                            ),
                          ),
                          const SizedBox(height: 5),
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
                          Row(
                            children: [
                              const Icon(
                                Icons.auto_awesome,
                                color: Color(0xFFFF2027),
                                size: 20,
                              ),
                              const SizedBox(width: 7),
                              AppText(
                                '${topUp.quantity ?? 0} AI Credits',
                                style: TextStyle(
                                  fontSize: AppFontSize.fontSize16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          if (topUp.strikePrice != null) ...[
                            _priceRow(
                              'Original Price',
                              '₹${topUp.strikePrice}',
                              size: AppFontSize.fontSize16,
                              labelColor: const Color(0xFF777777),
                              valueColor: const Color(0xFF888888),
                              strike: true,
                            ),
                            const SizedBox(height: 9),
                          ],
                          _priceRow(
                            'Actual Price',
                            '₹${topUp.price ?? '0'}',
                            size: AppFontSize.fontSize16,
                            labelColor: const Color(0xFF171A2B),
                            valueColor: const Color(0xFFFF2027),
                          ),
                          const SizedBox(height: 10),
                          _priceRow(
                            'GST',
                            '₹${topUp.gstAmount ?? '0'}',
                            size: AppFontSize.fontSize10,
                            labelColor: Colors.black,
                            valueColor: const Color(0xFF555555),
                          ),
                          const SizedBox(height: 12),
                          const Divider(),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              AppText(
                                'Total Price',
                                style: TextStyle(
                                  fontSize: AppFontSize.fontSize13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              AppText(
                                '₹${topUp.totalPrice ?? '0'}',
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
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: starting
                            ? null
                            : () async {
                          setSheetState(() => starting = true);
                          await _startPayment(topUp);
                          if (sheetContext.mounted) {
                            setSheetState(() => starting = false);
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFF2027),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: AppText(
                          'BUY NOW',
                          style: TextStyle(
                            fontSize: AppFontSize.fontSize18,
                            fontWeight: FontWeight.w700,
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
      },
    ).whenComplete(() => _buyContext = null);
  }

  Future<bool> _startPayment(AiTopUpData topUp) async {
    final paymentData = await _plan.quotaAiPack(topUp.uid ?? '');
    final orderId = paymentData?.orderId;
    if (orderId == null) {
      AppToast.showOn(
        _overlay,
        'Unable to start payment',
        type: ToastType.error,
      );
      return false;
    }

    final total = num.tryParse('${topUp.totalPrice}');
    _razorpay?.open({
      'key': ApiEndpoints.razorpayKey,
      if (total != null) 'amount': (total * 100).round(), // paise
      'currency': 'INR',
      'order_id': orderId,
      'name': 'MMB',
      'description': 'AI Credits',
    });
    return true;
  }

  // ───────────────────────── small widgets ─────────────────────────

  Widget _handle(double height) => Center(
    child: Container(
      width: 45,
      height: height,
      decoration: BoxDecoration(
        color: Colors.grey.shade300,
        borderRadius: BorderRadius.circular(10),
      ),
    ),
  );

  Widget _priceRow(
      String label,
      String value, {
        required double size,
        required Color labelColor,
        required Color valueColor,
        bool strike = false,
      }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        AppText(
          label,
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w700,
            color: labelColor,
          ),
        ),
        AppText(
          value,
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w700,
            color: valueColor,
            decoration: strike ? TextDecoration.lineThrough : null,
          ),
        ),
      ],
    );
  }
}