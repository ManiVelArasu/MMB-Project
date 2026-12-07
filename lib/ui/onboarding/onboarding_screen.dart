import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Onboarding - 3 pages, same look as the Figma frames.
///
/// pubspec.yaml needs:  google_fonts: ^6.2.1
///
/// Assets (assets/images/):
///   onBoarding1, onBoadring2 (sic), onBoarding3 .png   full-page red background of each page
///   onBoardingImage1.png     page 1 phone mockup (comes in from the right)
///   onBoardingImage2.png     page 2 phone mockup (comes in from the left)
///   box.png                  red key used 5x on page 3 (label drawn on top)
///   onBoardingStar1/2/3.png  page 3 stars (1 = yellow, 2 = big, 3 = small)
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _Seg {
  const _Seg(this.text, {this.bold = false});
  final String text;

  /// true = white + bold word, false = dark + light word.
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

  /// Two label lines; [bigSecond] draws the 2nd line larger (Figma style).
  final String line1;
  final String line2;

  /// Position as a fraction of the page width / height.
  final double left;
  final double top;
  final bool bigSecond;
}

class _Star {
  const _Star(this.asset, this.left, this.top, this.width);
  final String asset;

  /// Fractions of the page width / height.
  final double left;
  final double top;
  final double width;
}

class _PageData {
  const _PageData({
    required this.title,
    required this.background,
    this.sideImage,
    this.sideFromLeft = false,
    this.sideWidth = 0.95,
    this.sideBottom = 0.0,
    this.sideOffset = 0.0,
    this.titleLeft = 0.19,
    this.titleRight = 0.14,
    this.subWhite,
    this.bottomText,
    this.keys = const [],
    this.stars = const [],
  });

  final List<_Line> title;
  final String background;
  final String? sideImage;
  final bool sideFromLeft;

  /// Width of the side image (fraction of page width).
  final double sideWidth;

  /// Gap between the side image and the bottom edge (fraction of page height).
  final double sideBottom;

  /// Distance from the screen edge it comes from (fraction of page width,
  /// negative = bleeds out of the screen).
  final double sideOffset;

  /// Headline left / right padding (fraction of page width).
  final double titleLeft;
  final double titleRight;

  /// White text directly under the headline (page 2).
  final String? subWhite;

  /// Dark text at the bottom (pages 1 and 3).
  final String? bottomText;

  /// Page 3 keys.
  final List<_Key> keys;

  /// Page 3 stars (above the arrow).
  final List<_Star> stars;
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const Color _red = Color(0xFFEC1F24);
  static const Color _lightPink = Color(0xFFFBD9DA);
  static const Color _dark = Color(0xFF1B1B1B);
  static const Color _descGrey = Color(0xFF525252); // pages 1 and 3 text
  // dots row: bottom padding + row height (text is placed above this)
  static const double _dotsBottomPad = 10;
  static const double _dotsRowHeight = 40;
  static const double _dotsAreaHeight = _dotsBottomPad + _dotsRowHeight;
  static const Color _descPink = Color(0xFFFFE4E5); // page 2 text
  static const String _boxAsset = 'assets/images/box.png';

