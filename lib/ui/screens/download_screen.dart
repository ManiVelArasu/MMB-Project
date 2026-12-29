import 'dart:convert';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:mmb_app/component/pagination.dart';
import 'package:mmb_app/network/provider/bottom_provider.dart';
import 'package:mmb_app/widgets/color_widget.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/ui/screens/template_edit.dart';
import 'package:mmb_app/ui/screens/widget/template_popup.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:provider/provider.dart';
import '../../Api Model/project_list.dart';
import '../../Repository/project.dart';
import '../../component/appbar_widget.dart';
import '../../component/custom_widget.dart';
import '../../core/api/api_endpoints.dart';
import '../../network/provider/custom_theme_provider.dart';
import '../../network/provider/my_upload_provider.dart';
import '../../network/provider/prpject_provider.dart';
import '../../utils/theme/app.fonts.dart';

import '../shimmer/app_loading.dart';
// AppShimmer / ShimmerBox (as in home_screen)

/// project_type == "video" ah nu paakkum.
/// NOTE: ProjectListModel-la field name `projectType` illa na, inga maathunga.
bool _isVideoProject(ProjectListModel p) {
  final dynamic d = p;

  // 1. Model field
  try {
    final t = d.projectType?.toString().toLowerCase();
    if (t != null && t.isNotEmpty) return t == 'video';
  } catch (_) {}

  // 2. toJson()['project_type']
  try {
    final t = d.toJson()['project_type']?.toString().toLowerCase();
    if (t != null && t.isNotEmpty) return t == 'video';
  } catch (_) {}

  // 3. content-la video item irukka
  try {
    final c = d.content?.toString() ?? '';
    if (RegExp(r'"type"\s*:\s*"video"').hasMatch(c) ||
        RegExp(r'\.mp4', caseSensitive: false).hasMatch(c)) {
      return true;
    }
  } catch (_) {}

  return false;
}

/// "My Designs" (video: false) / "My Videos" (video: true) full list.
Future<List<ProjectListModel>> _fetchProjects({required bool video}) async {
  final result = await ProjectRepository.instance.getProject();

  if (result.isFailure || result.data == null) {
    throw Exception(result.error?.message ?? 'Unable to load projects');
  }

  final list = result.data!.data
      .where((p) => _isVideoProject(p) == video)
      .toList();

  // Kadaisiya edit pannadhu mudhalla. Date illaadhadhu kadaisila.
  final none = DateTime.fromMillisecondsSinceEpoch(0);
  list.sort((a, b) => (b.updatedAt ?? none).compareTo(a.updatedAt ?? none));

  return list;
}

/// Same type-ku rendu provider kudukka mudiyaadhu, so subclass.
class VideoProjectsController extends PaginationController<ProjectListModel> {
  VideoProjectsController({required super.fetcher, required super.idOf});
}

class MyDownloadScreen extends StatelessWidget {
  const MyDownloadScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<UploadProvider>(create: (_) => UploadProvider()),
        ChangeNotifierProvider<ProjectProvider>(
          create: (_) => ProjectProvider(),
        ),
        // Image designs
        ChangeNotifierProvider<PaginationController<ProjectListModel>>(
          create: (_) => PaginationController<ProjectListModel>(
            fetcher: localPageFetcher(() => _fetchProjects(video: false)),
            idOf: (project) => project.uid,
          )..refresh(),
        ),
        // Video designs
        ChangeNotifierProvider<VideoProjectsController>(
          create: (_) => VideoProjectsController(
            fetcher: localPageFetcher(() => _fetchProjects(video: true)),
            idOf: (project) => project.uid,
          )..refresh(),
        ),
      ],
      child: const _MyUploadsView(),
    );
  }
}

class _MyUploadsView extends StatelessWidget {
  const _MyUploadsView();

