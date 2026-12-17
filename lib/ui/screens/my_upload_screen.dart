import 'dart:io';
import 'dart:ui' as ui;

import 'package:mmb_app/component/app_toast.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart'
    show consolidateHttpClientResponseBytes;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:gal/gal.dart';
import 'package:mmb_app/network/provider/bottom_provider.dart';
import 'package:mmb_app/ui/screens/widget/template_popup.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../component/custom_widget.dart';
import '../../network/provider/custom_theme_provider.dart';
import '../../network/provider/my_upload_provider.dart';
import '../../network/provider/prpject_provider.dart';
import '../../utils/theme/app.colors.dart';
import '../../utils/theme/app.fonts.dart';
import '../../widgets/color_widget.dart';
import '../industry/widgets/scaffold_widget.dart';
import '../shimmer/app_loading.dart';

class MyUploadsScreen extends StatelessWidget {
  const MyUploadsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<UploadProvider>(create: (_) => UploadProvider()),
        ChangeNotifierProvider<ProjectProvider>(
          create: (_) => ProjectProvider()..fetchUploads(),
        ),
      ],
      child: const _MyUploadsView(),
    );
  }
}

class _MyUploadsView extends StatefulWidget {
  const _MyUploadsView();

  @override
  State<_MyUploadsView> createState() => _MyUploadsViewState();
}

class _MyUploadsViewState extends State<_MyUploadsView> {
  late final UploadProvider _uploader;
  bool _wasUploading = false;

  /// 1 = perusa (full width), 2 = chinna grid
  int _columns = 2;

  /// Card size = width / height. Perusa aaga venum-na number-a kuraingka,
  /// height kuraikka venum-na number-a athigam pannunga.
  static const double _ratioTwoColumns = 1.45; // ~ height = 0.69 x width
  static const double _ratioOneColumn = 1.9; // ~ height = 0.53 x width

  @override
  void initState() {
    super.initState();
    _uploader = context.read<UploadProvider>();
    _uploader.addListener(_onUploaderChanged);
  }

  @override
  void dispose() {
    _uploader.removeListener(_onUploaderChanged);
    super.dispose();
  }

  /// ADD NEW finished uploading -> reload the list in the background.
  void _onUploaderChanged() {
    if (_wasUploading && !_uploader.isUploading && mounted) {
      final error = _uploader.errorMessage;
      if (error != null) {
        AppToast.show(context, error, type: ToastType.error);
        _uploader.clearError();
      } else {
        context.read<ProjectProvider>().fetchUploads(silent: true);
      }
    }
    _wasUploading = _uploader.isUploading;
  }

