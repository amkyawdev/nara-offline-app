import 'package:material_ui/material_ui.dart';

import '../features/auth/auth_gate.dart';
import 'theme.dart';

class NaraApp extends StatelessWidget {
  const NaraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'နာရာ စကားပြော',
      debugShowCheckedModeBanner: false,
      theme: buildNaraTheme(),
      home: const AuthGate(),
    );
  }
}
