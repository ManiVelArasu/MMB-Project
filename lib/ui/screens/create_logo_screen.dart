import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/ai_app_bar.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/network/provider/ai_hub_provider.dart';
import 'package:mmb_app/ui/screens/widget/ai_design_widget.dart';
import 'package:mmb_app/ui/screens/widget/ai_credit_gate.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:provider/provider.dart';

import '../../component/app_toast.dart';
import '../../network/provider/common_provider.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;

const _kRed = Color(0xFFEE1F25);
const _kPink = Color(0xFFFFE0E0);

class CreateLogoScreen extends StatelessWidget {
  const CreateLogoScreen({super.key, this.fromEditor = false});

  /// true: opened from the editor -> "ADD TO EDITOR" button is shown.
  final bool fromEditor;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AiHubProvider(),
      child: _CreateLogoView(fromEditor: fromEditor),
    );
  }
}

class _CreateLogoView extends StatefulWidget {
  const _CreateLogoView({this.fromEditor = false});

  final bool fromEditor;

  @override
  State<_CreateLogoView> createState() => _CreateLogoViewState();
}

class _CreateLogoViewState extends State<_CreateLogoView> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// Waits for the generated logo to load, then scrolls down to it.
  Future<void> _scrollToLogo(String url) async {
    await precacheImage(
      CachedNetworkImageProvider(url),
      context,
      onError: (_, __) {},
    );
    // let the image take its final height
    await Future.delayed(const Duration(milliseconds: 300));
    if (!mounted || !_scrollController.hasClients) return;

    await _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOut,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final dynamic common = context.read<CommonProvider>();
      String read(List<dynamic Function()> getters) {
        for (final g in getters) {
          try {
            final v = g()?.toString().trim() ?? '';
            if (v.isNotEmpty) return v;
          } catch (_) {}
        }
        return '';
      }

      final name = read([
            () => common.business?.name,
            () => common.me?.data.name,
      ]);
      final category = read([() => common.business?.businessCategory?.name]);
      context.read<AiHubProvider>().setLogoBusinessInfo(
        name: name,
        category: category,
      );
    });
  }

  Future<void> _onGenerate() async {
    final provider = context.read<AiHubProvider>();
    // Credits finished -> plan screen.
    if (!await ensureAiCredits(context, provider) || !mounted) return;
    final ok = await provider.generateLogo();
    if (!mounted) return;
    if (!ok && provider.logoErrorMessage != null) {
      AppToast.show(context, provider.logoErrorMessage!, type: ToastType.error);
    }

    final url = provider.generatedLogoUrl;
    if (ok && url != null && url.isNotEmpty) {
      await _scrollToLogo(url);
    }
  }

  bool _downloading = false;

  Future<void> _onDownload() async {
    final url = context.read<AiHubProvider>().generatedLogoUrl;
    if (url == null || url.isEmpty || _downloading) return;

    // keep the overlay, context may be gone after the download
    final overlay = Overlay.of(context, rootOverlay: true);

    setState(() => _downloading = true);
    try {
      if (!await Gal.hasAccess(toAlbum: true) &&
          !await Gal.requestAccess(toAlbum: true)) {
        AppToast.showOn(
          overlay,
          'Gallery permission is required',
          type: ToastType.error,
        );
        return;
      }

      AppToast.showOn(overlay, 'Downloading logo...');

      final response = await http.get(Uri.parse(url));
      if (response.statusCode != 200) {
        throw Exception('Logo download failed');
      }

      await Gal.putImageBytes(
        response.bodyBytes,
        album: 'MMB',
        name: 'logo_${DateTime.now().millisecondsSinceEpoch}',
      );

      AppToast.showOn(
        overlay,
        'Logo saved to gallery',
        type: ToastType.success,
      );
    } catch (e) {
      debugPrint('Logo download error: $e');
      AppToast.showOn(overlay, 'Download failed', type: ToastType.error);
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AiHubProvider>();

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: BackAppBar(
        title: 'Create Your Logo',
        onBack: () {
          Navigator.pop(context);
        },
        trailing: _creditsBadge(p),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: 18.h),
              AppText(
                'Create Your Logo',
                style: TextStyle(fontSize: 22.sp, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 8.h),
              AppText(
                "We'll generate logo concepts based on your business and style preferences.",
                style: TextStyle(
                  fontSize: 16.sp,
                  color: Colors.grey.shade600,
                  height: 1.3,
                ),
              ),
              SizedBox(height: 16.h),

              _businessInfo(p),
              SizedBox(height: 20.h),

              _taglineField(p),
              SizedBox(height: 8.h),
              _aiCheckbox(p),
              SizedBox(height: 18.h),

              _sectionTitle('Logo style', '(Choose up to 2 styles)'),
              SizedBox(height: 12.h),
              Wrap(
                spacing: 8.w,
                runSpacing: 10.h,
                children: [for (final s in p.logoStyles) _styleChip(p, s)],
              ),
              SizedBox(height: 22.h),

              _sectionTitle('Preferred Brand Colors', '(Choose up to 2)'),
              SizedBox(height: 12.h),
              _colorGrid(p),
              SizedBox(height: 22.h),

              SizedBox(
                width: double.infinity,
                height: 52.h,
                child: ElevatedButton(
                  onPressed: p.isGeneratingLogo ? null : _onGenerate,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kRed,
                    disabledBackgroundColor: _kRed.withValues(alpha: 0.6),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14.r),
                    ),
                  ),
                  child: p.isGeneratingLogo
                      ? SizedBox(
                    width: 22.w,
                    height: 22.w,
                    child: const CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                      : AppText(
                    'GENERATE',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16.sp,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),

              if (p.generatedLogoUrl != null) ...[
                SizedBox(height: 20.h),
                ClipRRect(
                  borderRadius: BorderRadius.circular(16.r),
                  child: CachedNetworkImage(
                    imageUrl: p.generatedLogoUrl!,
                    width: double.infinity,
                    fit: BoxFit.contain,
                    placeholder: (_, __) => SizedBox(
                      height: 200.h,
                      child: const Center(child: CircularProgressIndicator()),
                    ),
                    errorWidget: (_, __, ___) => SizedBox(
                      height: 200.h,
                      child: const Center(child: Icon(Icons.broken_image)),
                    ),
                  ),
                ),
                SizedBox(height: 14.h),
                SizedBox(
                  width: double.infinity,
                  height: 50.h,
                  child: OutlinedButton.icon(
                    onPressed: _downloading ? null : _onDownload,
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: _kRed),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14.r),
                      ),
                    ),
                    icon: _downloading
                        ? SizedBox(
                      width: 18.w,
                      height: 18.w,
                      child: const CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _kRed,
                      ),
                    )
                        : Icon(
                      Icons.download_rounded,
                      color: _kRed,
                      size: 20.sp,
                    ),
                    label: Text(
                      'DOWNLOAD',
                      style: TextStyle(
                        color: _kRed,
                        fontSize: 15.sp,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                // Only when the editor opened this tool.
                if (widget.fromEditor) ...[
                  SizedBox(height: 10.h),
                  SizedBox(
                    width: double.infinity,
                    height: 50.h,
                    child: ElevatedButton(
                      onPressed: () =>
                          Navigator.pop(context, p.generatedLogoUrl),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kRed,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14.r),
                        ),
                      ),
                      child: AppText(
                        'ADD TO EDITOR',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15.sp,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
              SizedBox(height: 16.h),
            ],
          ),
        ),
      ),
    );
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

  // ---------- widgets ----------

  Widget _businessInfo(AiHubProvider p) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(10.r),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F3F3),
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText(
            'Business Info',
            style: TextStyle(fontSize: 13.sp, color: Colors.black87),
          ),
          SizedBox(height: 6.h),
          _infoTile('BUSINESS NAME', p.logoBusinessName),
          SizedBox(height: 8.h),
          _infoTile('CATEGORY - SPECIALIZATION', p.logoCategory),
        ],
      ),
    );
  }

  Widget _infoTile(String label, String value) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10.r),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText(label, style: TextStyle(fontSize: 9.sp, color: _kRed)),
          SizedBox(height: 2.h),
          AppText(
            value.isEmpty ? '-' : value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _taglineField(AiHubProvider p) {
    return TextField(
      controller: p.logoTaglineController,
      style: TextStyle(fontSize: 14.sp),
      decoration: InputDecoration(
        hintText: 'Enter your tagline (Optional)',
        hintStyle: TextStyle(fontSize: 13.sp, color: Colors.black87),
        contentPadding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 16.h),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12.r),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12.r),
          borderSide: const BorderSide(color: _kRed),
        ),
      ),
    );
  }

  Widget _aiCheckbox(AiHubProvider p) {
    return InkWell(
      onTap: () => p.setGenerateTaglineWithAi(!p.generateTaglineWithAi),
      child: Row(
        children: [
          SizedBox(
            width: 32.w,
            height: 32.w,
            child: Checkbox(
              value: p.generateTaglineWithAi,
              activeColor: _kRed,
              onChanged: p.setGenerateTaglineWithAi,
            ),
          ),
          AppText('Generate using AI', style: TextStyle(fontSize: 14.sp)),
        ],
      ),
    );
  }

  Widget _sectionTitle(String bold, String light) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$bold ',
            style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w600),
          ),
          TextSpan(
            text: light,
            style: TextStyle(fontSize: 14.sp, color: Colors.black87),
          ),
        ],
      ),
    );
  }

  Widget _styleChip(AiHubProvider p, String label) {
    final selected = p.selectedLogoStyles.contains(label);
    return InkWell(
      borderRadius: BorderRadius.circular(8.r),
      onTap: () => p.toggleLogoStyle(label),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
        decoration: BoxDecoration(
          color: selected ? _kPink : const Color(0xFFEDEDED),
          borderRadius: BorderRadius.circular(8.r),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              Container(
                width: 14.w,
                height: 14.w,
                decoration: const BoxDecoration(
                  color: _kRed,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.check, color: Colors.white, size: 10.sp),
              ),
              SizedBox(width: 5.w),
            ],
            AppText(
              label,
              style: TextStyle(
                fontSize: 14.sp,
                color: selected ? _kRed : Colors.black87,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _colorGrid(AiHubProvider p) {
    return Container(
      padding: EdgeInsets.symmetric(vertical: 6.h),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: p.logoColors.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 5,
          mainAxisSpacing: 10.h,
          crossAxisSpacing: 10.w,
        ),
        itemBuilder: (_, i) {
          final c = p.logoColors[i];
          final selected = p.selectedLogoColors.contains(c.name);
          return InkWell(
            borderRadius: BorderRadius.circular(10.r),
            onTap: () => p.toggleLogoColor(c.name),
            child: Container(
              padding: EdgeInsets.all(4.r),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10.r),
                border: Border.all(
                  color: selected ? _kRed : Colors.transparent,
                  width: 1.5,
                ),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SweepGradient(
                    colors: [c.dark, c.light, c.dark, c.light, c.dark],
                    stops: const [0, 0.25, 0.5, 0.75, 1],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class LogoColorOption {
  const LogoColorOption(this.name, this.dark, this.light);

  final String name;
  final Color dark;
  final Color light;
}