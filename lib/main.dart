import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'pages/consent.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const OddCamApp());
}

class OddCamApp extends StatelessWidget {
  const OddCamApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'OddCam',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xffceff59),
        brightness: Brightness.dark,
      ),
      useMaterial3: true,
    ),
    home: const ConsentGate(),
  );
}