  /// ADD NEW: Videos tab-la video, Images tab-la image upload pannum.
  void _onAddNew() {
    final uploader = context.read<UploadProvider>();
    /*if (uploader.selectedTab == "Videos") {
      uploader.pickAndUploadVideo();
    } else {*/
      uploader.pickAndUploadImage();
    /*}*/
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<CustomThemeProvider>().isDarkMode;
    final p = AppPalette(isDark);

    return CommonScaffold(
      isDarkMode: isDark,
      appBar: AppBar(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 64,
        leading: Padding(
          padding: const EdgeInsets.only(left: 10, top: 12, bottom: 12),
          child: Container(
            decoration: BoxDecoration(
              color: p.backButtonBg,
              shape: BoxShape.circle,
            ),
            child: IconButton(
              padding: EdgeInsets.zero,
              icon: const Icon(
                Icons.arrow_back,
                color: Color(0xFFED1C24),
                size: 18,
              ),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ),
        titleSpacing: 6,
        title: AppText(
          "My Uploads",
          style: TextStyle(
            color: p.heading,
            fontSize: AppFontSize.fontSize22,
            fontWeight: FontWeight.w500,
          ),
        ),
        actions: [
          // 1 column (perusa) <-> 2 column (grid)
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(
              _columns == 1
                  ? Icons.grid_view_rounded
                  : Icons.view_agenda_outlined,
              color: p.heading,
              size: 22,
            ),
            onPressed: () => setState(() => _columns = _columns == 1 ? 2 : 1),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFED1C24),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: _onAddNew,
              icon: Container(
                width: 15,
                height: 15,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.add,
                  size: 11,
                  color: Color(0xFFED1C24),
                ),
              ),
              label: AppText(
                "ADD NEW",
                style: TextStyle(
                  fontSize: AppFontSize.fontSize10,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Consumer<UploadProvider>(
          builder: (context, provider, child) {
            final isVideoTab = provider.selectedTab == "Videos";

            return Column(
              children: [
                // MyDownloadScreen-style segmented tabs
                Container(
                  margin: EdgeInsets.fromLTRB(16.w, 10.h, 16.w, 4.h),
                  padding: EdgeInsets.all(4.r),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(14.r),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(child: _tab("Images", provider, p)),
                      Expanded(child: _tab("Videos", provider, p)),
                    ],
                  ),
                ),

                Expanded(
                  child: Consumer<ProjectProvider>(
                    builder: (context, projectProvider, child) {
                      final files = projectProvider.myUploads
                          .where((file) => file.isVideo == isVideoTab)
                          .toList();

                      return AppLoadingView(
                        isInitialLoading:
                        projectProvider.isLoadingUploads &&
                            projectProvider.myUploads.isEmpty,
                        isRefreshing: provider.isUploading,
                        isDark: isDark,
                        skeleton: AppShimmerGrid(isDark: isDark),
                        child: RefreshIndicator(
                          color: AppColors.appRed,
                          onRefresh: () =>
                              projectProvider.fetchUploads(silent: true),
                          child: files.isEmpty
                              ? _buildEmptyState(p, isVideo: isVideoTab)
                              : _buildGrid(context, files, p),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Every card has the same size (fixed ratio), so the grid looks
  /// standard. The full image is always visible (no crop).
  Widget _buildGrid(
      BuildContext context,
      List<UploadFile> files,
      AppPalette p,
      ) {
    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 10.h),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: _columns,
        crossAxisSpacing: 8.w,
        mainAxisSpacing: 8.h,
        childAspectRatio: _columns == 1 ? _ratioOneColumn : _ratioTwoColumns,
      ),
      itemCount: files.length,
      itemBuilder: (_, i) => _buildUploadCard(context, files[i], p),
    );
  }

  /// MyDownloadScreen-style empty state keeping MyUploadsScreen actions.
  Widget _buildEmptyState(AppPalette p, {required bool isVideo}) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Padding(
            padding: EdgeInsets.fromLTRB(28.w, 24.h, 28.w, 56.h),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 180.r,
                  height: 180.r,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.appRed.withValues(
                      alpha: p.isDark ? 0.12 : 0.06,
                    ),
                  ),
                  child: Image.asset(
                    "assets/images/no_downloads.png",
                    width: 128.r,
                    height: 128.r,
                    fit: BoxFit.contain,
                  ),
                ),
                SizedBox(height: 24.h),
                AppText(
                  isVideo ? 'No Videos Yet' : 'No Uploads Yet',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20.sp,
                    fontWeight: FontWeight.w700,
                    color: p.heading,
                  ),
                ),
                SizedBox(height: 8.h),
                AppText(
                  isVideo
                      ? 'Tap ADD NEW to upload a video.'
                      : 'Your uploaded images and videos will appear here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14.sp,
                    height: 1.5,
                    color: p.subText,
                  ),
                ),
                SizedBox(height: 28.h),
                SizedBox(
                  width: double.infinity,
                  height: 48.h,
                  child: FilledButton.icon(
                    onPressed: () {
                      context.read<BottomNavProvider>().updateIndex(0);
                      Navigator.of(context).popUntil((route) {
                        return route.settings.name == '/' ||
                            route.settings.name == '/CustomBottomNavScreen' ||
                            route.isFirst;
                      });
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.appRed,
                      foregroundColor: AppColors.appWhite,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14.r),
                      ),
                    ),
                    icon: Icon(Icons.add_rounded, size: 20.sp),
                    label: AppText(
                      'Create a Design',
                      style: TextStyle(
                        fontSize: AppFontSize.fontSize14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.appWhite,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 12.h),
                SizedBox(
                  width: double.infinity,
                  height: 48.h,
                  child: OutlinedButton(
                    onPressed: () =>
                        Navigator.pushNamed(context, "/BrowseTemplatesScreen"),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.appRed,
                      side: BorderSide(color: AppColors.appRed),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14.r),
                      ),
                    ),
                    child: AppText(
                      'Explore Templates',
                      style: TextStyle(
                        fontSize: AppFontSize.fontSize14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.appRed,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUploadCard(BuildContext context, UploadFile file, AppPalette p) {
    final Widget media = file.isVideo
        ? ColoredBox(
      color: p.isDark ? const Color(0xFF1E1E1E) : Colors.black,
      child: Center(
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.play_arrow_rounded,
            color: Colors.white,
            size: 36,
          ),
        ),
      ),
    )
        : Stack(
      fit: StackFit.expand,
      children: [
        // 1. light blurred copy fills the card (no empty bars)
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: CachedNetworkImage(
            imageUrl: file.url,
            fit: BoxFit.cover,
            errorWidget: (_, __, ___) => ColoredBox(color: p.placeholder),
          ),
        ),
        ColoredBox(color: Colors.black.withValues(alpha: 0.06)),
        // 2. the real image, full and uncropped
        CachedNetworkImage(
          imageUrl: file.url,
          fit: BoxFit.contain,
          fadeInDuration: const Duration(milliseconds: 150),
          filterQuality: FilterQuality.high,
          placeholder: (_, __) => const Center(
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          errorWidget: (_, __, ___) => Icon(
            Icons.broken_image_outlined,
            size: 35,
            color: p.mutedIcon,
          ),
        ),
      ],
    );

    final card = Container(
      key: ValueKey(file.url),
      decoration: BoxDecoration(
        color: p.placeholder,
        borderRadius: BorderRadius.circular(14.r),
        boxShadow: [
          BoxShadow(color: p.shadow, blurRadius: 7, offset: const Offset(0, 2)),
        ],
      ),
      // border is drawn on top, so it never shrinks the image area
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: p.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          media,
          Positioned(
            top: 7.h,
            right: 7.w,
            child: TemplateActionPopup(
              isFavorite: false,
              onDownload: () => _download(file),
              onDelete: () => _delete(file),
            ),
          ),
        ],
      ),
    );

    // Video card tap -> play. The 3-dot menu sits on top and keeps working.
    if (!file.isVideo) return card;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _playVideo(file),
      child: card,
    );
  }

  void _playVideo(UploadFile file) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (_) => _VideoPreviewDialog(url: file.url),
    );
  }

  Future<void> _download(UploadFile file) async {
    final overlay = Overlay.of(context, rootOverlay: true);
    final client = HttpClient();
    File? temp;

    try {
      if (!await Gal.hasAccess(toAlbum: true) &&
          !await Gal.requestAccess(toAlbum: true)) {
        AppToast.showOn(
          overlay,
          'Storage permission denied',
          type: ToastType.error,
        );
        return;
      }
      AppToast.showOn(overlay, 'Downloading...', type: ToastType.info);

      final request = await client.getUrl(Uri.parse(file.url));
      final response = await request.close();
      if (response.statusCode != 200) {
        throw Exception('Download failed (${response.statusCode})');
      }
      final bytes = await consolidateHttpClientResponseBytes(response);

      final path = file.url.split('?').first;
      final dot = path.lastIndexOf('.');
      final ext = dot > path.lastIndexOf('/')
          ? path.substring(dot + 1)
          : (file.isVideo ? 'mp4' : 'jpg');
      final dir = await getTemporaryDirectory();
      temp = File(
        '${dir.path}/upload_${DateTime.now().millisecondsSinceEpoch}.$ext',
      );
      await temp.writeAsBytes(bytes);

      if (file.isVideo) {
        await Gal.putVideo(temp.path, album: 'MMB');
      } else {
        await Gal.putImage(temp.path, album: 'MMB');
      }
      AppToast.showOn(overlay, 'Saved to gallery', type: ToastType.success);
    } catch (e) {
      debugPrint('❌ Download error: $e');
      AppToast.showOn(overlay, 'Download failed', type: ToastType.error);
    } finally {
      client.close();
      try {
        await temp?.delete();
      } catch (_) {}
    }
  }

  Future<void> _delete(UploadFile file) async {
    final provider = context.read<ProjectProvider>();
    final overlay = Overlay.of(context, rootOverlay: true);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(file.isVideo ? 'Delete this video?' : 'Delete this upload?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final ok = await provider.deleteUploadFile(file.id);
    AppToast.showOn(
      overlay,
      ok ? 'Deleted' : 'Failed to delete',
      type: ok ? ToastType.success : ToastType.error,
    );
  }

  Widget _tab(String title, UploadProvider provider, AppPalette p) {
    final selected = provider.selectedTab == title;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => provider.selectTab(title),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        height: 38.h,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.appRed : Colors.transparent,
          borderRadius: BorderRadius.circular(10.r),
        ),
        child: AppText(
          title,
          style: TextStyle(
            fontSize: AppFontSize.fontSize14,
            fontWeight: FontWeight.w600,
            color: selected ? AppColors.appWhite : p.subText,
          ),
        ),
      ),
    );
  }
}

