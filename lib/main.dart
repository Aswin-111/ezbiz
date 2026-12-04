import 'package:ezbiz/Consts/consts.dart';
import 'package:ezbiz/pages/splash_page.dart';
import 'package:ezbiz/theme/app_theme.dart';
import 'package:ezbiz/ui/design_gallery.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized(); // plugins before the first frame
  // The splash route does the session check (token + company) and decides
  // between sign-in and Home.
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  /// Start somewhere other than the splash (tests).
  final Widget? initialRoute;

  const MyApp({super.key, this.initialRoute});

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(375, 812),
      child: MaterialApp(
        navigatorKey: navigatorKey,
        debugShowCheckedModeBanner: false,
        title: 'EzBiz',
        theme: buildAppTheme(),
        routes: {
          // Debug builds only: every component in every state.
          if (kDebugMode) DesignGalleryPage.routeName: (_) => const DesignGalleryPage(),
        },
        home: initialRoute ?? const SplashPage(),
      ),
    );
  }
}
