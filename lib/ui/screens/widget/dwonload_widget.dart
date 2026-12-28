import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/ui/industry/widgets/social_connect_service.dart';

import '../../../utils/theme/app.colors.dart';

class ShareItem {
  final String title;
  final String asset;
  final VoidCallback? onTap;

  /// Set pannina, icon keela Connect button varum.
  final SocialPlatform? connect;

  const ShareItem(this.title, this.asset, {this.onTap, this.connect});
}

class CommonShareBottomSheet {
  static void show({
    required BuildContext context,
    required bool isDark,
    required VoidCallback onDownload,
    required VoidCallback onInstagram,
    required VoidCallback onFacebook,
    required VoidCallback onWhatsApp,
    // false -> Instagram / Facebook / WhatsApp sheet-la kaattaadhu
    // (premium / locked template-ku). Default true, so pazhaya calls break aagaadhu.
    bool showSocialShare = true,
    // கீழே உள்ளவை இப்போ காட்டப்படாது. பழைய calls உடையாம இருக்க வெச்சிருக்கேன்.
    VoidCallback? onX,
    VoidCallback? onLinkedIn,
    VoidCallback? onPinterest,
    VoidCallback? onBoost,
    VoidCallback? onMessenger,
    VoidCallback? onDrive,
    VoidCallback? onCopyLink,
    VoidCallback? onCaption,
    VoidCallback? onSchedule,
  }) {
    final shareItems = <ShareItem>[
      ShareItem('Download', 'assets/images/template_download.png',
          onTap: onDownload),
      if (showSocialShare) ...[
        ShareItem('Instagram', 'assets/images/instagram.png',
            onTap: onInstagram),
        ShareItem('Facebook', 'assets/images/facebook.png',
            onTap: onFacebook),
        ShareItem('WhatsApp', 'assets/images/whatsapp.png',
            onTap: onWhatsApp),
      ],
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetContext).size.height * 0.92,
            ),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(22.w, 10.h, 22.w, 20.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 70.w,
                      height: 5.h,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade400,
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                    ),
                  ),
                  SizedBox(height: 14.h),
                  Row(
                    children: [
                      Text(
                        'Share',
                        style: TextStyle(
                          color: isDark ? Colors.white : AppColors.darkBlack,
                          fontSize: 24.sp,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close, color: Colors.red),
                      ),
                    ],
                  ),
                  SizedBox(height: 20.h),
                  _section(
                    context: sheetContext,
                    items: shareItems,
                    isDark: isDark,
                  ),
                  SizedBox(height: 16.h),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static Widget _section({
    required BuildContext context,
    required List<ShareItem> items,
    required bool isDark,
  }) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: items.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 16.h,
        crossAxisSpacing: 8.w,
        mainAxisExtent: 54.w + 62.h,
      ),
      itemBuilder: (context, index) {
        final item = items[index];

        return Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(12.r),
              onTap: item.onTap == null
                  ? null
                  : () {
                Navigator.pop(context);
                item.onTap!();
              },
              child: Column(
                children: [
                  Container(
                    width: 54.w,
                    height: 54.w,
                    padding: EdgeInsets.all(13.w),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFE4E5),
                      borderRadius: BorderRadius.circular(16.r),
                    ),
                    child: Image.asset(item.asset, fit: BoxFit.contain),
                  ),
                  SizedBox(height: 8.h),
                  Text(
                    item.title,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isDark ? Colors.white : Colors.black87,
                      fontSize: 11.sp,
                    ),
                  ),
                ],
              ),
            ),
            if (item.connect != null) ...[
              SizedBox(height: 6.h),
              _ConnectButton(platform: item.connect!),
            ],
          ],
        );
      },
    );
  }
}

class _ConnectButton extends StatefulWidget {
  final SocialPlatform platform;

  const _ConnectButton({required this.platform});

  @override
  State<_ConnectButton> createState() => _ConnectButtonState();
}

class _ConnectButtonState extends State<_ConnectButton> {
  bool _loading = false;

  Future<void> _onPressed(bool connected) async {
    if (connected) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          content: const Text('Facebook & Instagram disconnect pannanuma?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Disconnect'),
            ),
          ],
        ),
      );
      if (yes == true) await SocialConnectService.disconnect();
      return;
    }

    setState(() => _loading = true);
    final error = await SocialConnectService.connect(widget.platform);
    if (!mounted) return;
    setState(() => _loading = false);

    if (error != null) {
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          content: Text(error),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: SocialConnectService.notifierFor(widget.platform),
      builder: (context, connected, _) {
        final color = connected ? Colors.green : Colors.red;

        return SizedBox(
          width: double.infinity,
          height: 26.h,
          child: OutlinedButton(
            onPressed: _loading ? null : () => _onPressed(connected),
            style: OutlinedButton.styleFrom(
              padding: EdgeInsets.symmetric(horizontal: 2.w),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              foregroundColor: color,
              side: BorderSide(color: color),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8.r),
              ),
            ),
            child: _loading
                ? SizedBox(
              width: 12.w,
              height: 12.w,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: color,
              ),
            )
                : FittedBox(
              child: Text(
                connected ? 'Connected' : 'Connect',
                style: TextStyle(fontSize: 10.sp),
              ),
            ),
          ),
        );
      },
    );
  }
}