import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Onboarding - 3 pages. Every number below is measured from the Figma
/// frames (390 x 842) and written as a FRACTION of the frame, so the design
/// scales to any phone / tablet.
///
/// Phone mockups (page 1 and 2) are placed by their VISIBLE area:
/// the PNG is scanned once for its non-transparent pixels and that visible
/// part is drawn exactly into [_PageData.sideBox], so transparent margins
/// inside the PNG can never shrink or shift it.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _Seg {
  const _Seg(this.text, {this.bold = false});
  final String text;
  final bool bold;
}

class _Line {
  const _Line(this.segs, {this.align = Alignment.centerLeft});
  final List<_Seg> segs;
  final Alignment align;
}

class _Key {
  const _Key(
      this.line1,
      this.line2,
      this.left,
      this.top, {
        this.bigSecond = false,
      });

  final String line1;
  final String line2;
  final double left;
  final double top;
  final bool bigSecond;
}

class _Star {
  const _Star(this.asset, this.left, this.top, this.width);
  final String asset;
  final double left;
  final double top;
  final double width;
}

class _PageData {
  const _PageData({
    required this.title,
    required this.background,
    this.sideImage,
    this.sideBox,
    this.sideFromLeft = false,
    this.titleTop = 0.1055,
    this.titleLeft = 0.19,
    this.titleRight = 0.14,
    this.subWhite,
    this.subTop = 0.243,
    this.bottomText,
    this.bottomTop = 0.7475,
    this.keys = const [],
    this.stars = const [],
  });

  final List<_Line> title;
  final String background;
  final String? sideImage;

  /// Where the VISIBLE part of the phone mockup sits in the Figma frame
  /// (fractions: left, top, right, bottom). right > 1 / left < 0 = bleeds out.
  final Rect? sideBox;

  /// true = the mockup comes in from the left edge (page 2).
  final bool sideFromLeft;

  final double titleTop;
  final double titleLeft;
  final double titleRight;
  final String? subWhite;
  final double subTop;
  final String? bottomText;
  final double bottomTop;
  final List<_Key> keys;
  final List<_Star> stars;
}

class _Geo {
  const _Geo(this.left, this.width, this.height);

  final double left;
  final double width;
  final double height;

  double x(double fraction) => left + fraction * width;
  double y(double fraction) => fraction * height;
}

class _EdgeBandsPainter extends CustomPainter {
  const _EdgeBandsPainter(this.image, this.cardRect);
  final ui.Image image;
  final Rect cardRect;

  @override
  void paint(Canvas canvas, Size size) {
    final iw = image.width.toDouble();
    final ih = image.height.toDouble();
    final paint = Paint()..filterQuality = FilterQuality.low;

    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, 1, ih),
      Rect.fromLTRB(0, cardRect.top, cardRect.left + 1, cardRect.bottom),
      paint,
    );
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(iw - 1, 0, 1, ih),
      Rect.fromLTRB(
        cardRect.right - 1,
        cardRect.top,
        size.width,
        cardRect.bottom,
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _EdgeBandsPainter old) =>
      old.image != image || old.cardRect != cardRect;
}

/// Draws only the visible part [src] of the mockup PNG into [dest].
class _SidePainter extends CustomPainter {
  const _SidePainter(this.image, this.src, this.dest);
  final ui.Image image;
  final Rect src;
  final Rect dest;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      image,
      src,
      dest,
      Paint()
        ..filterQuality = FilterQuality.high
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(covariant _SidePainter old) =>
      old.image != image || old.src != src || old.dest != dest;
}

class _RectClipper extends CustomClipper<Rect> {
  const _RectClipper(this.rect);
  final Rect rect;

  @override
  Rect getClip(Size size) => rect;

  @override
  bool shouldReclip(covariant _RectClipper old) => old.rect != rect;
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const Color _red = Color(0xFFEC1F24);
  static const Color _lightPink = Color(0xFFFBD9DA);
  static const Color _dark = Color(0xFF1B1B1B);
  static const Color _descGrey = Color(0xFF525252);
  static const Color _descPink = Color(0xFFFFE4E5);
  static const String _boxAsset = 'assets/images/box.png';

  /// Exact Figma artboard (Frame 76497 / 76499 / 76500).
  static const double _figmaAspect = 390 / 842;
  static const double _dotsCenterY = 0.9545;

  /// Text sizes measured from Figma (fractions of the frame width).
  static const double _titleFont = 0.0725;
  static const double _titleLineHeight = 1.16;
  static const double _bodyFont = 0.0708;
  static const double _bodyLineHeight = 1.02;

