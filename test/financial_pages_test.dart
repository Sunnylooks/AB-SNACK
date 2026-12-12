import 'dart:convert';

import 'package:ab_snack/models/inventory.dart';
import 'package:ab_snack/screens/initial_cost_page.dart';
import 'package:ab_snack/screens/summary_page.dart';
import 'package:ab_snack/services/inventory_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('ringkasan menunjukkan penjualan, HPP, laba dan transaksi lama', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = InventoryApi(
      baseUrl: 'http://test',
      client: MockClient((request) async {
        expect(request.url.path, '/summary');
        expect(request.url.queryParameters.keys, containsAll(['start', 'end']));
        return http.Response(
          jsonEncode({
            'sales': 50000,
            'hpp': 35000,
            'profit': 15000,
            'purchases': 45000,
            'unpriced_count': 1,
          }),
          200,
        );
      }),
    );
    await tester.pumpWidget(MaterialApp(home: SummaryPage(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Rp50.000'), findsOneWidget);
    expect(find.text('Rp35.000'), findsOneWidget);
    expect(find.text('Rp15.000'), findsOneWidget);
    expect(find.textContaining('1 transaksi lama'), findsOneWidget);
  });

  testWidgets(
    'modal awal memerlukan konfirmasi dan mengirim stok yang terlihat',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Map<String, dynamic>? submitted;
      final api = InventoryApi(
        baseUrl: 'http://test',
        client: MockClient((request) async {
          expect(request.url.path, '/products/1/initial-cost');
          submitted = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response('{"ok":true}', 200);
        }),
      );
      final product = Product(
        id: 1,
        name: 'Keripik',
        unit: 'pcs',
        initialStock: 20,
        stock: 20,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: InitialCostPage(api: api, product: product),
        ),
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Modal per satuan (Rp)'),
        '3000',
      );
      await tester.tap(find.text('Simpan modal awal'));
      await tester.pumpAndSettle();
      expect(submitted, isNull);
      await tester.tap(find.text('Tetapkan'));
      await tester.pumpAndSettle();
      expect(submitted, {'unit_cost': 3000, 'expected_stock': 20});
    },
  );
}
