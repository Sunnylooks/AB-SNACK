import 'dart:convert';

import 'package:ab_snack/screens/product_page.dart';
import 'package:ab_snack/services/inventory_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('pengguna menambah barang setelah validasi', (tester) async {
    final records = <Map<String, dynamic>>[];
    final api = InventoryApi(
      baseUrl: 'http://example.test',
      client: MockClient((request) async {
        if (request.method == 'POST') {
          records.add({
            ...jsonDecode(request.body) as Map<String, dynamic>,
            'id': 1,
            'stock': 3,
          });
          return http.Response('{"ok":true}', 200);
        }
        return http.Response(jsonEncode(records), 200);
      }),
    );
    await tester.pumpWidget(MaterialApp(home: ProductPage(api: api)));
    await tester.pumpAndSettle();
    expect(
      find.text('Belum ada barang. Tambahkan barang pertama.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Tambah barang'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Simpan barang'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan barang'));
    await tester.pumpAndSettle();
    expect(find.text('Nama barang wajib diisi.'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama barang'),
      'Keripik',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Satuan'),
      'bungkus',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Stok awal'),
      '3',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Modal awal per satuan (Rp)'),
      '3000',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kategori (opsional)'),
      'Kerupuk',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Stok minimum'),
      '3',
    );
    await tester.ensureVisible(find.text('Simpan barang'));
    await tester.tap(find.text('Simpan barang'));
    await tester.pumpAndSettle();
    expect(find.text('Keripik'), findsOneWidget);
    expect(records.single['initial_stock'], 3);
    expect(records.single['category'], 'Kerupuk');
    expect(records.single['min_stock'], 3);
    expect(find.textContaining('Menipis'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Cari nama barang'),
      'tidak ada',
    );
    await tester.pump();
    expect(find.text('Barang tidak ditemukan.'), findsOneWidget);
  });
}
