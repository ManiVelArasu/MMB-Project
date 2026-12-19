import 'dart:io';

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

import '../../Repository/ai_repository.dart';
import '../../component/custom_widget.dart';
import '../../core/api/api_endpoints.dart';
import '../../network/provider/custom_theme_provider.dart';
import '../../network/provider/my_upload_provider.dart';
import '../../network/provider/prpject_provider.dart';
import '../../utils/theme/app.colors.dart';
import '../../utils/theme/app.fonts.dart';
import '../../widgets/color_widget.dart';
import '../industry/widgets/scaffold_widget.dart';
import '../shimmer/app_loading.dart';

/// One tile of the grid: an upload (My Uploads) or a finished AI job
/// (AI Generated).
class _MediaItem {
  const _MediaItem({
    required this.url,
    required this.isVideo,
    required this.isAi,
    required this.name,
    this.source,
  });

  final String url;
  final bool isVideo;
  final bool isAi;
  final String name;

  /// The upload this tile comes from (null for AI jobs: they cannot be
  /// deleted from here).
  final UploadFile? source;
}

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

  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  /// 0 = All, 1 = My Uploads, 2 = AI Generated
  int _source = 0;

  /// Finished AI images from GET ai/jobs?status=done.
  List<_MediaItem> _aiItems = [];

  @override
  void initState() {
    super.initState();
    _uploader = context.read<UploadProvider>();
    _uploader.addListener(_onUploaderChanged);
    _loadAiJobs();
  }

  /// GET ai/jobs?status=done -> the AI Generated tab.
  Future<void> _loadAiJobs() async {
    try {
      final result = await AiRepository.instance.doneJobs();
      if (!mounted) return;
      if (!result.isSuccess) {
        debugPrint('AI jobs failed: ${result.error?.message}');
        return;
      }
      setState(() => _aiItems = _parseAiJobs(result.data));
    } catch (e) {
      debugPrint('AI jobs error: $e');
    }
  }

  /// Every finished job that has an output image (text jobs have none).
  List<_MediaItem> _parseAiJobs(dynamic data) {
    final items = <_MediaItem>[];
    final seen = <String>{};

    void walk(dynamic node) {
      if (node is Map) {
        if (node['status'] is String) {
          // a job: take its output image, do not look inside it further
          final output = _jobOutput(node);
          if (output != null) {
            final url = output.startsWith('http')
                ? output
                : '${ApiEndpoints.cdnImageUrl}/$output';
            if (seen.add(url)) {
              final path = url.split('?').first;
              items.add(
                _MediaItem(
                  url: url,
                  isVideo: RegExp(
                    r'\.(mp4|mov|webm|mkv)$',
                    caseSensitive: false,
                  ).hasMatch(path),
                  isAi: true,
                  name: path.split('/').last,
                ),
              );
            }
          }
          return;
        }
        for (final v in node.values) {
          walk(v);
        }
      } else if (node is List) {
        for (final v in node) {
          walk(v);
        }
      }
    }

    walk(data);
    return items;
  }

  /// Result image of a job: looks only at output / result fields, so the
  /// input image is never picked.
  String? _jobOutput(Map job) {
    const status = ['done', 'completed', 'complete', 'succeeded', 'success'];
    if (!status.contains('${job['status']}'.toLowerCase())) return null;

    for (final name in const [
      'output_url',
      'result_url',
      'output_s3_key',
      'result_s3_key',
      'output',
      'outputs',
      'result',
      'results',
    ]) {
      final found = _firstImage(job[name]);
      if (found != null) return found;
    }
    return null;
  }

  String? _firstImage(dynamic value) {
    if (value is String) {
      final path = value.split('?').first.toLowerCase();
      final isMedia = RegExp(r'\.(png|jpe?g|webp|mp4|mov|webm)$').hasMatch(path);
      return value.startsWith('http') || isMedia ? value : null;
    }
    final children = value is Map
        ? value.values
        : (value is List ? value : const []);
    for (final child in children) {
      final found = _firstImage(child);
      if (found != null) return found;
    }
    return null;
  }

  /// My uploads + finished AI images (an AI image that is already in the
  /// uploads list is shown once).
  List<_MediaItem> _allItems(Iterable<UploadFile> uploads) {
    final items = <_MediaItem>[];
    final known = <String>{};
    for (final f in uploads) {
      known.add(f.url.split('?').first);
      items.add(
        _MediaItem(
          url: f.url,
          isVideo: f.isVideo,
          isAi: _isAi(f),
          name: _nameOf(f),
          source: f,
        ),
      );
    }
    for (final a in _aiItems) {
      if (known.add(a.url.split('?').first)) items.add(a);
    }
    return items;
  }

  @override
  void dispose() {
    _uploader.removeListener(_onUploaderChanged);
    _searchCtrl.dispose();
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
    if (uploader.selectedTab == "Videos") {
      uploader.pickAndUploadVideo();
    } else {
      uploader.pickAndUploadImage();
    }
  }

  // ───────────────────────── helpers ─────────────────────────

  /// AI generated upload? The field name is not known here, so it is read
  /// defensively. TODO: use the real field of UploadFile.
  bool _isAi(UploadFile file) {
    final dynamic d = file;
    for (final read in <dynamic Function()>[
          () => d.isAiGenerated,
          () => d.aiGenerated,
          () => d.isAi,
    ]) {
      try {
        final v = read();
        if (v is bool) return v;
      } catch (_) {}
    }
    for (final read in <dynamic Function()>[
          () => d.source,
          () => d.slot,
          () => d.type,
          () => d.category,
    ]) {
      try {
        final v = '${read() ?? ''}'.toLowerCase();
        if (v == 'ai' || v.contains('generated') || v.contains('ai_')) {
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  /// File name used by the search box.
  String _nameOf(UploadFile file) {
    final dynamic d = file;
    for (final read in <dynamic Function()>[
          () => d.name,
          () => d.fileName,
          () => d.filename,
    ]) {
      try {
        final v = '${read() ?? ''}'.trim();
        if (v.isNotEmpty && v != 'null') return v;
      } catch (_) {}
    }
    return file.url.split('?').first.split('/').last;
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
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFED1C24),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: _onAddNew,
              icon: const Icon(Icons.upload_file_rounded, size: 16),
              label: AppText(
                "NEW UPLOAD",
                style: TextStyle(
                  fontSize: AppFontSize.fontSize12,
                  fontWeight: FontWeight.w700,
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

            return Consumer<ProjectProvider>(
              builder: (context, projectProvider, child) {
                // Only the selected type (IMAGES / VIDEOS).
                final typed = _allItems(projectProvider.myUploads)
                    .where((file) => file.isVideo == isVideoTab)
                    .toList();
                final aiCount = typed.where((file) => file.isAi).length;
                final counts = [typed.length, typed.length - aiCount, aiCount];

                final q = _query.trim().toLowerCase();
                final files = typed.where((file) {
                  if (_source == 1 && file.isAi) return false;
                  if (_source == 2 && !file.isAi) return false;
                  if (q.isNotEmpty && !file.name.toLowerCase().contains(q)) {
                    return false;
                  }
                  return true;
                }).toList();

                return Column(
                  children: [
                    _searchRow(provider, p, isVideoTab),
                    _sourceTabs(counts, p),
                    Expanded(
                      child: AppLoadingView(
                        isInitialLoading:
                        projectProvider.isLoadingUploads &&
                            projectProvider.myUploads.isEmpty,
                        isRefreshing: provider.isUploading,
                        isDark: isDark,
                        skeleton: AppShimmerGrid(isDark: isDark),
                        child: RefreshIndicator(
                          color: AppColors.appRed,
                          onRefresh: () async {
                            await projectProvider.fetchUploads(silent: true);
                            await _loadAiJobs();
                          },
                          child: CustomScrollView(
                            physics: const AlwaysScrollableScrollPhysics(
                              parent: BouncingScrollPhysics(),
                            ),
                            slivers: [
                              SliverToBoxAdapter(child: _aiBanner()),
                              if (files.isEmpty)
                                SliverFillRemaining(
                                  hasScrollBody: false,
                                  child: _buildEmptyState(
                                    p,
                                    isVideo: isVideoTab,
                                  ),
                                )
                              else
                                SliverPadding(
                                  padding: EdgeInsets.fromLTRB(
                                    16.w,
                                    0,
                                    16.w,
                                    20.h,
                                  ),
                                  sliver: SliverGrid(
                                    gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 2,
                                      crossAxisSpacing: 10.w,
                                      mainAxisSpacing: 10.w,
                                      childAspectRatio: 1,
                                    ),
                                    delegate: SliverChildBuilderDelegate(
                                          (_, i) => _buildUploadCard(
                                        context,
                                        files[i],
                                        p,
                                      ),
                                      childCount: files.length,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  /// Search box + IMAGES / VIDEOS dropdown.
  Widget _searchRow(UploadProvider provider, AppPalette p, bool isVideoTab) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 10.h, 16.w, 0),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 46.h,
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(12.r),
                border: Border.all(color: p.border),
              ),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v),
                textInputAction: TextInputAction.search,
                style: TextStyle(fontSize: 14.sp, color: p.heading),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: 'Search uploads',
                  hintStyle: TextStyle(fontSize: 14.sp, color: p.subText),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: Color(0xFFED1C24),
                    size: 22,
                  ),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                    icon: Icon(Icons.close, size: 18, color: p.subText),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _query = '');
                    },
                  ),
                  contentPadding: EdgeInsets.symmetric(vertical: 12.h),
                ),
              ),
            ),
          ),
          SizedBox(width: 8.w),
          PopupMenuButton<String>(
            onSelected: provider.selectTab,
            color: p.surface,
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.r),
            ),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'Images',
                child: AppText('IMAGES', style: TextStyle(color: p.heading)),
              ),
              PopupMenuItem(
                value: 'Videos',
                child: AppText('VIDEOS', style: TextStyle(color: p.heading)),
              ),
            ],
            child: Container(
              height: 46.h,
              padding: EdgeInsets.symmetric(horizontal: 12.w),
              decoration: BoxDecoration(
                color: p.placeholder,
                borderRadius: BorderRadius.circular(12.r),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(
                    isVideoTab ? 'VIDEOS' : 'IMAGES',
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize12,
                      fontWeight: FontWeight.w700,
                      color: p.heading,
                    ),
                  ),
                  SizedBox(width: 4.w),
                  Icon(Icons.keyboard_arrow_down, size: 18, color: p.heading),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// All (n) | My Uploads (n) | AI Generated (n)
  Widget _sourceTabs(List<int> counts, AppPalette p) {
    const labels = ['All', 'My Uploads', 'AI Generated'];

    Widget tab(int i) {
      final selected = _source == i;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _source = i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            height: 32.h,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? p.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(8.r),
              boxShadow: selected
                  ? [
                BoxShadow(
                  color: p.shadow,
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ]
                  : null,
            ),
            child: AppText(
              '${labels[i]} (${counts[i]})',
              maxLines: 1,
              style: TextStyle(
                fontSize: AppFontSize.fontSize12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? AppColors.appRed : p.subText,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: EdgeInsets.fromLTRB(16.w, 10.h, 16.w, 10.h),
      padding: EdgeInsets.all(3.r),
      decoration: BoxDecoration(
        color: p.placeholder,
        borderRadius: BorderRadius.circular(10.r),
      ),
      child: Row(children: [tab(0), tab(1), tab(2)]),
    );
  }

  /// Black "AI IMAGE GENERATOR" banner.
  Widget _aiBanner() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // TODO: open the AI image generator screen directly.
      onTap: () => Navigator.pushNamed(context, '/AiImageGeneratorPage'),
      child: Container(
        height: 52.h,
        margin: EdgeInsets.fromLTRB(16.w, 0, 16.w, 12.h),
        padding: EdgeInsets.symmetric(horizontal: 14.w),
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(12.r),
        ),
        child: Row(
          children: [
            Image.asset(
              'assets/images/upload.png',
              width: 28.w,
              height: 28.w,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Icon(
                Icons.auto_awesome,
                color: Color(0xFFED1C24),
                size: 24,
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: AppText(
                'AI IMAGE GENERATOR',
                maxLines: 1,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: AppFontSize.fontSize14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Image.asset(
              'assets/images/crown.png',
              width: 26.w,
              height: 26.w,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  /// MyDownloadScreen-style empty state keeping MyUploadsScreen actions.
  Widget _buildEmptyState(AppPalette p, {required bool isVideo}) {
    return Builder(
      builder: (context) => Center(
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
              /* SizedBox(height: 28.h),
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
              ),*/
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUploadCard(BuildContext context, _MediaItem file, AppPalette p) {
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
        : CachedNetworkImage(
      imageUrl: file.url,
      fit: BoxFit.cover,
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
          // small dark badge, bottom left (video)
          if (file.isVideo)
            Positioned(
              left: 8.w,
              bottom: 8.w,
              child: IgnorePointer(
                child: Container(
                  width: 28.w,
                  height: 28.w,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 18.sp,
                  ),
                ),
              ),
            ),
          Positioned(
            top: 7.h,
            right: 7.w,
            child: TemplateActionPopup(
              isFavorite: false,
              // AI generated images cannot be deleted from here.
              showDelete: file.source != null,
              onDownload: () => _download(file.url, file.isVideo),
              onDelete: file.source == null ? null : () => _delete(file.source!),
            ),
          ),
        ],
      ),
    );

    // Video card tap -> play. The 3-dot menu sits on top and keeps working.
    if (!file.isVideo) return card;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _playVideo(file.url),
      child: card,
    );
  }

  void _playVideo(String url) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (_) => _VideoPreviewDialog(url: url),
    );
  }

  Future<void> _download(String url, bool isVideo) async {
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

      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();
      if (response.statusCode != 200) {
        throw Exception('Download failed (${response.statusCode})');
      }
      final bytes = await consolidateHttpClientResponseBytes(response);

      final path = url.split('?').first;
      final dot = path.lastIndexOf('.');
      final ext = dot > path.lastIndexOf('/')
          ? path.substring(dot + 1)
          : (isVideo ? 'mp4' : 'jpg');
      final dir = await getTemporaryDirectory();
      temp = File(
        '${dir.path}/upload_${DateTime.now().millisecondsSinceEpoch}.$ext',
      );
      await temp.writeAsBytes(bytes);

      if (isVideo) {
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