import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/ui/screens/widget/landscape_widget.dart';

import 'package:mmb_app/utils/theme/app.colors.dart';

import '../network/provider/bottom_provider.dart';
import 'package:provider/provider.dart';
import '../network/provider/custom_screen_provider.dart';
import '../network/provider/custom_theme_provider.dart';
import '../network/provider/home_screen_provider.dart';
import '../network/provider/profile_screen_provider.dart';
import '../network/provider/theme_screen_provider.dart';
import '../ui/screens/custom_screen.dart';
import '../ui/screens/home_screen.dart';
import '../ui/screens/nearme_screen.dart';
import '../ui/screens/profile_screen.dart';
import '../ui/screens/theme_screen.dart';

/// Add this to MaterialApp.navigatorObservers.
final RouteObserver<PageRoute<dynamic>> routeObserver =
RouteObserver<PageRoute<dynamic>>();

class CustomBottomNavScreen extends StatelessWidget {
  const CustomBottomNavScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => BottomNavProvider()),
        ChangeNotifierProvider(create: (_) => HomeScreenProvider()),
        ChangeNotifierProvider(
          create: (_) => ThemesScreenProvider()..fetchPlans(),
        ),
        ChangeNotifierProvider(
          create: (_) => CustomScreenProvider()..fetchPlans(),
        ),
        ChangeNotifierProvider(create: (_) => ProfileScreenProvider()),
      ],
      // Landscape: .w / .h / .sp use one scale for the nav bar AND every tab.
      // (Not needed if LandscapeScale is already used in MaterialApp.builder.)
      child: const LandscapeScale(child: CustomBottomNavView()),
    );
  }
}

class CustomBottomNavView extends StatefulWidget {
  const CustomBottomNavView({super.key});

  @override
  State<CustomBottomNavView> createState() => _CustomBottomNavViewState();
}

class _CustomBottomNavViewState extends State<CustomBottomNavView> {
  /// Tabs the user has opened. A tab is built (and calls its APIs) only after
  /// the first visit, then it stays alive.
  final Set<int> _visited = {};

  /// false while the user is scrolling down the page.
  bool _barVisible = true;
  int? _lastIndex;

  static const Duration _barDuration = Duration(milliseconds: 220);

  bool _onUserScroll(UserScrollNotification notification) {
    // Horizontal lists and sliders must not move the bar.
    if (notification.metrics.axis != Axis.vertical) return false;

    bool? visible;
    if (notification.direction == ScrollDirection.reverse) visible = false;
    if (notification.direction == ScrollDirection.forward) visible = true;

    if (visible != null && visible != _barVisible) {
      setState(() => _barVisible = visible!);
    }
    return false;
  }

  final List<Widget> _screens = const [
    Center(child: CustomCreateScreen()),
    Center(child: ThemesScreen()),
    Center(child: HomeScreen()),
    Center(child: NearMeScreen()),
    Center(child: ProfileScreen()),
  ];

