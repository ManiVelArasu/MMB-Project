import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:mmb_app/component/appbar_widget.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/core/api/api_endpoints.dart';
import 'package:mmb_app/network/provider/custom_theme_provider.dart';
import 'package:mmb_app/network/provider/favorite_provider.dart';
import 'package:mmb_app/network/provider/favourite_template_provider.dart';
import 'package:mmb_app/ui/screens/widget/template_popup.dart';
import 'package:mmb_app/ui/screens/widget/template_single_view_sheet.dart';
import 'package:provider/provider.dart';

import '../../Api Model/favourite_template_model.dart';

class FavouriteTemplatesScreen extends StatelessWidget {
  const FavouriteTemplatesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => FavouriteTemplateProvider()..load(),
      child: const _FavouriteTemplatesView(),
    );
  }
}

class _FavouriteTemplatesView extends StatelessWidget {
  const _FavouriteTemplatesView();

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FavouriteTemplateProvider>();
    final isDark = context.watch<CustomThemeProvider>().isDarkMode;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : Colors.white,
      appBar: CustomAppBar(
        title: 'Favourites',
        showTitle: true,
        showRightIcon: false,
      ),
      body: SafeArea(child: _body(context, provider, isDark)),
    );
  }

  Widget _body(
    BuildContext context,
    FavouriteTemplateProvider provider,
    bool isDark,
  ) {
    if (provider.isLoading && provider.templates.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: Colors.red));
    }

    return RefreshIndicator(
      color: Colors.red,
      onRefresh: provider.load,
      child: provider.templates.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(height: 200.h),
                Center(
                  child: AppText(
                    provider.error ?? 'No favourites yet',
                    style: TextStyle(
                      fontSize: 14.sp,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                ),
                if (provider.error != null)
                  Center(
                    child: TextButton(
                      onPressed: provider.load,
                      child: const AppText('Retry'),
                    ),
                  ),
              ],
            )
          : GridView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.all(16.w),
              itemCount: provider.templates.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12.w,
                mainAxisSpacing: 12.w,
                childAspectRatio: 4 / 5,
              ),
              itemBuilder: (context, index) =>
                  _card(context, provider.templates[index], isDark),
            ),
    );
  }

  Widget _card(BuildContext context, FavouriteTemplate item, bool isDark) {
    return GestureDetector(
      key: ValueKey(item.uid),
      behavior: HitTestBehavior.opaque,
      onTap: () => _openQuickView(context, item),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(
            color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CachedNetworkImage(
              imageUrl: ApiEndpoints.thumbnailUrl(item.thumbnailS3Key),
              fit: BoxFit.contain,
              placeholder: (_, __) => const Center(
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              errorWidget: (_, __, ___) =>
                  const Icon(Icons.image_outlined, color: Colors.grey),
            ),
            if (item.isLocked)
              Positioned(
                top: 5.h,
                left: 5.w,
                child: Image.asset(
                  'assets/images/crown.png',
                  width: 24.w,
                  height: 28.h,
                ),
              ),
            // 3 dot menu
            Positioned(
              top: 5.h,
              right: 5.w,
              child: SizedBox(
                width: 38.w,
                height: 25.h,
                child: TemplateActionPopup(
                  isFavorite: true,
                  showDownload: false,
                  showDelete: false,
                  onCustomize: () => _openQuickView(context, item),
                  onDownload: () {},
                  onFavorite: () => _removeFavourite(context, item),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openQuickView(BuildContext context, FavouriteTemplate item) {
    if (item.uid.isEmpty) {
      AppToast.show(context, 'Template UID not available',
          type: ToastType.error);
      return;
    }
    TemplateQuickViewSheet.show(
      context,
      templateUid: item.uid,
      categoryId: item.categoryId,
    );
  }

  Future<void> _removeFavourite(
    BuildContext context,
    FavouriteTemplate item,
  ) async {
    if (item.familyUid.isEmpty) return;

    final list = context.read<FavouriteTemplateProvider>();
    final ok = await context.read<FavoriteProvider>().toggle(
      item.familyUid,
      context,
    );
    if (!context.mounted) return;

    if (ok) {
      // server list is the truth
      await list.load();
    } else {
      AppToast.show(context, 'Something went wrong. Try again.',
          type: ToastType.error);
    }
  }
}
