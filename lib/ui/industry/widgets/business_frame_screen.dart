import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:mmb_app/component/appbar_widget.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/core/api/api_endpoints.dart';
import 'package:mmb_app/global/native_picker.dart';
import 'package:mmb_app/network/provider/business_provider.dart';
import 'package:mmb_app/network/provider/businessprofile_provider.dart';
import 'package:mmb_app/network/provider/custom_theme_provider.dart';
import 'package:mmb_app/ui/industry/widgets/active_brand_frame.dart';
import 'package:mmb_app/ui/industry/widgets/brand_edit_sheet.dart';
import 'package:mmb_app/ui/industry/widgets/brand_form.dart';
import 'package:mmb_app/ui/industry/widgets/brand_profile_resolver.dart';
import 'package:mmb_app/ui/industry/widgets/frame_content.dart';
import 'package:mmb_app/ui/industry/widgets/frame_helpers.dart';
import 'package:mmb_app/ui/industry/widgets/frame_images.dart';
import 'package:mmb_app/ui/industry/widgets/frame_preview.dart';
import 'package:mmb_app/ui/industry/widgets/frame_refresh.dart';
import 'package:mmb_app/ui/industry/widgets/frame_selector_widgets.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:provider/provider.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

import 'brand_slot.dart';

class BusinessFramesScreen extends StatelessWidget {
  /// uid of the frame to open directly (comes from the template editor's
  /// "Edit" button). Empty = normal behaviour (Static tab, first frame).
  final String initialFrameUid;

  /// true -> only "My Brand Frames" (frames the user already added / bought):
  /// no Static tab, no category chips. Used by the Profile screen.
  final bool myFramesOnly;

  const BusinessFramesScreen({
    super.key,
    this.initialFrameUid = '',
    this.myFramesOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    // Loads static frames on create.
    return ChangeNotifierProvider(
      create: (_) => BusinessProfileProvider(),
      child: BusinessFramesView(
        initialFrameUid: initialFrameUid,
        myFramesOnly: myFramesOnly,
      ),
    );
  }
}

class BusinessFramesView extends StatefulWidget {
  final String initialFrameUid;
  final bool myFramesOnly;

  const BusinessFramesView({
    super.key,
    this.initialFrameUid = '',
    this.myFramesOnly = false,
  });

  @override
  State<BusinessFramesView> createState() => _BusinessFramesViewState();
}

class _BusinessFramesViewState extends State<BusinessFramesView> {
  /// "My Brand Frames" tab (already purchased frames).
  static const int _myFramesTab = 2;

  int _selectedTab = 0;
  int _selectedCategory = -1; // -1 = all
  int _selectedFrame = 0;

  final BrandForm _form = BrandForm();
  final BrandSlots _slots = BrandSlots();
  late final Razorpay _razorpay;

  /// Frame whose saved checkbox state is loaded into [_slots].
  FrameContent? _syncedContent;

  /// Last frame id for which frames/{id} was requested automatically.
  String _requestedUid = '';

  /// Frame to select once "My Brand Frames" has loaded (from the editor).
  String _pendingFrameUid = '';

  /// true after updateFrameTab(_myFramesTab) was called for [_pendingFrameUid].
  bool _pendingTabReady = false;

  /// Frame being paid for (needed in the Razorpay success callback).
  String _purchasingFrameUid = '';

  // ------------------------------------------------------------------
  // LIFECYCLE
  // ------------------------------------------------------------------

  @override
  void initState() {
    super.initState();
    // keep the Enable / Disable switch in sync with the applied frame
    // no frame applied yet -> slots (logo / phone / web) must be visible
    final applied = ActiveBrandFrame.instance;
    _form.enabled = applied.contentJson == null ? true : applied.enabled;

    // Opened from the editor's "Edit" -> go straight to that frame
    // (it is an owned frame, so it lives in the My Brand Frames tab).
    _pendingFrameUid = widget.initialFrameUid.trim();
    if (_pendingFrameUid.isNotEmpty || widget.myFramesOnly) {
      _selectedTab = _myFramesTab;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<BusinessProfileProvider>().updateFrameTab(_myFramesTab);
        setState(() => _pendingTabReady = true);
      });
    }

