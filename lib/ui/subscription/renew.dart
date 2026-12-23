import 'package:flutter/material.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';

const _kRed = Color(0xFFED2024);
const _kDark = Color(0xFF171A2B);

/// Shown when auto-pay is off OR the renewal is cancelled.
class RenewalOffView extends StatelessWidget {
  final String planName;
  final DateTime? endDate;
  final int daysRemaining;
  final double progress;
  final String paymentText;
  final VoidCallback onKeepPlan;

  const RenewalOffView({
    super.key,
    required this.planName,
    required this.endDate,
    required this.daysRemaining,
    required this.progress,
    required this.paymentText,
    required this.onKeepPlan,
  });

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sept', 'Oct', 'Nov', 'Dec',
  ];

  String _date({bool withYear = true}) {
    final d = endDate?.toLocal();
    if (d == null) return '-';
    final text = '${d.day} ${_months[d.month - 1]}';
    return withYear ? '$text ${d.year}' : text;
  }

  /// "Basic" -> "Basic plan", "Basic Plan" stays as it is.
  String get _planLabel =>
      planName.toLowerCase().endsWith('plan') ? planName : '$planName plan';

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _statusCard(),
                const SizedBox(height: 30),
                _daysCircle(),
                const SizedBox(height: 30),
                _detailsCard(),
              ],
            ),
          ),
        ),
        _bottomArea(context),
      ],
    );
  }

  Widget _statusCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFE5E5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFD0D0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: AppText(
              'Renewal Off',
              style: TextStyle(
                color: Colors.black,
                fontSize: AppFontSize.fontSize12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 14),
          AppText(
            'Your $_planLabel is active until ${_date()}',
            style: TextStyle(
              color: Colors.black,
              fontSize: AppFontSize.fontSize17,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 8),
          AppText(
            "You turned off renewal, so we won't charge you again. "
                'Everything below stays yours until then. '
                'After that, you move to the Free plan.',
            style: TextStyle(
              color: Colors.black54,
              fontSize: AppFontSize.fontSize12,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _daysCircle() {
    return SizedBox(
      width: 145,
      height: 145,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CircularProgressIndicator(
            value: progress,
            strokeWidth: 10,
            backgroundColor: const Color(0xFFEDEBE7),
            valueColor: const AlwaysStoppedAnimation<Color>(_kRed),
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AppText(
                    '$daysRemaining',
                    style: TextStyle(
                      color: _kDark,
                      fontSize: AppFontSize.fontSize36,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: AppText(
                      'Days',
                      style: TextStyle(
                        color: _kDark,
                        fontSize: AppFontSize.fontSize14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
              AppText(
                'TILL RENEWAL',
                style: TextStyle(
                  color: const Color(0xFF666666),
                  fontSize: AppFontSize.fontSize10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _detailsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE4E0DB)),
      ),
      child: Column(
        children: [
          _row('Renews on', _date()),
          const SizedBox(height: 14),
          _row('Auto Renewal', 'OFF', color: _kRed),
          const SizedBox(height: 14),
          _row('Payment Method', paymentText),
        ],
      ),
    );
  }

  Widget _row(String title, String value, {Color color = _kDark}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        AppText(
          title,
          style: TextStyle(
            color: const Color(0xFF666666),
            fontSize: AppFontSize.fontSize14,
          ),
        ),
        Flexible(
          child: AppText(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              color: color,
              fontSize: AppFontSize.fontSize14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _bottomArea(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        children: [
          // MANAGE PLAN
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton(
              onPressed: () {
                Navigator.pushNamed(context, '/ManagePlanScreen');
              },
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                side: const BorderSide(color: _kRed, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: AppText(
                'MANAGE PLAN',
                style: TextStyle(
                  color: _kRed,
                  fontSize: AppFontSize.fontSize14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // KEEP MY PLAN
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: onKeepPlan,
              style: ElevatedButton.styleFrom(
                backgroundColor: _kRed,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: AppText(
                'KEEP MY PLAN',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: AppFontSize.fontSize14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          AppText(
            'No charge today. Your plan renews on ${_date(withYear: false)}.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.black54,
              fontSize: AppFontSize.fontSize12,
            ),
          ),
        ],
      ),
    );
  }
}