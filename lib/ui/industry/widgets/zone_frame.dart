import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/network/provider/business_provider.dart';
import 'package:mmb_app/network/provider/businessprofile_provider.dart';
import 'package:mmb_app/ui/industry/widgets/active_brand_frame.dart';
import 'package:mmb_app/ui/industry/widgets/brand_profile_resolver.dart';
import 'package:mmb_app/ui/industry/widgets/frame_content.dart';
import 'package:mmb_app/ui/industry/widgets/frame_images.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:provider/provider.dart';

/// Frames of the user, shown on the Home "My Zone" card (FRAME arrows).
class ZoneFrame extends ChangeNotifier {
  ZoneFrame._();

  static final ZoneFrame instance = ZoneFrame._();

  BusinessProfileProvider? _profile;
  int _index = -1;
  bool _stale = true;
  bool _busy = false;
  bool _visible = false;
  int _count = 0;
  int _session = 0; // changes on logout

  bool get isBusy => _busy;

  bool get needsLoad => _stale && !_busy;

  /// false when the user has no frame: the normal logo + strip is shown.
  bool get isVisible => _visible && ActiveBrandFrame.instance.isActive;

  /// Reloads the frame list (new frames may be added).
  /// Call this also after the profile image / logo is changed, so the
  /// My Zone frame picks up the new image.
  void markStale() {
    _stale = true;
    notifyListeners();
  }

  void reset() {
    _session++;
    _profile = null;
    _index = -1;
    _stale = true;
    _busy = false;
    _visible = false;
    _count = 0;
    notifyListeners();
  }

  BusinessProfileProvider get _bp =>
      _profile ??= BusinessProfileProvider(autoInit: false);

  String _uidAt(int i) {
    final dynamic frames = _bp.mineFrames;
    return (frames[i].uid ?? '').toString().trim();
  }

  /// Loads the user's frames and shows the current one right away.
  Future<void> load(BuildContext context) async {
    if (!needsLoad) return;

    final business = context.read<BusinessProvider>();
    final session = _session;
    final bp = _bp;

    _busy = true;
    _stale = false;
    notifyListeners();

    try {
      await bp.loadMyFrames(forceRefresh: true);
      if (session != _session) return;

      _count = bp.mineFrames.length;
      if (_count == 0) {
        _index = -1;
        _visible = false;
        return;
      }

      // The frame already applied in the app, otherwise the first one.
      final active = ActiveBrandFrame.instance;
      var index = -1;
      if (active.isActive) {
        for (var i = 0; i < _count; i++) {
          if (_uidAt(i) == active.uid) {
            index = i;
            break;
          }
        }
      }

      if (index >= 0) {
        _index = index;
        // Frame is already active, but the profile image / logo may have
        // changed since: re-apply so the logo slot gets the latest image.
        _visible = await _apply(bp, business, _uidAt(index), session);
        if (!_visible) _visible = true;
      } else {
        _index = 0;
        _visible = await _apply(bp, business, _uidAt(0), session);
      }
    } catch (e) {
      debugPrint('My Zone frame load error: $e');
    } finally {
      if (session == _session) {
        _busy = false;
        notifyListeners();
      }
    }
  }

  /// step: +1 = next frame, -1 = previous frame.
  Future<void> move(BuildContext context, int step) async {
    if (_busy) return;

    final business = context.read<BusinessProvider>();
    final overlay = Overlay.of(context, rootOverlay: true);

    // No frame: check once more (one may have been added just now).
    if (_count == 0) {
      _stale = true;
      await load(context);
      if (_count == 0) AppToast.showOn(overlay, 'No frames added yet');
      return;
    }
    if (_count == 1 && isVisible) {
      AppToast.showOn(overlay, 'Only one frame available');
      return;
    }
    final session = _session;

    _busy = true;
    notifyListeners();

    try {
      _index = (_index + step) % _count;
      final uid = _uidAt(_index);
      if (uid.isEmpty || !await _apply(_bp, business, uid, session)) {
        if (session != _session) return;
        AppToast.showOn(overlay, 'Unable to load frame', type: ToastType.error);
        return;
      }
      _visible = true;
    } catch (e) {
      debugPrint('My Zone frame error: $e');
      AppToast.showOn(overlay, 'Unable to load frame', type: ToastType.error);
    } finally {
      if (session == _session) {
        _busy = false;
        notifyListeners();
      }
    }
  }

  /// Same steps as applying a frame in the editor.
  Future<bool> _apply(
      BusinessProfileProvider bp,
      BusinessProvider business,
      String uid,
      int session,
      ) async {
    await bp.loadFrameDetail(uid);
    await bp.loadSavedBusinessName();
    if (session != _session) return false;

    final detail = bp.frameDetail;
    if (detail == null) return false;
    final detailUid = (detail['uid'] ?? uid).toString();
    if (detailUid != uid) return false;

    final raw = detail['content'];
    final content = raw == null ? '' : (raw is String ? raw : jsonEncode(raw));
    if (content.isEmpty) return false;

    final version = detail['version'];
    FrameContent.assetPrefix = version is Map
        ? (version['asset_prefix'] ?? '').toString()
        : '';
    FrameContent.frameUid = detailUid;

    String clean(dynamic v) => (v ?? '').toString().trim();
    String first(dynamic a, dynamic b) =>
        clean(a).isNotEmpty ? clean(a) : clean(b);

    final resolver = BrandProfileResolver(profile: bp, business: business);
    final email = clean(resolver.email);

    ActiveBrandFrame.instance.update(
      uid: uid,
      contentJson: content,
      enabled: true,
      slotTexts: {
        'phone': first(bp.savedPhone, resolver.phone),
        'web': first(bp.savedWebsite, resolver.website),
        'name': first(bp.businessName, resolver.name),
        if (email.isNotEmpty) 'email': email,
      },
      logoFile: bp.selectedLogoFile,
      // Profile image first, otherwise the business logo
      // (already a full CDN url, "" when there is neither).
      logoUrl: resolver.imageUrl,
    );
    return true;
  }
}

