import 'package:flutter/material.dart';

import 'screens/stock_app_home.dart';
import 'services/inventory_api.dart';

void main() => runApp(const AbSnackApp());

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
    home: StockAppHome(api: InventoryApi()),
  );
}
