import 'package:flutter/material.dart';

/// Common shimmer (skeleton) placeholder. No package needed.
/// Leave [width] / [height] null to fill a parent that has a fixed size.
class ShimmerLoaderBox extends StatefulWidget {
  final bool isDark;
  final double? width;
  final double? height;
  final double radius;

  const ShimmerLoaderBox({
    super.key,
    required this.isDark,
    this.width,
    this.height,
    this.radius = 8,
  });

  @override
  State<ShimmerLoaderBox> createState() => _ShimmerLoaderBoxState();
}

class _ShimmerLoaderBoxState extends State<ShimmerLoaderBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base =
    widget.isDark ? const Color(0xFF2A2A2A) : const Color(0xFFE9E9EC);
    final shine =
    widget.isDark ? const Color(0xFF3D3D3D) : const Color(0xFFF7F7F9);

    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        // light band moves from left (outside) to right (outside)
        final x = -3 + 4 * _c.value;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(x, -0.3),
              end: Alignment(x + 2, 0.3),
              colors: [base, shine, base],
            ),
          ),
        );
      },
    );
  }
}