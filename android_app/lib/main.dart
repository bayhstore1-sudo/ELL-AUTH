import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/splash_screen.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: EllColors.bg,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const EllAuthApp());
}

class EllAuthApp extends StatelessWidget {
  const EllAuthApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ELL AUTH',
      debugShowCheckedModeBanner: false,
      theme: buildEllTheme(),
      home: const SplashScreen(),
    );
  }
}