  final PageController _controller = PageController();
  int _currentPage = 0;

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
      sideWidth: 0.92,
      sideOffset: -0.02,
      sideBottom: 0.03,
      titleLeft: 0.19,
      titleRight: 0.14,
      // manual line breaks, same as Figma
      bottomText:
          'Offers, festivals,\n'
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
      sideWidth: 0.92,
      sideOffset: 0.01,
      sideBottom: 0.07,
      titleLeft: 0.21,
      titleRight: 0.21,
      subWhite:
          'Set up your business\n'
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
      bottomText:
          'Offers, festivals, new\n'
          'arrivals and more.\n'
          'Choose a design made\n'
          'for your kind of business\n'
          'and share it.',
      keys: [
        _Key('REMOVE', 'BG', 0.67, 0.352, bigSecond: true),
        _Key('GENERATE', 'IMAGE', 0.67, 0.47, bigSecond: true),
        _Key('MAGIC', 'BG', 0.07, 0.588, bigSecond: true),
        _Key('POST', 'CAPTION', 0.37, 0.588),
        _Key('GENERATE', 'CONTENT', 0.67, 0.588),
      ],
      // If a star lands in the wrong place, just swap the asset names.
      stars: [
        _Star('assets/images/onBoardingStar1.png', 0.164, 0.228, 0.11),
        _Star('assets/images/onBoardingStar2.png', 0.293, 0.226, 0.154),
        _Star('assets/images/onBoardingStar3.png', 0.125, 0.30, 0.054),
      ],
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Decode every picture once, so swiping never shows an empty page.
    for (final p in _pages) {
      precacheImage(AssetImage(p.background), context);
      if (p.sideImage != null) precacheImage(AssetImage(p.sideImage!), context);
    }
    precacheImage(const AssetImage(_boxAsset), context);
    for (final p in _pages) {
      for (final st in p.stars) {
        precacheImage(AssetImage(st.asset), context);
      }
    }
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
    // Same proportions as the Figma frame (font scales with screen width).
    final base = GoogleFonts.outfit(
      fontSize: width * 0.068,
      height: 1.22,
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
              // a headline line must never wrap ("TEMPLATE POST IN A")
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
                            fontWeight: seg.bold
                                ? FontWeight.w700
                                : FontWeight.w300,
                            color: seg.bold ? _descPink : _dark,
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

  Widget _key(_Key k, double w, double h) {
    final bw = w * 0.25;
    final small = bw * 0.125;
    final big = bw * 0.19;
    return Positioned(
      left: w * k.left,
      top: h * k.top,
      width: bw,
      child: Stack(
        children: [
          Image.asset(_boxAsset, width: bw, fit: BoxFit.contain),
          // label sits inside the top face of the key
          Positioned(
            left: bw * 0.19,
            top: bw * 0.2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  k.line1,
                  style: GoogleFonts.outfit(
                    color: Colors.white,
                    fontSize: small,
                    height: 1.15,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                Text(
                  k.line2,
                  style: GoogleFonts.outfit(
                    color: Colors.white,
                    fontSize: k.bigSecond ? big : small,
                    height: 1.1,
                    fontWeight: k.bigSecond ? FontWeight.w500 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _page(_PageData page) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final h = c.maxHeight;
        // height of the system navigation bar (dots are drawn above it)
        final inset = MediaQuery.of(context).padding.bottom;
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            // red background of this page
            Positioned.fill(
              child: Image.asset(page.background, fit: BoxFit.cover),
            ),

            // phone mockup coming in from the side
            if (page.sideImage != null)
              Positioned(
                // stuck to the bottom edge of the screen (no gap)
                bottom: h * page.sideBottom,
                left: page.sideFromLeft ? w * page.sideOffset : null,
                right: page.sideFromLeft ? null : w * page.sideOffset,
                width: w * page.sideWidth,
                child: Image.asset(
                  page.sideImage!,
                  fit: BoxFit.contain,
                  alignment: Alignment.bottomCenter,
                ),
              ),

            // page 3 keys
            for (final k in page.keys) _key(k, w, h),

            // page 3 stars
            for (final st in page.stars)
              Positioned(
                left: w * st.left,
                top: h * st.top,
                width: w * st.width,
                child: Image.asset(st.asset, fit: BoxFit.contain),
              ),

            // headline
            Positioned(
              top: h * 0.11,
              left: 0,
              right: 0,
              child: _title(page, w),
            ),

            // white description under the headline (page 2)
            if (page.subWhite != null)
              Positioned(
                top: h * 0.24,
                left: w * 0.12,
                right: w * 0.12,
                child: Text(
                  page.subWhite!,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                    color: _descPink,
                    fontSize: w * 0.06,
                    height: 1.2,
                    fontWeight: FontWeight.w300,
                  ),
                ),
              ),

            // dark description at the bottom (pages 1 and 3)
            // anchored just above the dots row, so it sits as low as
            // possible and never touches the dots on any phone
            if (page.bottomText != null)
              Positioned(
                bottom: inset + _dotsAreaHeight - 8,
                left: w * 0.06,
                right: w * 0.06,
                child: Text(
                  page.bottomText!,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                    color: _descGrey,
                    fontSize: w * 0.06,
                    height: 1.2,
                    fontWeight: FontWeight.w300,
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
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // pages fill the whole screen (images reach the bottom edge)
          Positioned.fill(
            child: PageView(
              controller: _controller,
              onPageChanged: (i) => setState(() => _currentPage = i),
              children: [for (final p in _pages) _page(p)],
            ),
          ),
          // indicators + arrow on top of the page
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: _dotsBottomPad),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const SizedBox(width: 56),
                    Row(
                      children: List.generate(_pages.length, (i) {
                        final active = _currentPage == i;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: active ? 36 : 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: active ? _red : _lightPink,
                            borderRadius: BorderRadius.circular(50),
                          ),
                        );
                      }),
                    ),
                    // fixed height so the row is the same height on every page
                    // (otherwise the dots jump up on the last page)
                    SizedBox(
                      width: 56,
                      height: _dotsRowHeight,
                      child: isLast
                          ? IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: _finish,
                              icon: const Icon(
                                Icons.arrow_right_alt, // long thin arrow
                                color: _red,
                                size: 40,
                              ),
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
