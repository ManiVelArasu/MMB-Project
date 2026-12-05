import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';

class BusinessCategoryCard extends StatelessWidget {
  final String category;
  final String subCategories;
  final VoidCallback onEditTap;

  const BusinessCategoryCard({
    super.key,
    required this.category,
    required this.subCategories,
    required this.onEditTap,
  });

  @override
  Widget build(BuildContext context) {
    final String cleanCategory = category.trim();
    final String cleanSubCategories = subCategories.trim();

    final bool hasCategory = cleanCategory.isNotEmpty;
    final bool hasSubCategories = cleanSubCategories.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F8F8),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: const Color(0xFFFFE4E5), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header
          Row(
            children: [
              Expanded(
                child: AppText(
                  'Business Category',
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize12,
                    fontWeight: FontWeight.w400,
                    color: AppColors.appBlack,
                  ),
                ),
              ),
              GestureDetector(
                onTap: onEditTap,
                child: AppText(
                  'EDIT',
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize11,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFFF252D),
                  ),
                ),
              ),
            ],
          ),

          // Main Category (only shown when non-empty)
          if (hasCategory) ...[
            SizedBox(height: 10.h),
            AppText(
              cleanCategory,
              style: TextStyle(
                fontSize: AppFontSize.fontSize22,
                fontWeight: FontWeight.w500,
                color: const Color(0xFFFF252D),
                height: 1.15,
              ),
            ),
          ],

          // Subcategories (only shown when non-empty)
          if (hasSubCategories) ...[
            SizedBox(height: hasCategory ? 4.h : 10.h),
            AppText(
              cleanSubCategories,
              style: TextStyle(
                fontSize: AppFontSize.fontSize18,
                fontWeight: FontWeight.w400,
                color: AppColors.lightedGrey,
                height: 1.15,
              ),
            ),
          ],
        ],
      ),
    );
  }
}