import 'dart:convert';

import 'package:ab_snack/screens/stock_app_home.dart';
import 'package:ab_snack/services/inventory_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets(
    'peringatan membuka barang habis dan tepat di batas, lalu filter kategori',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = InventoryApi(
        client: MockClient((request) async {
          if (request.url.path != '/products') return http.Response('[]', 200);
          return http.Response(
            jsonEncode([
              for (final (i, name, category, stock, minimum) in [
                (1, 'Koro', 'Kacang', 5, 5),
                (2, 'Nastar', 'Kue', 0, 0),
                (3, 'Mede', 'Kacang', 6, 5),
              ])
                {
                  'id': i,
                  'name': name,
                  'category': category,
                  'unit': 'pcs',
                  'initial_stock': stock,
                  'stock': stock,
                  'min_stock': minimum,
                },
            ]),
            200,
          );
        }),
      );
      await tester.pumpWidget(MaterialApp(home: StockAppHome(api: api)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2 barang perlu diisi ulang'));
      await tester.pumpAndSettle();
      expect(find.text('Koro'), findsOneWidget);
      expect(find.textContaining('Habis'), findsOneWidget);
      expect(find.text('Mede'), findsNothing);
      await tester.ensureVisible(find.text('Kacang'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kacang'));
      await tester.pumpAndSettle();
      expect(find.text('Nastar'), findsNothing);
      await tester.ensureVisible(find.text('Perlu diisi ulang'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perlu diisi ulang'));
      await tester.pumpAndSettle();
      expect(find.text('Mede'), findsOneWidget);
    },
  );

  testWidgets(
    'beranda dan riwayat menampilkan data, filter dan perubahan transaksi',
    (tester) async {
      final today = DateTime.now().toIso8601String().substring(0, 10);
      final movements = <Map<String, dynamic>>[
        {
          'id': 1,
          'product_id': 1,
          'kind': 'in',
          'quantity': 5,
          'date': today,
          'note': 'Pemasok',
          'name': 'Keripik',
          'unit': 'pcs',
          'reason': 'purchase',
          'unit_price': 3000,
          'total': 15000,
          'costed': true,
        },
        {
          'id': 2,
          'product_id': 1,
          'kind': 'out',
          'quantity': 2,
          'date': today,
          'note': '',
          'name': 'Keripik',
          'unit': 'pcs',
          'reason': 'sale',
          'unit_price': 5000,
          'total': 10000,
          'hpp': 6000,
          'profit': 4000,
          'costed': true,
        },
      ];
      final api = InventoryApi(
        baseUrl: 'http://example.test',
        client: MockClient((request) async {
          if (request.url.path == '/products') {
            return http.Response(
              jsonEncode([
                {
                  'id': 1,
                  'name': 'Keripik',
                  'unit': 'pcs',
                  'initial_stock': 10,
                  'stock': 13,
                  'cost_initialized': true,
                  'average_cost': 3000,
                },
              ]),
              200,
            );
          }
          if (request.method == 'GET') {
            return http.Response(jsonEncode(movements), 200);
          }
          if (request.method == 'PUT') {
            movements[0].addAll(
              jsonDecode(request.body) as Map<String, dynamic>,
            );
            return http.Response('{"ok":true}', 200);
          }
          if (request.method == 'DELETE') {
            movements.removeWhere(
              (item) => request.url.path.endsWith('/${item['id']}'),
            );
            return http.Response('{"ok":true}', 200);
          }
          return http.Response('{}', 400);
        }),
      );
      await tester.pumpWidget(MaterialApp(home: StockAppHome(api: api)));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('Masuk hari ini')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('Keluar hari ini')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();
      expect(find.text('Keripik'), findsNWidgets(2));
      await tester.tap(find.text('Masuk'));
      await tester.pumpAndSettle();
      expect(find.text('Keripik'), findsOneWidget);
      await tester.tap(find.text('Keripik'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ubah transaksi'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Jumlah masuk'),
        '7',
      );
      await tester.ensureVisible(find.text('Simpan transaksi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan transaksi'));
      await tester.pumpAndSettle();
      expect(movements[0]['quantity'], 7);
      await tester.tap(find.text('Keripik').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus transaksi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();
      expect(movements.length, 1);
    },
  );
}
