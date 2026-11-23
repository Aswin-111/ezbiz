import 'package:ezbiz/Consts/consts.dart';
import 'package:ezbiz/pages/login.dart';
import 'package:ezbiz/pages/welcome.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';


void main() async {
  WidgetsFlutterBinding.ensureInitialized(); // Ensure plugins are initialized

  // Check for existing comp_code
  SharedPreferences prefs = await SharedPreferences.getInstance();
  String? compCode = prefs.getString('comp_code');
  String? token = prefs.getString('auth_token');

  // Both a session token and a company are needed to skip login.
  Widget initialRoute = (compCode != null &&
          compCode.isNotEmpty &&
          token != null &&
          token.isNotEmpty)
      ? WelcomePage()
      : SignUpScreen(); // Use your Login screen's class name

  runApp(MyApp(initialRoute: initialRoute));
}

class MyApp extends StatelessWidget {
  final Widget initialRoute;

  const MyApp({Key? key, required this.initialRoute}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
        designSize: Size(375, 812),
        child: MaterialApp(
            navigatorKey: navigatorKey,
            debugShowCheckedModeBanner: false,
            title: 'Sign Up',
            theme: ThemeData(
              fontFamily: 'Poppins',
              primarySwatch: Colors.blue,
            ),
            home: initialRoute));
  }
}
