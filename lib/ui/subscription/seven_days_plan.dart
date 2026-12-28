import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/appbar_widget.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';

const _kRed = Color(0xFFED2024);
const _kNavy = Color(0xFF14163A);
const _kPageBg = Color(0xFFFCFAF7);

/// "My Subscription" for an access pass. All values come from the API.
/// [isEnded] false -> pass is running, true -> pass is over.
class SevenDayPassScreen extends StatelessWidget {
  final bool isEnded;
  final DateTime endDate;
  final String planName;

  /// Pass length in days (0 when the start date is missing).
  final int days;

  /// `features` array of the API response.
  final List<Map> features;

  const SevenDayPassScreen({
    super.key,
    required this.isEnded,
    required this.endDate,
    required this.planName,
    required this.days,
    required this.features,
  });

  /// Builds the screen from the subscription API response (full response or
  /// its `data` object). Returns null when it is not an access pass.
  static SevenDayPassScreen? fromResponse(Map<String, dynamic>? json) {
    final data = json?['data'] ?? json;
    if (data is! Map) return null;

    final sub = data['subscription'];
    if (sub is! Map || sub['sub_type'] != 'access_pass') return null;

    final end = DateTime.tryParse('${sub['ends_at']}');
    if (end == null) return null;

    final start = DateTime.tryParse('${sub['starts_at']}');
    final plan = data['plan'];
    final features = data['features'];

    return SevenDayPassScreen(
      planName: (plan is Map ? plan['name']?.toString() : null) ?? 'Access Pass',
      days: start == null ? 0 : (end.difference(start).inHours / 24).round(),
      features: features is List ? features.whereType<Map>().toList() : [],
      isEnded: sub['status'] != 'active' || DateTime.now().isAfter(end),
      endDate: end,
    );
  }

  String get _endDateText {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final d = endDate.toLocal();
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  void _openPlans(BuildContext context) {
    Navigator.pushNamed(
      context,
      '/FreePlanScreen',
      arguments: {'showSkip': false},
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kPageBg,
      appBar: CustomAppBar(title: "My Subscription", showRightIcon: false),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.all(16.w),
                children: [
                  _statusCard(),
                  if (features.isNotEmpty) ...[
                    SizedBox(height: 24.h),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10.w),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppText(
                            isEnded
                                ? 'What you have on Free'
                                : 'What you have now',
                            style: TextStyle(
                              color: Colors.black87,
                              fontSize: AppFontSize.fontSize15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(height: 6.h),
                          for (final f in features)
                            _benefit('${f['label'] ?? ''}', _featureValue(f)),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            _bottomArea(context),
          ],
        ),
      ),
    );
  }

  /// "Unlimited", or "remaining / limit" for counted features.
  String _featureValue(Map f) {
    if (f['unlimited'] == true) return 'Unlimited';

    final limit = f['effective_limit'] ?? f['limit'];
    if (limit == null) return '-';

    return '${f['remaining'] ?? limit} / $limit';
  }

  Widget _statusCard() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: const Color(0xFFFFE5E5),
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: const Color(0xFFFFD0D0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20.r),
            ),
            child: AppText(
              isEnded
                  ? 'Plan Ended'
                  : (days > 0 ? '$days Day All Access' : planName),
              style: TextStyle(
                color: Colors.black,
                fontSize: AppFontSize.fontSize12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          SizedBox(height: 12.h),
          AppText(
            isEnded
                ? 'Your ${days > 0 ? '$days-day ' : ''}$planName has ended'
                : 'Your $planName is on until $_endDateText',
            style: TextStyle(
              color: Colors.black,
              fontSize: AppFontSize.fontSize16,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
          SizedBox(height: 8.h),
          AppText(
            isEnded
                ? 'You are on the Free plan now. Your designs and brand are safe.'
                : 'This is a one-time pass, so there is no autopay and nothing '
                "for you to cancel. You won't be charged again.",
            style: TextStyle(
              color: Colors.black54,
              fontSize: AppFontSize.fontSize12,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _benefit(String title, String value) {
    final style = TextStyle(
      color: Colors.black54,
      fontSize: AppFontSize.fontSize15,
    );

    return Padding(
      padding: EdgeInsets.symmetric(vertical: 6.h),
      child: Row(
        children: [
          Icon(Icons.check_circle, color: _kRed, size: 18.sp),
          SizedBox(width: 8.w),
          Expanded(child: AppText(title, style: style)),
          AppText(value, style: style),
        ],
      ),
    );
  }

  Widget _bottomArea(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 16.h),
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            height: 53,
            child: OutlinedButton(
              onPressed: () => Navigator.pushNamed(context, "/ManagePlanScreen"),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFFFF2027), width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                "MANAGE PLAN",
                style: TextStyle(
                  color: Color(0xFFFF2027),
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 46.h,
            child: ElevatedButton(
              onPressed: () => _openPlans(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: _kRed,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12.r),
                ),
              ),
              child: AppText(
                isEnded ? 'SEE PLANS' : 'CHOOSE A PLAN',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: AppFontSize.fontSize14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (!isEnded) ...[
            SizedBox(height: 12.h),
            AppText(
              "Pick a plan anytime. There's no need to wait for the pass to end.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.black54,
                fontSize: AppFontSize.fontSize12,
              ),
            ),
          ],
        ],
      ),
    );
  }
}