    _razorpay = Razorpay()
      ..on(Razorpay.EVENT_PAYMENT_SUCCESS, _onPaymentSuccess)
      ..on(Razorpay.EVENT_PAYMENT_ERROR, _onPaymentError)
      ..on(Razorpay.EVENT_EXTERNAL_WALLET, _onExternalWallet);
  }

  @override
  void dispose() {
    _razorpay.clear();
    _form.dispose();
    _slots.dispose();
    super.dispose();
  }

  void _toast(String message, {ToastType type = ToastType.info}) {
    if (!mounted) return;
    AppToast.show(context, message, type: type);
  }

  BrandProfileResolver _resolver() => BrandProfileResolver(
    profile: context.read<BusinessProfileProvider>(),
    business: context.read<BusinessProvider>(),
  );

  // ------------------------------------------------------------------
  // SELECTION (tab / category / frame)
  // ------------------------------------------------------------------

  void _onTabChanged(int index) {
    setState(() {
      _selectedTab = index;
      _selectedFrame = 0;
      _selectedCategory = -1;
    });
    context.read<BusinessProfileProvider>().updateFrameTab(index);
  }

  void _onCategoryTap(int index, String slug) {
    // tap the selected chip again to clear the filter
    final deselect = _selectedCategory == index;
    setState(() {
      _selectedCategory = deselect ? -1 : index;
      _selectedFrame = 0;
    });
    context.read<BusinessProfileProvider>().selectFrameCategory(
      deselect ? null : slug,
    );
  }

  void _onFrameTap(int index, dynamic frame) {
    setState(() => _selectedFrame = index);

    final uid = frameUid(frame);
    if (uid.isEmpty) return;

    // GET frames/{uid}; the preview switches to the image / content from
    // the response.
    context.read<BusinessProfileProvider>().loadFrameDetail(uid);
  }

  void _retryFrames() {
    final provider = context.read<BusinessProfileProvider>();
    if (_selectedTab == _myFramesTab) {
      provider.loadMyFrames(forceRefresh: true);
    } else {
      provider.loadFrames('static');
    }
  }

  /// First / selected frame (tab change, category change, first load):
  /// call frames/{id} automatically, no tap needed.
  void _loadDetailOnce(String uid, BusinessProfileProvider provider) {

    if (uid.isEmpty || provider.frameDetailUid == uid || _requestedUid == uid) {
      return;
    }
    _requestedUid = uid;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<BusinessProfileProvider>().loadFrameDetail(uid);
    });
  }

  /// PURCHASED frame (My Brand Frames tab) -> shared with the template edit
  /// screen, which draws it as an overlay.
  void _shareWithTemplateEditor({
    required String uid,
    required String? contentJson,
    required String logoUrl,
  }) {
    final business = context.read<BusinessProvider>();
    final slots = _slots.texts(
      _form,
      fallbackPhone: business.mobileNumber,
      fallbackEmail: business.email,
    );
    final visibleJson = FrameContent.customized(
      contentJson,
      hidden: _slots.hidden,
    );
    final logoFile = _form.logo;
    final enabled = _form.enabled;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ActiveBrandFrame.instance.update(
        uid: uid,
        contentJson: visibleJson,
        enabled: enabled,
        slotTexts: slots,
        logoFile: logoFile,
        logoUrl: logoUrl,
      );
    });
  }

  // ------------------------------------------------------------------
  // BRAND INFO (logo / name / phone / email / website)
  // ------------------------------------------------------------------

  void _openEditSheet(Set<String>? slots) {
    showBrandEditSheet(
      context,
      form: _form,
      values: _slots,
      slots: slots,
      logoPreview: () =>
          BrandAvatar(file: _form.logo, url: _resolver().imageUrl),
      onPickLogo: _pickBrandLogo,
      onSave: _saveFrame,
      onChanged: () => setState(() {}),
    );
  }

  Future<void> _pickBrandLogo() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null || !mounted) return;

    var file = File(picked.path);

    // "Remove Background?" -> REMOVE BG / KEEP IT ORIGINAL
    final removeBg = await showRemoveBackgroundDialog(context, file);
    if (!mounted) return;

    if (removeBg == true) {
      final result = await _removeBackground(file);
      if (!mounted) return;
      if (result != null) {
        file = result;
      } else {
        _toast(
          'Unable to remove background, using original logo',
          type: ToastType.error,
        );
      }
    }

    setState(() {
      _form.logo = file;
      _form.logoChanged = true;
    });

    // presign -> upload -> confirm, right after the logo is final
    await _uploadPickedLogo(file);
  }

  /// TODO: plug in your remove-background API here (the one the web uses).
  /// Upload [input], download the transparent PNG, save it to a temp file and
  /// return that File. Return null on failure (the original logo is kept).
  Future<File?> _removeBackground(File input) async => null;

  Future<void> _uploadPickedLogo(File file) async {
    if (_form.isSaving) return;

    final profile = context.read<BusinessProfileProvider>();
    setState(() => _form.isSaving = true);

    final uploaded = await profile.uploadLogo(file);
    if (!mounted) return;

    setState(() {
      _form.isSaving = false;
      // uploaded -> the key is in the provider, no second upload needed.
      // failed   -> stays true, UPDATE FRAME retries it.
      if (uploaded) _form.logoChanged = false;
    });

    _toast(
      uploaded
          ? 'Logo uploaded. Tap UPDATE FRAME to save'
          : profile.updateError ?? 'Logo upload failed',
      type: uploaded ? ToastType.success : ToastType.error,
    );
  }

  /// UPDATE button: frames/mine/{uid}/versions/{versionUid}
  /// (only for frames the user already added / bought).
  Future<bool> _saveFrame() async {
    if (_form.isSaving) return false;

    FocusScope.of(context).unfocus();

    final profile = context.read<BusinessProfileProvider>();
    final detail = profile.frameDetail;
    final frameId = profile.frameDetailUid ?? '';

    if (detail == null || frameId.isEmpty) {
      _toast('Frame is still loading');
      return false;
    }
    // owned frame: from any tab (Static / My Brand Frames)
    final isOwned =
        _selectedTab == _myFramesTab ||
            '${detail['owned']}' == 'true' ||
            profile.mineFrames.any((f) => frameUid(f) == frameId);
    if (!isOwned) {
      _toast('Add or buy this frame first, then update it');
      return false;
    }

    final version = detail['version'];
    final versionUid = version is Map ? '${version['uid'] ?? ''}' : '';
    if (versionUid.isEmpty) {
      _toast('Frame version not available', type: ToastType.error);
      return false;
    }

    // always https:// (typed with or without it)
    final website = profile.normalizeWebsite(_form.website.text);
    if (_form.website.text.trim() != website) {
      _form.website.text = website;
      _form.websiteTouched = true;
    }

    setState(() => _form.isSaving = true);

    // a logo whose upload failed earlier is retried here
    if (_form.logoChanged && _form.logo != null) {
      final uploaded = await profile.uploadLogo(_form.logo);
      if (!mounted) return false;
      if (!uploaded) {
        setState(() => _form.isSaving = false);
        _toast(profile.updateError ?? 'Logo upload failed',
            type: ToastType.error);
        return false;
      }
      _form.logoChanged = false;
    }

    final content = FrameContent.customized(
      frameContentJson(detail),
      texts: _slots.texts(
        _form,
        fallbackPhone: context.read<BusinessProvider>().mobileNumber,
        fallbackEmail: context.read<BusinessProvider>().email,
      ),
      hidden: _slots.hidden,
      logoSrc: _form.logo == null
          ? null
          : (profile.logoS3Key ?? profile.profileS3Key),
    );

    if (content == null) {
      setState(() => _form.isSaving = false);
      _toast('This frame has no editable content', type: ToastType.error);
      return false;
    }

    final ok = await profile.updateMyFrame(
      frameUid: frameId,
      versionUid: versionUid,
      content: content,
    );
    if (!mounted) return ok;

    setState(() => _form.isSaving = false);

    if (ok) {
      _toast('Frame updated', type: ToastType.success);
      await profile.loadFrameDetail(frameId);
    } else {
      _toast(
        profile.updateError ?? 'Unable to update the frame',
        type: ToastType.error,
      );
    }
    return ok;
  }

  // ------------------------------------------------------------------
  // PAYMENT (Razorpay)
  // ------------------------------------------------------------------
  bool _isFreeFrame(dynamic frame, Map<String, dynamic>? detail) {
    Map? item;
    if (frame is Map) {
      item = frame;
    } else {
      try {
        item = (frame as dynamic).toJson() as Map;
      } catch (_) {}
    }

    // frames/{id} response first, list item next
    for (final data in [detail, item]) {
      if (data == null) continue;

      final flag = data['is_free'];
      if (flag != null) {
        return ['true', '1'].contains(flag.toString().toLowerCase());
      }

      final price = num.tryParse('${data['price']}');
      if (price != null) return price == 0;
    }
    return false;
  }
  /// Free add or paid purchase succeeded:
  /// Home (My Zone / My Brand) + My Brand Frames list + this frame's detail.
  Future<void> _onFrameAcquired(String uid) async {
    // 1) Home: My Zone + My Brand Posts + zone frame
    FramesRefresh.instance.notifyChanged();

    if (!mounted) return;
    final profile = context.read<BusinessProfileProvider>();

    // 2) My Brand Frames list
    await profile.loadMyFrames(forceRefresh: true);
    if (!mounted || uid.isEmpty) return;

    // 3) This frame's detail (owned = true, so UPDATE works)
    await profile.loadFrameDetail(uid);
  }

  Future<void> _onGetFrame(dynamic frame, {required bool isFree}) async {
    final uid = frameUid(frame);
    if (uid.isEmpty) {
      _toast('Frame id not available', type: ToastType.error);
      return;
    }

    final profile = context.read<BusinessProfileProvider>();

    // FREE -> POST frames/{uid}/add, no Razorpay
    if (isFree) {
      final ok = await profile.addFreeFrame(uid);
      _toast(
        ok
            ? 'Frame added to My Brand Frames'
            : profile.purchaseError ?? 'Unable to add the frame',
        type: ok ? ToastType.success : ToastType.error,
      );
      if (ok) await _onFrameAcquired(uid);
      return;
    }

    final business = context.read<BusinessProvider>();

    _purchasingFrameUid = uid;
    final order = await profile.purchaseFrame(uid);
    if (!mounted) return;

    if (order == null) {
      _toast(
        profile.purchaseError ?? 'Unable to start payment',
        type: ToastType.error,
      );
      return;
    }

    try {
      _razorpay.open({
        'key': order['key_id'] ?? ApiEndpoints.razorpayKey,
        'order_id': order['order_id'],
        'name': 'Make My Brand',
        'description': 'Frame purchase',
        'prefill': {'contact': business.mobileNumber, 'email': business.email},
        'theme': {'color': '#E53935'},
      });
    } catch (e) {
      _toast('Unable to open payment: $e', type: ToastType.error);
    }
  }

  Future<void> _onPaymentSuccess(PaymentSuccessResponse r) async {
    debugPrint(
      'Razorpay success: payment=${r.paymentId} '
          'order=${r.orderId} signature=${r.signature}',
    );

    final profile = context.read<BusinessProfileProvider>();
    final ok = await profile.verifyFramePayment(
      razorpayOrderId: r.orderId ?? '',
      razorpayPaymentId: r.paymentId ?? '',
      razorpaySignature: r.signature ?? '',
    );
    if (!mounted) return;

    _toast(
      ok
          ? 'Payment successful'
          : profile.purchaseError ?? 'Payment verification failed',
      type: ok ? ToastType.success : ToastType.error,
    );

    if (ok) await _onFrameAcquired(_purchasingFrameUid);
  }

  void _onPaymentError(PaymentFailureResponse r) {
    debugPrint(
      'Razorpay error: code=${r.code} message=${r.message} error=${r.error}',
    );
    _toast(r.message ?? 'Payment failed', type: ToastType.error);
  }

  void _onExternalWallet(ExternalWalletResponse r) {
    debugPrint('Razorpay external wallet: ${r.walletName}');
  }

  // ------------------------------------------------------------------
  // BUILD
  // ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Consumer<BusinessProvider>(
      builder: (context, business, _) {
        final profile = context.watch<BusinessProfileProvider>();

        // ---- selected frame + its frames/{id} response ----
        final frames = profile.displayFrames;

        // select the frame that was passed in (once, after the list loads)
        if (_pendingFrameUid.isNotEmpty &&
            _pendingTabReady &&
            _selectedTab == _myFramesTab &&
            !profile.isDisplayLoading &&
            frames.isNotEmpty) {
          final index = frames.indexWhere(
                (f) => frameUid(f) == _pendingFrameUid,
          );
          if (index >= 0) _selectedFrame = index;
          _pendingFrameUid = ''; // done (also when it is not in the list)
        }

        final activeFrame = frames.isEmpty
            ? null
            : frames[_selectedFrame.clamp(0, frames.length - 1)];
        final activeUid = activeFrame == null ? '' : frameUid(activeFrame);
        final detail =
        (activeUid.isNotEmpty && profile.frameDetailUid == activeUid)
            ? profile.frameDetail
            : null;
        _loadDetailOnce(activeUid, profile);

        // ---- `content` (Fabric JSON): frames with "slot:*" objects are
        //      drawn from it, so the edited values appear inside the frame ----
        final contentJson = frameContentJson(detail);
        FrameContent.assetPrefix = frameAssetPrefix(detail);
        FrameContent.frameUid = (detail?['uid'] ?? '').toString();
        // Only the preview is made 9:16; saving / sharing keep the original json.
        final parsed = FrameContent.parse(_fitToStory(contentJson));
        final vs = detail?['versions'];
        if (vs is List) {
          for (final v in vs) {
            debugPrint('VERSION keys=${v is Map ? v.keys.toList() : v}');
          }
        }

        final content = (parsed != null && parsed.hasSlots) ? parsed : null;

        // checkboxes start from what is saved in the frame
        if (content != null && !identical(content, _syncedContent)) {
          _syncedContent = content;
          _slots.hidden
            ..clear()
            ..addAll(content.invisibleSocials);
        }

        // ---- profile values fill the fields until the user edits them ----
        final resolver = BrandProfileResolver(
          profile: profile,
          business: business,
        );

        _form.syncFromProfile(resolver);
        final logoUrl = resolver.imageUrl;
        // TEMP DEBUG: frame-la phone ethukku maaralanu paakka. Fix aana pinnaadi remove pannunga.
        debugPrint(
          '📞 PHONE DEBUG resolver="${resolver.phone}" form="${_form.phone.text}" '
              'business="${business.mobileNumber}" enabled=${_form.enabled} '
              'hasSlots=${content != null} slotKeys=${content?.slotKeys}',
        );
        debugPrint(
          '🖼️ FRAME logoUrl="$logoUrl" | logoFile=${_form.logo} | hasSlots=${content != null}',
        );
        if (_selectedTab == _myFramesTab && content != null) {
          _shareWithTemplateEditor(
            uid: activeUid,
            contentJson: contentJson,
            logoUrl: logoUrl,
          );
        }

        final isBranded =
            activeFrame != null &&
                (content != null ||
                    isBrandedFrame(
                      selectedCategorySlug: profile.selectedCategorySlug,
                      detail: detail,
                    ));

        // same 9:16 size for every frame. The height is capped so the title,
        // button and frames list are not pushed far below the screen.
        final screen = MediaQuery.of(context).size;
        final previewHeight = ((screen.width - 32.w) * 16 / 9)
            .clamp(0.0, screen.height * 0.62)
            .toDouble();
        final previewWidth = previewHeight * 9 / 16;

        final detailImage = detail == null ? '' : frameDetailImageUrl(detail);
        final previewImage = detailImage.isNotEmpty
            ? detailImage
            : (activeFrame == null ? '' : frameThumbUrl(activeFrame));

        return Scaffold(
          backgroundColor: const Color(0xFFF8FAFC),
          appBar: CustomAppBar(
            title: widget.myFramesOnly ? "My Brand Frames" : "Business Frames",
            showTitle: true,
            showRightIcon: false,
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.symmetric(horizontal: 16.w),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: 12.h),

                  if (isBranded) ...[
                    BrandHeaderBar(
                      enabled: _form.enabled,
                      onChanged: (v) => setState(() => _form.enabled = v),
                    ),
                    SizedBox(height: 10.h),
                  ],

                  Center(
                    child: SizedBox(
                      width: previewWidth,
                      child: FramePreview(
                        height: previewHeight,
                        hasFrame: activeFrame != null,
                        imageUrl: previewImage,
                        content: content,
                        isLoading: profile.isFrameDetailLoading,
                        // never drawn on top of the frame image while the frame
                        // is still loading (it doubled the logo / phone / web)
                        showLegacyOverlay:
                        isBranded &&
                            _form.enabled &&
                            content == null &&
                            !profile.isFrameDetailLoading &&
                            detail != null,
                        form: _form,
                        slots: _slots,
                        logoUrl: logoUrl,
                        defaultPhone: business.mobileNumber,
                        defaultEmail: business.email,
                      ),
                    ),
                  ),
                  SizedBox(height: 16.h),

                  _buildTitleRow(activeFrame, content?.slotKeys),

                  // Already-owned frames (My Brand Frames) need no purchase.
                  if (activeFrame != null && _selectedTab != _myFramesTab) ...[
                    SizedBox(height: 14.h),
                    _buildGetFrameButton(
                      profile,
                      activeFrame,
                      _isFreeFrame(activeFrame, detail),
                    ),
                  ],
                  SizedBox(height: 24.h),

                  // Static / My Brand Frames tabs are hidden in
                  // "my frames only" mode (Profile -> My Brand Frames).
                  if (!widget.myFramesOnly) ...[
                    FrameTabs(selected: _selectedTab, onChanged: _onTabChanged),
                    SizedBox(height: 16.h),
                  ],

                  // Categories from API (Branding / Promotional ...)
                  // Categories from API (Branding / Promotional ...)
                  if (_selectedTab != _myFramesTab)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: FrameCategoryChips(
                        categories: profile.selectedFrameCategories,
                        isLoading: profile.isCategoriesLoading,
                        selectedIndex: _selectedCategory,
                        onTap: _onCategoryTap,
                      ),
                    ),
                  SizedBox(height: 20.h),

                  SizedBox(
                    height: 140.h,
                    child: FramesStrip(
                      frames: frames,
                      selectedIndex: _selectedFrame,
                      isLoading: profile.isDisplayLoading,
                      error: profile.displayError,
                      onTap: _onFrameTap,
                      onRetry: _retryFrames,
                    ),
                  ),
                  SizedBox(height: 20.h),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Makes the frame page 9:16 without stretching anything: objects in the
  /// bottom half move with the bottom edge (same rule as the editor).
  String? _fitToStory(String? raw) {
    if (raw == null || raw.trim().isEmpty) return raw;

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
      if (pw <= 0 || ph <= 0) return raw;

      final target = pw * 16 / 9;
      if ((target - ph).abs() < 0.5) return raw;

      final shift = target - ph;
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

      page['height'] = target;
      return jsonEncode(root);
    } catch (_) {
      return raw;
    }
  }

  Widget _buildTitleRow(dynamic activeFrame, Set<String>? slots) {
    final colors = Provider.of<CustomThemeProvider>(context).colors;

    return Row(
      children: [
        Text(
          activeFrame == null ? "Free" : frameLabel(activeFrame),
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: AppFontSize.fontSize16,
            color: colors.blackColor,
          ),
        ),
        const Spacer(),
        InkWell(
          onTap: () => _openEditSheet(slots),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 8.h),
            decoration: BoxDecoration(
              color: kBrandRedTint,
              borderRadius: BorderRadius.circular(8.r),
            ),
            child: AppText(
              "EDIT",
              style: TextStyle(
                color: kBrandRed,
                fontWeight: FontWeight.w700,
                fontSize: 13.sp,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGetFrameButton(
      BusinessProfileProvider profile,
      dynamic activeFrame,
      bool isFree,
      ) {
    return SizedBox(
      width: double.infinity,
      height: 46.h,
      child: ElevatedButton(
        onPressed: () {
          if (!profile.isPurchasing) _onGetFrame(activeFrame, isFree: isFree);
        },
        style: brandButtonStyle(radius: 12.r),
        child: profile.isPurchasing
            ? ButtonLoader(label: isFree ? 'ADDING...' : 'PLEASE WAIT...')
            : AppText(
          isFree ? 'ADD FREE FRAME' : 'GET FRAME',
          style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}