  @override
  Widget build(BuildContext context) {
    final bool isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    final bool isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;

    // Landscape has little height, so the bar and the centre button are
    // smaller there.
    final double barHeight = isLandscape ? 56 : 65.h;
    final double fabSize = isLandscape ? 60 : 72.h;
    final double notchGap = isLandscape ? 64 : 48.w;

    // Height of the phone's own back / home buttons. The page must never go
    // behind them, also when our bar is hidden.
    final double systemBottom = MediaQuery.viewPaddingOf(context).bottom;
    final bool isDark = context.watch<CustomThemeProvider>().isDarkMode;

    return Consumer<BottomNavProvider>(
      builder: (context, navProvider, child) {
        _visited.add(navProvider.selectedIndex);

        // A newly opened tab always starts with the bar on screen.
        if (_lastIndex != navProvider.selectedIndex) {
          _lastIndex = navProvider.selectedIndex;
          _barVisible = true;
        }

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;

            if (navProvider.selectedIndex != 2) {
              navProvider.updateIndex(2); // go to Home tab
            } else {
              SystemNavigator.pop(); // close app from Home
            }
          },
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            backgroundColor: Colors.white,
            body: NotificationListener<UserScrollNotification>(
              onNotification: _onUserScroll,
              child: IndexedStack(
                index: navProvider.selectedIndex,
                // Opened tabs stay in the tree, so only the visible tab may take
                // part in Hero animations (otherwise equal tags clash).
                children: [
                  for (var i = 0; i < _screens.length; i++)
                    HeroMode(
                      enabled: i == navProvider.selectedIndex,
                      child: _visited.contains(i)
                          ? _screens[i]
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
            floatingActionButtonLocation:
            FloatingActionButtonLocation.centerDocked,
            floatingActionButton: isKeyboardOpen
                ? null
                : AnimatedSlide(
              duration: _barDuration,
              curve: Curves.easeOut,
              // moves below the screen together with the bar
              offset: _barVisible ? Offset.zero : const Offset(0, 2),
              child: RunningRing(
                active: navProvider.selectedIndex == 2,
                size: fabSize,
                ringWidth: isLandscape ? 3 : 4.w,
                child: FloatingActionButton(
                  onPressed: () {
                    navProvider.updateIndex(2);
                  },
                  backgroundColor: const Color(0xFFE53935),
                  elevation: 4,
                  shape: const CircleBorder(),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Image.asset(
                        "assets/images/my_pagelogo.png",
                        height: isLandscape ? 16 : 20.h,
                        width: isLandscape ? 16 : 20.w,
                        color: Colors.white,
                        errorBuilder: (context, error, stackTrace) => Icon(
                          Icons.grid_view_rounded,
                          color: Colors.white,
                          size: isLandscape ? 16 : 20.sp,
                        ),
                      ),
                      SizedBox(height: isLandscape ? 1 : 2.h),
                      AppText(
                        "MY\nPAGE",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: isLandscape ? 8 : 9.sp,
                          fontWeight: FontWeight.w900,
                          height: 0.9,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            bottomNavigationBar: isKeyboardOpen
                ? const SizedBox.shrink()
                : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRect(
                  child: AnimatedAlign(
                    duration: _barDuration,
                    curve: Curves.easeOut,
                    alignment: Alignment.topCenter,
                    // 0 = hidden, the page gets the free space
                    heightFactor: _barVisible ? 1 : 0,
                    child: BottomAppBar(
                      color: const Color(0xFF1E2B58),
                      shape: const CircularNotchedRectangle(),
                      notchMargin: isLandscape ? 5 : 6.r,
                      padding: EdgeInsets.zero,
                      child: SafeArea(
                        // keeps the items away from a camera cutout / rounded
                        // corners on the left and right in landscape
                        top: false,
                        bottom: false,
                        child: SizedBox(
                          height: barHeight,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _buildNavItem(
                                context: context,
                                imagePath: "assets/images/edit.png",
                                label: "CUSTOM",
                                index: 0,
                                isLandscape: isLandscape,
                              ),
                              _buildNavItem(
                                context: context,
                                imagePath: "assets/images/themes.png",
                                label: "B-SERIES",
                                index: 1,
                                isLandscape: isLandscape,
                              ),
                              SizedBox(width: notchGap),
                              _buildNavItem(
                                context: context,
                                imagePath: "assets/images/nearme.png",
                                label: "NEAR ME",
                                index: 3,
                                isLandscape: isLandscape,
                              ),
                              _buildNavItem(
                                context: context,
                                imagePath: "assets/images/you.png",
                                label: "YOU",
                                index: 4,
                                isLandscape: isLandscape,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Only when the bar is hidden: keeps the page above the phone's
                // system buttons. When visible, BottomAppBar handles that itself.
                AnimatedContainer(
                  duration: _barDuration,
                  height: _barVisible ? 0 : systemBottom,
                  color: isDark ? const Color(0xFF121212) : Colors.white,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildNavItem({
    required BuildContext context,
    required String imagePath,
    required String label,
    required int index,
    required bool isLandscape,
  }) {
    final navProvider = Provider.of<BottomNavProvider>(context, listen: false);
    final selectedIndex = Provider.of<BottomNavProvider>(context).selectedIndex;
    bool isSelected = selectedIndex == index;

    final double iconBox = isLandscape ? 18 : 20.h;

    return InkWell(
      onTap: () {
        navProvider.updateIndex(index);
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: EdgeInsets.all(isLandscape ? 5 : 6.r),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(isLandscape ? 8 : 10.r),
            ),
            child: Image.asset(
              imagePath,
              height: iconBox,
              width: isLandscape ? 18 : 20.w,
              fit: BoxFit.contain,
              color: isSelected ? AppColors.appRed : Colors.white,
              errorBuilder: (context, error, stackTrace) => Icon(
                Icons.grid_view_rounded,
                size: isLandscape ? 18 : 20.sp,
                color: isSelected ? const Color(0xFF4ED8F2) : Colors.white,
              ),
            ),
          ),
          SizedBox(height: isLandscape ? 2 : 4.h),
          AppText(
            label,
            style: TextStyle(
              fontSize: isLandscape ? 9 : 10.sp,
              fontWeight: FontWeight.w600,
              color: isSelected ? AppColors.appRed : Colors.white,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// Circle button with a ring that runs one round when [active] turns true.
class RunningRing extends StatefulWidget {
  const RunningRing({
    super.key,
    required this.active,
    required this.size,
    required this.ringWidth,
    required this.child,
  });

  final bool active;
  final double size;
  final double ringWidth;
  final Widget child;

  @override
  State<RunningRing> createState() => _RunningRingState();
}

class _RunningRingState extends State<RunningRing>
    with SingleTickerProviderStateMixin, RouteAware {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500), // speed
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _controller.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute) routeObserver.subscribe(this, route);
  }

  /// Called when the screen above is closed and this one is visible again.
  @override
  void didPopNext() {
    if (widget.active) _controller.forward(from: 0);
  }

  @override
  void didUpdateWidget(RunningRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active == oldWidget.active) return;
    widget.active ? _controller.forward(from: 0) : _controller.reset();
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: widget.size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // pink base ring
          const DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFFFFECEE),
            ),
          ),
          // red ring, visible only during the one round
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) => Visibility(
              visible: _controller.isAnimating,
              child: RotationTransition(turns: _controller, child: child),
            ),
            child: const DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: SweepGradient(
                  colors: [Color(0x00E53935), Color(0xFFE53935)],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(widget.ringWidth),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}