  final PageController _controller = PageController();
  int _currentPage = 0;

  final Map<String, ui.Image> _images = {};
  final Map<String, Rect> _visible = {}; // visible pixels of side images
  final Set<String> _requested = {};

  static const List<_PageData> _pages = [
    // ---------------- page 1 ----------------
    _PageData(
      title: [
        _Line([_Seg('PICK A')]),
        _Line([_Seg('TEMPLATE', bold: true), _Seg(' POST IN A')]),
        _Line([_Seg('MINUTE', bold: true)], align: Alignment.centerRight),
      ],
      background: 'assets/images/onBoarding1.png',
      sideImage: 'assets/images/onBoardingImage1.png',
      sideFromLeft: false,
      // left, top, right, bottom  (Figma: phone is cut by the right edge)
      sideBox: Rect.fromLTRB(0.154, 0.278, 1.0, 0.878),
      titleLeft: 0.19,
      titleRight: 0.14,
      bottomText: 'Offers, festivals,\n'
          'new arrivals and more.\n'
          'Choose a design made\n'
          'for your kind of\n'
          'business and share it.',
    ),

    // ---------------- page 2 ----------------
    _PageData(
      title: [
        _Line([_Seg('YOUR')]),
        _Line([_Seg('BRAND', bold: true), _Seg(' ON EVERY')]),
        _Line([_Seg('POST', bold: true)], align: Alignment.centerRight),
      ],
      background: 'assets/images/onBoadring2.png',
      sideImage: 'assets/images/onBoardingImage2.png',
      sideFromLeft: true,
      // Figma: phone is cut by the left edge
      sideBox: Rect.fromLTRB(0.0, 0.40, 0.895, 0.877),
      titleLeft: 0.21,
      titleRight: 0.21,
      subWhite: 'Set up your business\n'
          'once. We add your logo,\n'
          'name and phone number\n'
          'to every design.',
    ),

    // ---------------- page 3 ----------------
    _PageData(
      title: [
        _Line([_Seg('LET')]),
        _Line([_Seg('AI', bold: true), _Seg(' DO THE HEAVY')]),
        _Line([_Seg('WORK', bold: true)], align: Alignment.centerRight),
      ],
      background: 'assets/images/onBoarding3.png',
      titleLeft: 0.21,
      titleRight: 0.22,
      bottomText: 'Offers, festivals, new\n'
          'arrivals and more.\n'
          'Choose a design made\n'
          'for your kind of business\n'
          'and share it.',
      keys: [
        _Key('REMOVE', 'BG', 0.67, 0.358, bigSecond: true),
        _Key('GENERATE', 'IMAGE', 0.67, 0.477, bigSecond: true),
        _Key('MAGIC', 'BG', 0.07, 0.595, bigSecond: true),
        _Key('POST', 'CAPTION', 0.37, 0.595),
        _Key('GENERATE', 'CONTENT', 0.67, 0.595),
      ],
      stars: [
        _Star('assets/images/onBoardingStar1.png', 0.162, 0.227, 0.106),
        _Star('assets/images/onBoardingStar2.png', 0.293, 0.224, 0.154),
        _Star('assets/images/onBoardingStar3.png', 0.122, 0.299, 0.058),
      ],
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    for (final image in _images.values) {
      image.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final p in _pages) {
      precacheImage(AssetImage(p.background), context);
      _loadImage(p.background);
      if (p.sideImage != null) {
        precacheImage(AssetImage(p.sideImage!), context);
        _loadImage(p.sideImage!, scanVisible: true);
      }
    }
    precacheImage(const AssetImage(_boxAsset), context);
    for (final p in _pages) {
      for (final st in p.stars) {
        precacheImage(AssetImage(st.asset), context);
      }
    }
  }

  void _loadImage(String asset, {bool scanVisible = false}) {
    if (!_requested.add(asset)) return;

    final stream = AssetImage(asset).resolve(ImageConfiguration.empty);
    late ImageStreamListener listener;
    listener = ImageStreamListener(
          (info, _) async {
        stream.removeListener(listener);
        final img = info.image.clone();
        _images[asset] = img;
        if (scanVisible) {
          final r = await _visibleBounds(img);
          if (r != null) _visible[asset] = r;
        }
        if (mounted) setState(() {});
      },
      onError: (error, _) {
        debugPrint('Onboarding image load error: $error');
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
  }

  /// Finds the rectangle (in image pixels) that holds the non-transparent
  /// pixels of [img]. Done once per image.
  Future<Rect?> _visibleBounds(ui.Image img) async {
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return null;
    final w = img.width;
    final h = img.height;
    var minX = w, minY = h, maxX = -1, maxY = -1;
    const step = 2;
    for (var y = 0; y < h; y += step) {
      for (var x = 0; x < w; x += step) {
        final a = data.getUint8((y * w + x) * 4 + 3);
        if (a > 60) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    if (maxX < 0) return null;
    return Rect.fromLTRB(
      minX.toDouble(),
      minY.toDouble(),
      min(w, maxX + step).toDouble(),
      min(h, maxY + step).toDouble(),
    );
  }

  /// Card keeps the exact Figma proportions and fits the screen.
  _Geo _geo(double w, double h, double inset) {
    final areaH = max(1.0, h - inset);
    double cw = w;
    double ch = cw / _figmaAspect;

    if (ch > areaH) {
      ch = areaH;
      cw = ch * _figmaAspect;
    }

    return _Geo((w - cw) / 2, cw, ch);
  }

  Future<void> _finish() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_onboard', true);
    debugPrint(
      '✅ ONBOARDING COMPLETED, is_onboard = ${prefs.getBool('is_onboard')}',
    );
    if (mounted) {
      Navigator.pushReplacementNamed(context, '/LoginScreen');
    }
  }

  Widget _title(_PageData page, double width) {
    final base = GoogleFonts.outfit(
      fontSize: width * _titleFont,
      height: _titleLineHeight,
      letterSpacing: 0.2,
    );
    return Padding(
      padding: EdgeInsets.only(
        left: width * page.titleLeft,
        right: width * page.titleRight,
      ),
      child: Column(
        children: [
          for (final line in page.title)
            Align(
              alignment: line.align,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: line.align,
                child: Text.rich(
                  TextSpan(
                    children: [
                      for (final seg in line.segs)
                        TextSpan(
                          text: seg.text,
                          style: base.copyWith(
                            fontWeight:
                            seg.bold ? FontWeight.w700 : FontWeight.w300,
                            color: seg.bold ? Colors.white : _dark,
                          ),
                        ),
                    ],
                  ),
                  maxLines: 1,
                  softWrap: false,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _key(_Key key, Offset pos, double bw) {
    final small = bw * 0.125;
    final big = bw * 0.19;
    return Positioned(
      left: pos.dx,
      top: pos.dy,
      width: bw,
      child: Stack(
        children: [
          Image.asset(_boxAsset, width: bw, fit: BoxFit.contain),
          // label sits on the top face of the key; shrinks if it is too long
          Positioned(
            left: bw * 0.19,
            top: bw * 0.19,
            width: bw * 0.62,
            height: bw * 0.5,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    key.line1,
                    maxLines: 1,
                    softWrap: false,
                    style: GoogleFonts.outfit(
                      color: Colors.white,
                      fontSize: small,
                      height: 1.15,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  Text(
                    key.line2,
                    maxLines: 1,
                    softWrap: false,
                    style: GoogleFonts.outfit(
                      color: Colors.white,
                      fontSize: key.bigSecond ? big : small,
                      height: 1.1,
                      fontWeight:
                      key.bigSecond ? FontWeight.w500 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSideImage(_PageData page, _Geo g, double screenW) {
    final box = page.sideBox;
    final asset = page.sideImage;
    if (asset == null || box == null) return const SizedBox.shrink();

    // Small free space beside the card (normal portrait phones): the mockup
    // goes on to the SCREEN edge, no gap. Big free space (landscape, tablet):
    // the mockup stays inside the card, exactly like Figma.
    final extend = g.left <= g.width * 0.08;
    final bleedLeft = extend && box.left <= 0;
    final bleedRight = extend && box.right >= 1;
    final clipRect = extend
        ? Rect.fromLTWH(0, 0, screenW, g.height * 2)
        : Rect.fromLTWH(g.left, 0, g.width, g.height * 2);

    final target = Rect.fromLTRB(
      bleedLeft ? 0 : g.x(box.left),
      g.y(box.top),
      bleedRight ? screenW : g.x(box.right),
      g.y(box.bottom),
    );

    final img = _images[asset];
    final src = _visible[asset];

    // Until the PNG has been scanned, show it plainly (only a split second).
    if (img == null || src == null) {
      return Positioned.fill(
        child: ClipRect(
          clipper: _RectClipper(clipRect),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fromRect(
                rect: target,
                child: Image.asset(
                  asset,
                  fit: BoxFit.contain,
                  alignment: page.sideFromLeft
                      ? Alignment.topLeft
                      : Alignment.topRight,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Visible part of the PNG -> into the Figma box (no distortion).
    final scale = (bleedLeft || bleedRight)
        ? target.width / src.width
        : min(target.width / src.width, target.height / src.height);
    final dw = src.width * scale;
    final dh = src.height * scale;
    final dx = page.sideFromLeft ? target.left : target.right - dw;
    final dest = Rect.fromLTWH(dx, target.top, dw, dh);

    return Positioned.fill(
      child: IgnorePointer(
        child: ClipRect(
          clipper: _RectClipper(clipRect),
          child: CustomPaint(painter: _SidePainter(img, src, dest)),
        ),
      ),
    );
  }

  Widget _page(_PageData page) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final h = c.maxHeight;
        final inset = MediaQuery.of(context).padding.bottom;

        final g = _geo(w, h, inset);
        final uiImage = _images[page.background];
        final cardRect = Rect.fromLTWH(g.left, 0, g.width, g.height);

        final bodyStyle = GoogleFonts.outfit(
          fontSize: g.width * _bodyFont,
          height: _bodyLineHeight,
          fontWeight: FontWeight.w300,
        );

        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            if (g.left > 0.5 && uiImage != null)
              Positioned.fill(
                child: CustomPaint(
                  painter: _EdgeBandsPainter(uiImage, cardRect),
                ),
              ),

            Positioned(
              left: g.left,
              top: 0,
              width: g.width,
              height: g.height,
              child: Image.asset(page.background, fit: BoxFit.fill),
            ),

            // phone mockup: not clipped to the card, so it touches the screen edge
            _buildSideImage(page, g, w),

            Positioned.fill(
              child: ClipRect(
                clipper: _RectClipper(Rect.fromLTWH(g.left, 0, g.width, h)),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (final key in page.keys)
                      _key(
                        key,
                        Offset(g.x(key.left), g.y(key.top)),
                        g.width * 0.25,
                      ),

                    for (final st in page.stars)
                      Positioned(
                        left: g.x(st.left),
                        top: g.y(st.top),
                        width: g.width * st.width,
                        child: Image.asset(st.asset, fit: BoxFit.contain),
                      ),

                    Positioned(
                      top: g.y(page.titleTop),
                      left: g.left,
                      width: g.width,
                      child: _title(page, g.width),
                    ),

                    if (page.subWhite != null)
                      Positioned(
                        top: g.y(page.subTop),
                        left: g.x(0.11),
                        width: g.width * 0.78,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            page.subWhite!,
                            textAlign: TextAlign.center,
                            style: bodyStyle.copyWith(color: _descPink),
                          ),
                        ),
                      ),

                    if (page.bottomText != null)
                      Positioned(
                        top: g.y(page.bottomTop),
                        left: g.x(0.06),
                        width: g.width * 0.88,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            page.bottomText!,
                            textAlign: TextAlign.center,
                            style: bodyStyle.copyWith(color: _descGrey),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _currentPage == _pages.length - 1;

    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth;
            final h = c.maxHeight;
            final inset = MediaQuery.of(context).padding.bottom;
            final g = _geo(w, h, inset);

            final dotH = g.width * 0.039;
            final dotActiveW = g.width * 0.123;
            final dotGap = g.width * 0.0125;
            final sideW = g.width * 0.2;
            final rowH = max(dotH, 40.0);

            return Stack(
              children: [
                Positioned.fill(
                  child: PageView(
                    controller: _controller,
                    onPageChanged: (i) => setState(() => _currentPage = i),
                    children: [for (final p in _pages) _page(p)],
                  ),
                ),

                Positioned(
                  left: g.left,
                  width: g.width,
                  top: g.y(_dotsCenterY) - rowH / 2,
                  height: rowH,
                  child: Row(
                    children: [
                      SizedBox(width: sideW),
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(_pages.length, (i) {
                            final active = _currentPage == i;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 250),
                              margin: EdgeInsets.symmetric(horizontal: dotGap),
                              width: active ? dotActiveW : dotH,
                              height: dotH,
                              decoration: BoxDecoration(
                                color: active ? _red : _lightPink,
                                borderRadius: BorderRadius.circular(50),
                              ),
                            );
                          }),
                        ),
                      ),
                      SizedBox(
                        width: sideW,
                        height: rowH,
                        child: isLast
                            ? Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: g.width * 0.04,
                            ),
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 44,
                                minHeight: 44,
                              ),
                              onPressed: _finish,
                              icon: Icon(
                                Icons.arrow_right_alt,
                                color: _red,
                                size: g.width * 0.105,
                              ),
                            ),
                          ),
                        )
                            : null,
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}