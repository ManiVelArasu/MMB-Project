import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/app_update_service.dart';
import 'package:mmb_app/component/bottom_navigation.dart';
import 'package:mmb_app/network/provider/search_provider.dart';
import 'package:mmb_app/theme/app_theme.dart';
import 'package:mmb_app/utils/routes.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'component/app_toast.dart';

import 'core/api/api_endpoints.dart';
import 'core/api/api_handler.dart';
import 'core/api/api_interceptor.dart';
import 'core/api/enums/api_content_type.dart';
import 'core/api/enums/toast_position.dart';
import 'network/provider/bottom_provider.dart';
import 'network/provider/business_provider.dart';
import 'network/provider/custom_theme_provider.dart';
import 'network/provider/common_provider.dart';
import 'network/provider/favorite_provider.dart';
import 'network/provider/plan_provider.dart';

/// Startup-la network/refresh evlo neram wait pannalaam.
/// Athukku mela aana app-a open pannidum (black screen varaadhu).
const Duration _kStartupTimeout = Duration(seconds: 8);

void main() {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      FlutterError.onError = (details) {
        FlutterError.presentError(details);
        debugPrint('❌ FlutterError: ${details.exceptionAsString()}');
      };

      try {
        if (WebViewPlatform.instance == null) {
          WebViewPlatform.instance = AndroidWebViewPlatform();
        }
      } catch (e) {
        debugPrint('❌ WebView init error: $e');
      }

      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: [SystemUiOverlay.top, SystemUiOverlay.bottom],
      );

      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
        ),
      );

      // Startup init fail aanaalum / timeout aanaalum runApp kattaayam call aaganum.
      try {
        await _initApi().timeout(
          _kStartupTimeout,
          onTimeout: () {
            debugPrint('⏱️ Startup init timed out, launching app anyway');
          },
        );
      } catch (e, stackTrace) {
        debugPrint('❌ Startup init error: $e');
        debugPrintStack(stackTrace: stackTrace);
      }

      runApp(const MyApp());
    },
    (error, stackTrace) {
      debugPrint('❌ Uncaught error: $error');
      debugPrintStack(stackTrace: stackTrace);
    },
  );
}

/// ApiHandler init + stored tokens load + token refresh.
/// Refresh ellam TokenRefreshInterceptor.refreshAccessTokenOnAppStart() vazhiya
/// mattum nadakkum, so rendu refresh same time-la poagaadhu.
Future<void> _initApi() async {
  final dioForInterceptor = Dio(BaseOptions(baseUrl: ApiEndpoints.baseUrl));
  final tokenInterceptor = TokenRefreshInterceptor(dioForInterceptor);

  ApiHandler.init(
    baseUrl: ApiEndpoints.baseUrl,
    defaultContentType: ApiContentType.json,
    connectTimeoutMs: 30000,
    receiveTimeoutMs: 30000,
    rethrowExceptions: false,
    showToastOnError: true,
    defaultToastPosition: ApiToastPosition.bottom,
    interceptor: tokenInterceptor,
    // Request munnaadi token expire aagirundha ApiHandler idhai call pannum
    tokenRefresher: () async {
      await tokenInterceptor.refreshAccessTokenOnAppStart();
    },
  );

  final prefs = await SharedPreferences.getInstance();

  // Login 'access_token' nu save pannudhu, main 'auth_token' nu padikkudhu.
  final accessToken =
      prefs.getString('auth_token') ?? prefs.getString('access_token');
  final refreshToken = prefs.getString('refresh_token');

  debugPrint('🔐 Stored access token: ${accessToken != null}');
  debugPrint('🔄 Stored refresh token: ${refreshToken != null}');

  if (accessToken != null && accessToken.isNotEmpty) {
    await ApiHandler.instance.setTokens(
      token: accessToken,
      refreshToken: refreshToken,
    );
  } else {
    debugPrint('✅ No stored session');
    return;
  }

  // Refresh token illana (first install / logout) -> direct-a app open.
  if (refreshToken == null || refreshToken.isEmpty) return;

  // Same refresh path. Startup timeout aanalum background la mudiyum,
  // appo API call vandha adhe in-flight refresh ah wait pannum.
  await tokenInterceptor.refreshAccessTokenOnAppStart();
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  final RouteGenerator _routeGenerator = RouteGenerator();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => AppUpdateService.check(),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) AppUpdateService.check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(360, 690),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) {
        return MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => BottomNavProvider()),
            ChangeNotifierProvider(create: (_) => CustomThemeProvider()),
            ChangeNotifierProvider(create: (_) => BusinessProvider()),
            ChangeNotifierProvider(create: (_) => PlanProvider()),
            ChangeNotifierProvider(create: (_) => SearchProvider()),
            ChangeNotifierProvider(create: (_) => FavoriteProvider()),
            ChangeNotifierProvider<CommonProvider>(
              create: (_) => CommonProvider.instance,
            ),
          ],
          child: Consumer<CustomThemeProvider>(
            builder: (context, themeProvider, child) {
              return MaterialApp(
                navigatorKey: AppToast.navigatorKey,
                navigatorObservers: [routeObserver],
                debugShowCheckedModeBanner: false,
                title: 'MMB',
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: themeProvider.themeMode,
                onGenerateRoute: _routeGenerator.generateRoute,
                initialRoute: "/SplashScreen",
              );
            },
          ),
        );
      },
    );
  }
}
