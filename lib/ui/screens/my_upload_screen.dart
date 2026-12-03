import 'dart:io';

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

import '../../component/custom_widget.dart';
import '../../network/provider/custom_theme_provider.dart';
import '../../network/provider/my_upload_provider.dart';
import '../../network/provider/prpject_provider.dart';
import '../../utils/theme/app.colors.dart';
import '../../utils/theme/app.fonts.dart';
import '../../widgets/button_widget.dart';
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
        _message(ScaffoldMessenger.of(context), error);
        _uploader.clearError();
      } else {
        context.read<ProjectProvider>().fetchUploads(silent: true);
      }
    }
    _wasUploading = _uploader.isUploading;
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
              onPressed: () {
                context.read<UploadProvider>().pickAndUploadImage();
              },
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

      body: Consumer<UploadProvider>(
        builder: (context, provider, child) {
          return Column(
            children: [
              Container(
                width: double.infinity,
                color: AppColors.appWhite,
                padding: const EdgeInsets.only(left: 10, top: 14, bottom: 10),
                child: Row(
                  children: [
                    _tab("Images", provider, p),
                    const SizedBox(width: 24),
                    _tab("Videos", provider, p),
                  ],
                ),
              ),

              Expanded(
                child: Consumer<ProjectProvider>(
                  builder: (context, projectProvider, child) {
                    final files = projectProvider.myUploads
                        .where(
                          (file) =>
                              file.isVideo ==
                              (provider.selectedTab != "Images"),
                        )
                        .toList();

                    return AppLoadingView(
                      isInitialLoading:
                          projectProvider.isLoadingUploads &&
                          projectProvider.myUploads.isEmpty,
                      isRefreshing: provider.isUploading,
                      isDark: isDark,
                      skeleton: AppShimmerGrid(isDark: isDark),
                      child: RefreshIndicator(
                        onRefresh: () =>
                            projectProvider.fetchUploads(silent: true),
                        child: files.isEmpty
                            ? LayoutBuilder(
                                builder: (context, box) => ListView(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  children: [
                                    SizedBox(
                                      height: box.maxHeight,
                                      child: _buildEmptyState(p),
                                    ),
                                  ],
                                ),
                              )
                            : GridView.builder(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(12),
                                itemCount: files.length,
                                gridDelegate:
                                    const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 2,
                                      crossAxisSpacing: 12,
                                      mainAxisSpacing: 12,
                                      childAspectRatio: 0.85,
                                    ),
                                itemBuilder: (context, index) =>
                                    _buildUploadCard(context, files[index], p),
                              ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Shared "No Downloads Yet" state for the Images and Videos tabs.
  Widget _buildEmptyState(AppPalette p) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              "assets/images/no_downloads.png",
              width: 120,
              height: 120,
            ),
            AppText(
              'No Uploads Yet',
              style: TextStyle(
                fontSize: AppFontSize.fontSize18,
                fontWeight: FontWeight.w700,
                color: p.heading,
              ),
            ),

            const SizedBox(height: 8),

            AppText(
              'Your uploaded images and videos will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppFontSize.fontSize13,
                color: p.subText,
              ),
            ),

            const SizedBox(height: 20),

            Row(
              children: [
                Flexible(
                  child: ButtonWidget(
                    buttonPress: () {
                      Navigator.pushNamed(context, "/BrowseTemplatesScreen");
                    },
                    title: "Explore Templates",
                    textColor: AppColors.appRed,
                    buttonColor: p.isDark
                        ? Colors.transparent
                        : AppColors.appWhite,
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.appRed),
                      borderRadius: const BorderRadius.all(Radius.circular(15)),
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                Flexible(
                  child: ButtonWidget(
                    buttonPress: () {
                      context.read<BottomNavProvider>().updateIndex(0);
                    },
                    title: "Create a Design",
                    textColor: AppColors.appWhite,
                    buttonColor: AppColors.appRed,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // Image only (no name) + 3 dot menu.
  Widget _buildUploadCard(BuildContext context, UploadFile file, AppPalette p) {
    return ClipRRect(
      key: ValueKey(file.url),
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (file.isVideo)
            const ColoredBox(
              color: Colors.black,
              child: Icon(
                Icons.play_circle_outline,
                color: Colors.white,
                size: 42,
              ),
            )
          else
            CachedNetworkImage(
              imageUrl: file.url,
              fit: BoxFit.cover,
              placeholder: (_, __) => ColoredBox(
                color: p.placeholder,
                child: const Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              errorWidget: (_, __, ___) => ColoredBox(
                color: p.placeholder,
                child: Icon(
                  Icons.broken_image_outlined,
                  size: 35,
                  color: p.mutedIcon,
                ),
              ),
            ),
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
  }

  void _message(ScaffoldMessengerState messenger, String text) {
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _download(UploadFile file) async {
    final messenger = ScaffoldMessenger.of(context);
    final client = HttpClient();
    File? temp;

    try {
      if (!await Gal.hasAccess() && !await Gal.requestAccess()) {
        _message(messenger, 'Storage permission denied');
        return;
      }
      _message(messenger, 'Downloading...');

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
      _message(messenger, 'Saved to gallery');
    } catch (e) {
      debugPrint('❌ Download error: $e');
      _message(messenger, 'Download failed');
    } finally {
      client.close();
      try {
        await temp?.delete();
      } catch (_) {}
    }
  }

  Future<void> _delete(UploadFile file) async {
    final provider = context.read<ProjectProvider>();
    final messenger = ScaffoldMessenger.of(context);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this upload?'),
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
    _message(messenger, ok ? 'Deleted' : 'Failed to delete');
  }

  Widget _tab(String title, UploadProvider provider, AppPalette p) {
    final selected = provider.selectedTab == title;

    return GestureDetector(
      onTap: () {
        provider.selectTab(title);
      },
      child: Container(
        padding: const EdgeInsets.only(bottom: 5),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? const Color(0xFFED1C24) : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: AppText(
          title,
          style: TextStyle(
            fontSize: AppFontSize.fontSize14,
            fontWeight: FontWeight.w600,
            color: selected ? p.tabActive : p.tabInactive,
          ),
        ),
      ),
    );
  }
}
