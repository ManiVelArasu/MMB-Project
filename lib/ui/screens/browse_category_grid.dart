import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../Api Model/industries.dart';
import '../../../core/api/api_endpoints.dart';
import '../../../network/provider/industry_provider.dart';

/// Shared "Browse Categories" grid.
/// Needs an [IndustryProvider] above it in the widget tree.
class BrowseCategoriesGrid extends StatelessWidget {
  const BrowseCategoriesGrid({super.key, required this.fg});

  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Consumer<IndustryProvider>(
      builder: (context, ip, _) {
        if (ip.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }
        if (ip.errorMessage != null) {
          return _message(ip.errorMessage!, retry: ip.fetchAssetCategories);
        }
        final list = ip.categories;
        if (list.isEmpty) {
          return _message('No categories found');
        }
        return GridView.builder(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          physics: const BouncingScrollPhysics(),
          itemCount: list.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 8,
            mainAxisSpacing: 16,
            childAspectRatio: 0.78,
          ),
          itemBuilder: (_, i) => _categoryItem(context, list[i]),
        );
      },
    );
  }

  Widget _message(String text, {VoidCallback? retry}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppText(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: fg),
            ),
            if (retry != null) ...[
              const SizedBox(height: 12),
              TextButton(onPressed: retry, child: const Text('Retry')),
            ],
          ],
        ),
      ),
    );
  }

  Widget _categoryItem(BuildContext context, Industries c) {
    final url = _categoryImageUrl(c);
    final fallback = Icon(Icons.category_outlined, size: 40, color: fg);

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _openCategory(context, c),
      child: Column(
        children: [
          Expanded(
            child: url.isEmpty
                ? fallback
                : CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.contain,
              placeholder: (_, __) => const SizedBox(),
              errorWidget: (_, __, ___) => fallback,
            ),
          ),
          const SizedBox(height: 6),
          AppText(
            (c.name ?? '').toUpperCase(),
            maxLines: 3,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              height: 1.15,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  String _categoryImageUrl(Industries c) {
    final key = (c.iconS3Key ?? '').toString().trim();
    if (key.isEmpty) return '';
    return key.startsWith('http') ? key : '${ApiEndpoints.cdnImageUrl}/$key';
  }

  Future<void> _openCategory(BuildContext context, Industries c) async {
    final ip = context.read<IndustryProvider>();
    ip.selectCategory(c);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('saved_category_name', c.name ?? '');
    await prefs.setString('saved_category_slug', c.slug ?? '');

    if (!context.mounted) return;
    Navigator.pushNamed(context, '/BrowseTemplatesScreen');
  }
}