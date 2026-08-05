import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_controller.dart';
import 'ui/boardroom_theme.dart';
import 'ui/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: BoardroomColors.background,
    ),
  );
  final controller = AppController();
  await controller.initialize();
  runApp(AiBoardroomApp(controller: controller));
}

class AiBoardroomApp extends StatelessWidget {
  const AiBoardroomApp({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Boardroom',
      debugShowCheckedModeBanner: false,
      theme: buildBoardroomTheme(),
      home: HomeScreen(controller: controller),
    );
  }
}
