import 'package:flutter/material.dart';

import 'screens/login_page.dart';
import 'services/inventory_api.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AbSnackApp());
}

class AbSnackApp extends StatelessWidget {
  const AbSnackApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'AB SNACK',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xffa51f27)),
      scaffoldBackgroundColor: const Color(0xfff9f8f4),
    ),
    home: LoginGate(api: InventoryApi()),
  );
}