  /// Double tap guard: the editor must not be opened twice.
  static bool _isOpeningEditor = false;

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<CustomThemeProvider>().isDarkMode;
    final p = AppPalette(isDark);

    return Scaffold(
      backgroundColor: p.background,

      appBar: CustomAppBar(title: 'My Download', showRightIcon: false),

      body: SafeArea(
        child: Consumer<UploadProvider>(
          builder: (context, provider, child) {
            return Column(
              children: [
                // Images / Videos tabs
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
                  child: AppLoadingView(
                    // First load shimmer-ah PaginatedView paathukkum
                    isInitialLoading: false,
                    isRefreshing: provider.isUploading,
                    isDark: isDark,
                    skeleton: AppShimmerGrid(isDark: isDark),
                    child: Builder(
                      builder: (context) {
                        final uploadedImages = provider.uploads
                            .where((item) => !item.isVideo)
                            .toList();
                        final uploadedVideos = provider.uploads
                            .where((item) => item.isVideo)
                            .toList();

                        // VIDEOS TAB
                        if (provider.selectedTab == "Videos") {
                          final videos = context
                              .read<VideoProjectsController>();

                          return PaginatedView<ProjectListModel>(
                            controller: videos,
                            padding: EdgeInsets.all(16.r),
                            loading: AppShimmerGrid(isDark: isDark),
                            empty: _buildEmptyState(p, context, isVideo: true),
                            headerSlivers: [
                              // Uploaded videos
                              if (uploadedVideos.isNotEmpty)
                                SliverToBoxAdapter(
                                  child: Column(
                                    crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                    children: [
                                      _sectionTitle('My Uploads', p),
                                      _buildMasonryGrid(
                                        context,
                                        uploadedVideos,
                                        provider,
                                        p,
                                      ),
                                      SizedBox(height: 12.h),
                                    ],
                                  ),
                                ),
                            ],
                            // Video projects
                            itemsTitle: _sectionTitle('My Videos', p),
                            sliverBuilder: (context, projects) =>
                                SliverGrid.builder(
                                  itemCount: projects.length,
                                  gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    crossAxisSpacing: 12.w,
                                    mainAxisSpacing: 14.h,
                                    childAspectRatio: 0.78,
                                  ),
                                  itemBuilder: (context, index) =>
                                      _buildDownloadedProjectCard(
                                        context,
                                        projects[index],
                                        p,
                                        provider,
                                        videos,
                                      ),
                                ),
                          );
                        }

                        // IMAGES TAB
                        final designs = context
                            .read<PaginationController<ProjectListModel>>();

                        return PaginatedView<ProjectListModel>(
                          controller: designs,
                          padding: EdgeInsets.all(16.r),
                          loading: AppShimmerGrid(isDark: isDark),
                          empty: _buildEmptyState(p, context, isVideo: false),
                          headerSlivers: [
                            // Uploaded images
                            if (uploadedImages.isNotEmpty)
                              SliverToBoxAdapter(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _sectionTitle('My Uploads', p),
                                    _buildMasonryGrid(
                                      context,
                                      uploadedImages,
                                      provider,
                                      p,
                                    ),
                                    SizedBox(height: 12.h),
                                  ],
                                ),
                              ),
                          ],
                          // Downloaded projects
                          itemsTitle: _sectionTitle('My Designs', p),
                          sliverBuilder: (context, projects) =>
                              SliverGrid.builder(
                                itemCount: projects.length,
                                gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  crossAxisSpacing: 12.w,
                                  mainAxisSpacing: 14.h,
                                  childAspectRatio: 0.78,
                                ),
                                itemBuilder: (context, index) =>
                                    _buildDownloadedProjectCard(
                                      context,
                                      projects[index],
                                      p,
                                      provider,
                                      designs,
                                    ),
                              ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, AppPalette p) {
    return Padding(
      padding: EdgeInsets.only(bottom: 10.h),
      child: AppText(
        title,
        style: TextStyle(
          fontSize: 16.sp,
          fontWeight: FontWeight.w700,
          color: p.heading,
        ),
      ),
    );
  }

  Widget _buildEmptyState(
      AppPalette p,
      BuildContext context, {
        required bool isVideo,
      }) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Padding(
            padding: EdgeInsets.fromLTRB(28.w, 24.h, 28.w, 56.h),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Illustration on a soft circle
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
                  isVideo ? 'No Videos Yet' : 'No Downloads Yet',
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
                      ? 'Videos you download will appear here.'
                      : 'Create a design and download it. '
                      'You will find it here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14.sp,
                    height: 1.5,
                    color: p.subText,
                  ),
                ),

                SizedBox(height: 28.h),

                // Main action
                SizedBox(
                  width: double.infinity,
                  height: 48.h,
                  child: FilledButton.icon(
                    onPressed: () {
                      context.read<BottomNavProvider>().updateIndex(0);
                      Navigator.of(context).popUntil((route) => route.isFirst);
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

                // Second action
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

  /// Loader over the screen; the list stays visible behind it.
  NavigatorState _showLoader(BuildContext context, bool isDark) {
    final navigator = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (_) => PopScope(
        canPop: false,
        child: Center(
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const CircularProgressIndicator(color: Color(0xFFED1C24)),
          ),
        ),
      ),
    );
    return navigator;
  }

  /// URL / key video file-aa nu extension paathu decide pannum.
  bool _isVideoUrl(String url) {
    final path = url.toLowerCase().split('?').first;
    return RegExp(r'\.(mp4|mov|webm|mkv)$').hasMatch(path);
  }

  /// Video project-na video-vaiyum, image project-na image-yaiyum
  /// gallery-la save pannum.
  /// [imageUrl] = thumbnail_s3_key-oda full URL (video-na .mp4).
  Future<void> _downloadProject(
      BuildContext context,
      ProjectListModel project,
      String imageUrl,
      ) async {
    final overlay = Overlay.of(context, rootOverlay: true);
    final isVideo = _isVideoUrl(imageUrl) || _isVideoProject(project);

    if (imageUrl.isEmpty) {
      AppToast.showOn(
        overlay,
        isVideo
            ? 'No video available to download'
            : 'No image available to download',
        type: ToastType.error,
      );
      return;
    }

    final isDark = context.read<CustomThemeProvider>().isDarkMode;
    final navigator = _showLoader(context, isDark);
    final client = HttpClient();
    File? tempFile;

    try {
      // Gallery permission
      if (!await Gal.hasAccess(toAlbum: true)) {
        final granted = await Gal.requestAccess(toAlbum: true);
        if (!granted) {
          throw Exception('Storage permission denied');
        }
      }

      final request = await client.getUrl(Uri.parse(imageUrl));
      final response = await request.close();

      if (response.statusCode != 200) {
        throw Exception('Download failed (${response.statusCode})');
      }

      final lower = imageUrl.toLowerCase().split('?').first;
      final String ext;
      if (isVideo) {
        ext = lower.endsWith('.mov')
            ? 'mov'
            : lower.endsWith('.webm')
            ? 'webm'
            : lower.endsWith('.mkv')
            ? 'mkv'
            : 'mp4';
      } else {
        ext = lower.endsWith('.png')
            ? 'png'
            : lower.endsWith('.webp')
            ? 'webp'
            : 'jpg';
      }

      final dir = await getTemporaryDirectory();
      tempFile = File(
        '${dir.path}/${project.uid ?? DateTime.now().millisecondsSinceEpoch}.$ext',
      );

      // File-ku direct-aa stream: periya video-vum memory-la load aagaadhu
      await response.pipe(tempFile.openWrite());

      if (isVideo) {
        await Gal.putVideo(tempFile.path, album: 'MMB');
      } else {
        await Gal.putImage(tempFile.path, album: 'MMB');
      }

      AppToast.showOn(
        overlay,
        isVideo ? 'Video saved to gallery' : 'Image saved to gallery',
        type: ToastType.success,
      );
    } catch (e) {
      debugPrint('❌ Download error: $e');
      AppToast.showOn(
        overlay,
        isVideo ? 'Failed to download video' : 'Failed to download image',
        type: ToastType.error,
      );
    } finally {
      client.close();
      navigator.pop(); // close loader
      try {
        await tempFile?.delete();
      } catch (_) {}
    }
  }

  Future<void> _confirmDeleteProject(
      BuildContext context,
      ProjectListModel project,
      PaginationController<ProjectListModel> designs,
      ) async {
    final projectProvider = context.read<ProjectProvider>();
    final overlay = Overlay.of(context, rootOverlay: true);

    final isDark = context.read<CustomThemeProvider>().isDarkMode;
    final projectName = project.name?.trim().isNotEmpty == true
        ? project.name!.trim()
        : 'Untitled Project';

    final confirm = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (ctx) => Dialog(
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Delete this design?',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black,
                ),
              ),
              const SizedBox(height: 12),
              AppText(
                '\u201C$projectName\u201D will be removed from your downloads. '
                    'Files you already downloaded stay on your device.',
                style: TextStyle(
                  fontSize: 15,
                  height: 1.45,
                  color: isDark ? Colors.white70 : const Color(0xFF444444),
                ),
              ),
              const SizedBox(height: 22),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isDark ? Colors.white : Colors.black,
                      side: BorderSide(
                        color: isDark ? Colors.white : Colors.black,
                        width: 1.4,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const AppText(
                      'CANCEL',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFED1C24),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 26,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const AppText(
                      'DELETE',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (confirm != true) return;

    if (!context.mounted) return;
    final navigator = _showLoader(context, isDark);

    var ok = false;
    try {
      ok = await projectProvider.deleteProject(project.uid);
    } catch (e) {
      debugPrint('Delete error: $e');
    } finally {
      navigator.pop(); // close loader
    }

    if (ok) {
      designs.removeWhere((item) => item.uid == project.uid);
      designs.reload(); // page offset sari aaga
    }

    AppToast.showOn(
      overlay,
      ok ? 'Project deleted' : 'Failed to delete project',
      type: ok ? ToastType.success : ToastType.error,
    );
  }

  /// Edit -> opens the saved project in the editor. The editor loads the
  /// project and calls the UPDATE project API as soon as it opens.
  /// Used by the card tap AND the "Edit" item of the 3-dot menu.
  Future<void> _openProjectInEditor(
      BuildContext context,
      ProjectListModel project,
      PaginationController<ProjectListModel> designs,
      ) async {
    if (_isOpeningEditor) return; // double tap guard

    final uid = project.uid?.trim() ?? '';
    if (uid.isEmpty) {
      AppToast.show(
        context,
        'Project UID not available',
        type: ToastType.error,
      );
      return;
    }

    String? content;
    int? templateId;
    try {
      final dynamic raw = (project as dynamic).content;
      if (raw != null) content = raw is String ? raw : jsonEncode(raw);
    } catch (_) {}
    try {
      final dynamic t = (project as dynamic).templateId;
      templateId = t is int ? t : int.tryParse('$t');
    } catch (_) {}

    TemplateEditScreen.exitSave = null;
    final route = MaterialPageRoute<void>(
      builder: (_) => TemplateEditScreen(
        projectUid: uid,
        projectName: project.name,
        projectContent: content,
        projectTemplateId: templateId,
      ),
    );

    _isOpeningEditor = true;
    try {
      await Navigator.push(context, route); // wait until the user comes back
      await route.completed; // editor is closed
      await Future<void>.delayed(const Duration(milliseconds: 300));
      try {
        await TemplateEditScreen.exitSave; // let the last save finish
      } catch (_) {}
    } finally {
      _isOpeningEditor = false;
    }

    // Background reload: no shimmer, the current list stays on screen.
    await designs.reload();
  }

  Widget _buildDownloadedProjectCard(
      BuildContext context,
      ProjectListModel project,
      AppPalette p,
      UploadProvider provider,
      PaginationController<ProjectListModel> designs,
      ) {
    final key = project.thumbnailS3Key?.trim() ?? '';

    final imageUrl = key.isEmpty
        ? ''
        : key.startsWith('http://') || key.startsWith('https://')
        ? key
        : '${ApiEndpoints.cdnImageUrl}/$key';

    // project_type == video (draft-la key illaama irundhaalum) -> play icon
    final isVideo = _isVideoUrl(imageUrl) || _isVideoProject(project);

    final card = Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
        boxShadow: [
          BoxShadow(color: p.shadow, blurRadius: 7, offset: const Offset(0, 2)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              children: [
                // Project Image / Video preview
                Positioned.fill(
                  child: isVideo
                  // Video file-ah CachedNetworkImage-la kaattina broken
                  // icon varum, so play icon kaattrom
                      ? Container(
                    color: p.isDark
                        ? const Color(0xFF1E1E1E)
                        : Colors.black,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.play_circle_outline,
                      color: Colors.white,
                      size: 42,
                    ),
                  )
                      : imageUrl.isEmpty
                      ? Container(
                    color: p.placeholder,
                    child: Icon(
                      Icons.image_outlined,
                      size: 40,
                      color: p.mutedIcon,
                    ),
                  )
                      : CachedNetworkImage(
                    imageUrl: imageUrl,
                    cacheKey:
                    '$imageUrl?v=${project.updatedAt?.millisecondsSinceEpoch ?? 0}',
                    width: double.infinity,
                    height: double.infinity,
                    fit: BoxFit.cover,
                    // No loader on the cards: the same shimmer as the
                    // first load, until the image is ready.
                    fadeInDuration: const Duration(milliseconds: 200),
                    placeholder: (context, url) => AppShimmer(
                      isDark: p.isDark,
                      child: ShimmerBox(width: double.infinity, radius: 0),
                    ),
                    errorWidget: (context, url, error) => Container(
                      color: p.placeholder,
                      child: Center(
                        child: Icon(
                          Icons.broken_image_outlined,
                          size: 35,
                          color: p.mutedIcon,
                        ),
                      ),
                    ),
                  ),
                ),

                // Three Dot Menu - Top Right
                Positioned(
                  top: 7.h,
                  right: 7.w,
                  child: TemplateActionPopup(
                    isFavorite: false,
                    onEdit: () => _openProjectInEditor(context, project, designs),
                    onDownload: () =>
                        _downloadProject(context, project, imageUrl),
                    onDelete: () =>
                        _confirmDeleteProject(context, project, designs),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: AppText(
              project.name?.trim().isNotEmpty == true
                  ? project.name!
                  : 'Untitled Project',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: AppFontSize.fontSize14,
                fontWeight: FontWeight.w400,
                color: p.body,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: AppText(
              _getEditedTime(project.updatedAt?.toIso8601String()),
              maxLines: 1,
              style: TextStyle(
                fontSize: AppFontSize.fontSize13,
                fontWeight: FontWeight.w400,

                color: AppColors.appGrey,
              ),
            ),
          ),
        ],
      ),
    );

    // Tapping anywhere on the card opens the project in the editor.
    // The 3-dot menu sits on top, so it still opens its own menu.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openProjectInEditor(context, project, designs),
      child: card,
    );
  }

  String _getEditedTime(String? dateString) {
    if (dateString == null || dateString.isEmpty) {
      return 'Edited recently';
    }

    final editedDate = DateTime.tryParse(dateString);

    if (editedDate == null) return 'Edited recently';

    final difference = DateTime.now().difference(editedDate);

    if (difference.inDays >= 365) {
      return 'Edited ${difference.inDays ~/ 365} year${difference.inDays ~/ 365 == 1 ? '' : 's'} ago';
    } else if (difference.inDays >= 30) {
      return 'Edited ${difference.inDays ~/ 30} month${difference.inDays ~/ 30 == 1 ? '' : 's'} ago';
    } else if (difference.inDays >= 1) {
      return 'Edited ${difference.inDays} day${difference.inDays == 1 ? '' : 's'} ago';
    } else if (difference.inHours >= 1) {
      return 'Edited ${difference.inHours} hour${difference.inHours == 1 ? '' : 's'} ago';
    } else if (difference.inMinutes >= 1) {
      return 'Edited ${difference.inMinutes} min ago';
    }

    return 'Edited just now';
  }

  Widget _buildMasonryGrid(
      BuildContext context,
      List<UploadItem> items,
      UploadProvider provider,
      AppPalette p,
      ) {
    final leftItems = <UploadItem>[];
    final rightItems = <UploadItem>[];

    for (int i = 0; i < items.length; i++) {
      if (i.isEven) {
        leftItems.add(items[i]);
      } else {
        rightItems.add(items[i]);
      }
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            children: leftItems.map((item) {
              return _buildUploadItem(context, item, provider, p);
            }).toList(),
          ),
        ),

        SizedBox(width: 12.w),

        Expanded(
          child: Column(
            children: rightItems.map((item) {
              return _buildUploadItem(context, item, provider, p);
            }).toList(),
          ),
        ),
      ],
    );
  }

  /// Saves an uploaded image / video to the gallery.
  Future<void> _downloadItem(BuildContext context, UploadItem item) async {
    final overlay = Overlay.of(context, rootOverlay: true);
    try {
      if (!await Gal.hasAccess(toAlbum: true) &&
          !await Gal.requestAccess(toAlbum: true)) {
        throw Exception('Storage permission denied');
      }

      item.isVideo
          ? await Gal.putVideo(item.path, album: 'MMB')
          : await Gal.putImage(item.path, album: 'MMB');

      AppToast.showOn(overlay, 'Saved to gallery', type: ToastType.success);
    } catch (e) {
      debugPrint('Download error: $e');
      AppToast.showOn(overlay, 'Failed to save', type: ToastType.error);
    }
  }

  Widget _buildUploadItem(
      BuildContext context,
      UploadItem item,
      UploadProvider provider,
      AppPalette p,
      ) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          children: [
            // Image
            if (item.isVideo)
              Container(
                width: double.infinity,
                height: 180,
                color: p.isDark ? const Color(0xFF1E1E1E) : Colors.black,
                alignment: Alignment.center,
                child: const Icon(
                  Icons.play_circle_outline,
                  color: Colors.white,
                  size: 42,
                ),
              )
            else
              Image.file(
                File(item.path),
                width: double.infinity,
                fit: BoxFit.fitWidth,
              ),

            // 3 Dot
            Positioned(
              top: 8,
              right: 8,
              child: PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                iconSize: 22,
                color: p.isDark ? const Color(0xFF242424) : Colors.white,
                elevation: 5,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                icon: Container(
                  width: 27,
                  height: 27,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: const Icon(
                    Icons.more_horiz,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                onSelected: (value) {
                  if (value == "download") {
                    _downloadItem(context, item);
                  } else if (value == "delete") {
                    provider.deleteUpload(item.id);
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem<String>(
                    value: "download",
                    height: 38,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.file_download_outlined,
                          size: 17,
                          color: p.icon,
                        ),
                        const SizedBox(width: 8),
                        AppText(
                          "DOWNLOAD",
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: p.icon,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: "delete",
                    height: 38,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.delete_outline, size: 17, color: p.icon),
                        const SizedBox(width: 8),
                        AppText(
                          "DELETE",
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: p.icon,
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