/// Full video preview: auto play, tap to pause / resume, close button.
class _VideoPreviewDialog extends StatefulWidget {
  const _VideoPreviewDialog({required this.url});

  final String url;

  @override
  State<_VideoPreviewDialog> createState() => _VideoPreviewDialogState();
}

class _VideoPreviewDialogState extends State<_VideoPreviewDialog> {
  late final VideoPlayerController _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..setLooping(true);
    _controller
        .initialize()
        .then((_) {
      if (!mounted) return;
      setState(() {});
      _controller.play();
    })
        .catchError((Object e) {
      debugPrint('❌ Video preview error: $e');
      if (mounted) setState(() => _failed = true);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() {
      _controller.value.isPlaying ? _controller.pause() : _controller.play();
    });
  }

  @override
  Widget build(BuildContext context) {
    final ready = _controller.value.isInitialized;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(12),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (_failed)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Text(
                'Unable to play this video',
                style: TextStyle(color: Colors.white),
              ),
            )
          else if (!ready)
            const Padding(
              padding: EdgeInsets.all(40),
              child: CircularProgressIndicator(color: Color(0xFFED1C24)),
            )
          else
            GestureDetector(
              onTap: _toggle,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: _controller.value.aspectRatio,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      VideoPlayer(_controller),
                      if (!_controller.value.isPlaying)
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.5),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 40,
                          ),
                        ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: VideoProgressIndicator(
                          _controller,
                          allowScrubbing: true,
                          colors: const VideoProgressColors(
                            playedColor: Color(0xFFED1C24),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(
              style: IconButton.styleFrom(backgroundColor: Colors.black54),
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    );
  }
}