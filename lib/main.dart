import 'package:flutter/material.dart';

void main() => runApp(const AbSnackApp());

class AbSnackApp extends StatelessWidget {
  const AbSnackApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AB SNACK',
      home: Scaffold(
        appBar: AppBar(title: const Text('AB SNACK')),
        body: const Center(child: Text('Aplikasi pencatatan stok')),
      ),
    );
  }
}
