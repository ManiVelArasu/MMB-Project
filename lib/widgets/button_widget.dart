import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';

class ButtonWidget extends StatefulWidget {
  final VoidCallback? buttonPress;
  final double? width;
  final double? height;
  final Decoration? decoration;
  final String title;
  final TextStyle? textStyle;
  final bool isRightIconVisible;
  final bool isLeftIconVisible;
  final String? icon;
  final bool isLoading;
  final Color? iconColor;
  final Color? iconBackgroundColor;
  final double? iconHeight;
  final double? iconWidth;
  final Color? loaderColor;
  final Color? buttonColor;
  final Color? textColor;

  /// Small text shown after the title, e.g. "1 Credit". (optional)
  final String? subTitle;

  /// Text shown next to the loader while loading. (optional)
  final String? loadingText;

  /// false = show the title as given (default: UPPERCASE).
  final bool isUpperCase;

  /// Any widget (e.g. an Icon) shown before the title. (optional)
  final Widget? leadingWidget;

  const ButtonWidget({
    super.key,
    required this.buttonPress,
    this.width,
    this.height,
    this.decoration,
    required this.title,
    this.textStyle,
    this.isRightIconVisible = false,
    this.isLeftIconVisible = false,
    this.icon = "assets/icons/basket.svg",
    this.isLoading = false,
    this.iconColor,
    this.iconBackgroundColor,
    this.iconHeight = 24,
    this.iconWidth = 24,
    this.loaderColor = Colors.white,
    this.buttonColor = Colors.black,
    this.textColor = Colors.black,
    this.subTitle,
    this.loadingText,
    this.isUpperCase = true,
    this.leadingWidget,
  });

  @override
  State<ButtonWidget> createState() => _ButtonWidgetState();
}

class _ButtonWidgetState extends State<ButtonWidget>
    with SingleTickerProviderStateMixin {
  double _scale = 1.0;

  final Duration _duration = const Duration(milliseconds: 100);

  void _onTapDown(TapDownDetails details) {
    setState(() {
      _scale = 0.95;
    });
  }

  void _onTapUp(TapUpDetails details) {
    setState(() {
      _scale = 1.0;
    });
  }

  void _onTapCancel() {
    setState(() {
      _scale = 1.0;
    });
  }

  /// .png / .jpg icons use Image.asset, everything else (svg) uses SvgPicture.
  Widget _buildIcon() {
    final path = widget.icon!;
    final height = widget.iconHeight!.h;
    final width = widget.iconWidth!.w;
    final lower = path.toLowerCase();

    if (lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp')) {
      return Image.asset(
        path,
        height: height,
        width: width,
        color: widget.iconColor,
      );
    }
    return SvgPicture.asset(
      path,
      height: height,
      width: width,
      color: widget.iconColor,
    );
  }

  Widget _buildLoader() {
    final loader = SizedBox(
      height: 24,
      width: 24,
      child: CircularProgressIndicator(color: widget.loaderColor),
    );

    if (widget.loadingText == null) return Center(child: loader);

    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 18,
            width: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: widget.loaderColor,
            ),
          ),
          SizedBox(width: 10.w),
          Text(
            widget.loadingText!,
            style:
            widget.textStyle ??
                TextStyle(
                  color: widget.textColor,
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: widget.isLoading ? null : _onTapDown,
      onTapUp: widget.isLoading
          ? null
          : (details) {
        _onTapUp(details);
        widget.buttonPress?.call();
      },
      onTapCancel: widget.isLoading ? null : _onTapCancel,
      child: AnimatedScale(
        scale: _scale,
        duration: _duration,
        curve: Curves.easeInOut,
        child: Container(
          width: widget.width,
          height: widget.height ?? 48.h,
          decoration:
          widget.decoration ??
              BoxDecoration(
                color: widget.buttonColor,
                borderRadius: BorderRadius.circular(20.r),
              ),
          child: widget.isLoading
              ? _buildLoader()
              : Padding(
            padding: EdgeInsets.symmetric(horizontal: 10.w),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (widget.leadingWidget != null)
                  Padding(
                    padding: EdgeInsets.only(right: 6.w),
                    child: widget.leadingWidget,
                  ),

                if (widget.isLeftIconVisible)
                  Padding(
                    padding: EdgeInsets.only(right: 6.w),
                    child: _buildIcon(),
                  ),

                // IMPORTANT:
                // Flexible is directly inside Row
                Flexible(
                  child: Text(
                    widget.isUpperCase
                        ? widget.title.toUpperCase()
                        : widget.title,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    softWrap: false,
                    style:
                    widget.textStyle ??
                        TextStyle(
                          color: widget.textColor,
                          fontSize: 16.sp,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),

                if (widget.subTitle != null)
                  Padding(
                    padding: EdgeInsets.only(left: 8.w),
                    child: Text(
                      widget.subTitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: TextStyle(
                        color: widget.textStyle?.color ?? widget.textColor,
                        fontSize: 10.sp,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),

                if (widget.isRightIconVisible)
                  Padding(
                    padding: EdgeInsets.only(left: 6.w),
                    child: _buildIcon(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}