/// The selected frame drawn over a My Zone card.
class ZoneFrameOverlay extends StatelessWidget {
  const ZoneFrameOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ActiveBrandFrame.instance,
      builder: (context, _) => _frame(),
    );
  }

  /// Reads a field of [ActiveBrandFrame] by name, so a different field name
  /// never breaks the build (same idea as `pick` in frame_helpers.dart).
  static T? _read<T>(T? Function(dynamic f) getter) {
    try {
      return getter(ActiveBrandFrame.instance);
    } catch (_) {
      return null;
    }
  }

  Widget _frame() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final f = ActiveBrandFrame.instance;
        if (!f.isActive) return const SizedBox.shrink();

        final content = FrameContent.parse(
          _fit(f.contentJson!, constraints.biggest),
        );
        if (content == null) return const SizedBox.shrink();

        final File? logoFile = _read<File>((a) => a.logoFile);
        final String logoUrl = _read<String>((a) => a.logoUrl) ?? '';

        return IgnorePointer(
          child: FrameContentView(
            content: content,
            showSlots: true,
            slotTexts: f.slotTexts,
            logoBuilder: (w, h) {
              // picked file -> profile image / logo url -> frame's own logo
              if (logoFile != null) {
                return Image.file(
                  logoFile,
                  width: w,
                  height: h,
                  fit: BoxFit.contain,
                );
              }
              if (logoUrl.isNotEmpty) {
                return SizedBox(
                  width: w,
                  height: h,
                  child: FrameImage(url: logoUrl, fit: BoxFit.contain),
                );
              }
              return null;
            },
          ),
        );
      },
    );
  }

  /// Changes the frame page height to the card ratio: objects in the bottom
  /// half move with the bottom edge (same rule as the editor).
  String _fit(String raw, Size card) {
    double n(dynamic v, [double d = 0]) =>
        v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? d);

    try {
      final root = jsonDecode(raw);
      if (root is! Map) return raw;
      final pages = root['pages'];
      if (pages is! List || pages.isEmpty || pages.first is! Map) return raw;

      final page = pages.first as Map;
      final pw = n(page['width']);
      final ph = n(page['height']);
      if (pw <= 0 || ph <= 0 || card.width <= 0 || card.height <= 0) {
        return raw;
      }

      final newH = pw * card.height / card.width;
      final shift = newH - ph;
      if (shift.abs() < 0.5) return raw;

      final fabric = page['fabric'];
      final objects = fabric is Map && fabric['objects'] is List
          ? fabric['objects'] as List
          : const [];

      for (final o in objects) {
        if (o is! Map) continue;
        final top = n(o['top']);
        final h = n(o['height']) * n(o['scaleY'], 1);
        final originY = o['originY'];
        final centerY = originY == 'center'
            ? top
            : originY == 'bottom'
            ? top - h / 2
            : top + h / 2;
        if (centerY > ph / 2) o['top'] = top + shift;
      }

      page['height'] = newH;
      return jsonEncode(root);
    } catch (_) {
      return raw;
    }
  }
}

/// "< FRAME >" pill.
class ZoneFrameBar extends StatelessWidget {
  const ZoneFrameBar({super.key, required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final zone = ZoneFrame.instance;

    return ListenableBuilder(
      listenable: zone,
      builder: (context, _) {
        // First open, pull to refresh and a new login.
        if (zone.needsLoad) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) zone.load(context);
          });
        }

        return Container(
          height: 30.h,
          padding: EdgeInsets.symmetric(horizontal: 8.w),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF3A2929) : const Color(0xFFFFE5E5),
            borderRadius: BorderRadius.circular(10.r),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _arrow(context, Icons.arrow_back_rounded, -1),
              SizedBox(width: 14.w),
              Stack(
                alignment: Alignment.center,
                children: [
                  Opacity(
                    opacity: zone.isBusy ? 0 : 1,
                    child: AppText(
                      'FRAME',
                      style: TextStyle(
                        color: isDark ? Colors.white : AppColors.darkBlack,
                        fontSize: AppFontSize.fontSize16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (zone.isBusy)
                    SizedBox(
                      width: 14.w,
                      height: 14.w,
                      child: const CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.red,
                      ),
                    ),
                ],
              ),
              SizedBox(width: 14.w),
              _arrow(context, Icons.arrow_forward_rounded, 1),
            ],
          ),
        );
      },
    );
  }

  Widget _arrow(BuildContext context, IconData icon, int step) {
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: () => ZoneFrame.instance.move(context, step),
      child: Container(
        width: 26.w,
        height: 26.w,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.red, size: 14.sp),
      ),
    );
  }
}