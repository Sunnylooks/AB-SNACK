import 'dart:convert';

import 'package:ab_snack/screens/product_page.dart';
import 'package:ab_snack/services/inventory_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets(
    'barang masuk memperbarui stok dan barang keluar berlebih ditolak',
    (tester) async {
      var stock = 10;
      final api = InventoryApi(
        baseUrl: 'http://example.test',
        client: MockClient((request) async {
          if (request.method == 'GET') {
            return http.Response(
              jsonEncode([
                {
                  'id': 1,
                  'name': 'Keripik',
                  'unit': 'bungkus',
                  'initial_stock': 10,
                  'stock': stock,
                },
              ]),
              200,
            );
          }
          final movement = jsonDecode(request.body) as Map<String, dynamic>;
          expect(request.url.path, '/movements');
          if (movement['kind'] == 'out' && movement['quantity'] > stock) {
            return http.Response(
              jsonEncode({'error': 'Stok tidak cukup.'}),
              400,
            );
          }
          stock += movement['kind'] == 'in'
              ? movement['quantity'] as int
              : -(movement['quantity'] as int);
          return http.Response('{"ok":true}', 200);
        }),
      );
      await tester.pumpWidget(MaterialApp(home: ProductPage(api: api)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Barang masuk'));
      await tester.pumpAndSettle();
      expect(find.text('Stok tersedia: 10 bungkus'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Jumlah masuk'),
        '5',
      );
      await tester.tap(find.text('Simpan transaksi'));
      await tester.pumpAndSettle();
      expect(stock, 15);
      expect(find.text('15'), findsOneWidget);
      await tester.tap(find.text('Barang keluar'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Jumlah keluar'),
        '16',
      );
      await tester.tap(find.text('Simpan transaksi'));
      await tester.pumpAndSettle();
      expect(find.text('Stok tidak cukup.'), findsOneWidget);
      expect(stock, 15);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Jumlah keluar'),
        '4',
      );
      await tester.tap(find.text('Simpan transaksi'));
      await tester.pumpAndSettle();
      expect(stock, 11);
      expect(find.text('11'), findsOneWidget);
    },
  );

  testWidgets('tanpa barang transaksi tidak dapat dicatat', (tester) async {
    final api = InventoryApi(
      baseUrl: 'http://example.test',
      client: MockClient((request) async => http.Response('[]', 200)),
    );
    await tester.pumpWidget(MaterialApp(home: ProductPage(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Barang masuk'));
    await tester.pumpAndSettle();
    expect(
      find.text('Belum ada barang. Tambahkan barang terlebih dahulu.'),
      findsOneWidget,
    );
    expect(find.text('Simpan transaksi'), findsNothing);
  });
}
