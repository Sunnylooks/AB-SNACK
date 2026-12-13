import 'dart:convert';

import 'package:ab_snack/screens/delivery_address.dart';
import 'package:ab_snack/screens/operation_page.dart';
import 'package:ab_snack/screens/weight_field.dart';
import 'package:ab_snack/services/inventory_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets(
    'pencarian menunggu jeda dan alamat manual tetap valid saat layanan gagal',
    (tester) async {
      final form = GlobalKey<FormState>();
      var address = '';
      final queries = <String?>[];
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Form(
                  key: form,
                  child: DeliveryAddress('', null, (value, point) {
                    address = value;
                    expect(point, isNull);
                  }),
                ),
              ),
            ),
          );
          await tester.enterText(find.byType(TextFormField), 'Taman');
          await tester.pump(const Duration(milliseconds: 300));
          await tester.enterText(find.byType(TextFormField), 'Taman Cibodas');
          await tester.pump(const Duration(milliseconds: 700));
          await tester.pump();
          expect(queries, ['Taman Cibodas']);
          expect(find.textContaining('tanpa pin'), findsOneWidget);
          expect(address, 'Taman Cibodas');
          expect(form.currentState!.validate(), isTrue);
        },
        () => MockClient((req) async {
          queries.add(req.url.queryParameters['q']);
          return http.Response('', 503);
        }),
      );
    },
  );

  testWidgets('kasir memuat stok terbaru dan memakai kembali varian bahan', (
    tester,
  ) async {
    final items = [
      {
        'id': 1,
        'name': 'Koro',
        'is_raw': true,
        'unit': 'g',
        'stock': 1000,
        'initial_stock': 1000,
        'cost_initialized': true,
      },
    ];
    final api = InventoryApi(
      client: MockClient((req) async {
        if (req.url.path == '/documents') {
          return http.Response(
            '[{"kind":"pack","items":[{"product_id":1,"name":"Koro kecil"}]}]',
            200,
          );
        }
        return http.Response(jsonEncode(items), 200);
      }),
    );
    Future<void> tap(String label) async {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(MaterialApp(home: OperationPage(api, 'pos')));
    await tester.pumpAndSettle();
    await tap('Pilih barang');
    expect(find.text('Kemas bahan baku dulu'), findsOneWidget);
    await tap('Tutup');
    items.add({
      'id': 2,
      'name': 'Koro kecil',
      'unit': 'bungkus',
      'weight_g': 100,
      'sell_price': 5000,
      'stock': 5,
      'initial_stock': 0,
      'cost_initialized': true,
    });
    await tap('Pilih barang');
    await tap('Koro kecil');
    items.last['stock'] = 4;
    await tap('Pilih barang');
    await tap('Koro kecil');
    expect(find.text('Koro kecil'), findsOneWidget);
    expect(find.text('Tersedia 4 bungkus · 100 g/bungkus'), findsOneWidget);
    expect(find.text('Total Rp10.000'), findsOneWidget);
    await tap('Pilih barang');
    await tap('Kemas bahan baku dulu');
    await tap('Pilih bahan');
    await tap('Koro');
    await tap('Varian baru');
    await tap('Koro kecil · 100 g');
    expect(find.text('5000'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Jumlah bungkus'),
      '3',
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Sisa bahan 700 g'), findsOneWidget);
  });

  test('berat presisi hingga satu gram', () {
    expect(parseGrams('1,5', kg: true), 1500);
    expect(parseGrams('0.001', kg: true), 1);
    expect(parseGrams('0,0005', kg: true), isNull);
    expect(parseGrams('1.5', kg: false), isNull);
  });
  testWidgets('kg ke gram mempertahankan berat', (tester) async {
    final g = TextEditingController();
    addTearDown(g.dispose);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: WeightField('Berat', g))),
    );
    await tester.enterText(find.byType(TextFormField), '1,5');
    await tester.pump();
    expect(g.text, '1500');
    await tester.tap(find.text('kg'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('gram').last);
    await tester.pumpAndSettle();
    expect(find.text('1500'), findsOneWidget);
  });
  testWidgets('kasir hanya menjual kemasan dan menghitung kembali', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Map? saved;
    final api = InventoryApi(
      client: MockClient((req) async {
        if (req.method == 'GET') {
          return http.Response(
            jsonEncode([
              for (final raw in [true, false])
                {
                  'id': raw ? 1 : 2,
                  'name': raw ? 'Curah' : 'Koro 100 g',
                  'unit': raw ? 'g' : 'bungkus',
                  'initial_stock': 5,
                  'stock': 5,
                  'cost_initialized': true,
                  'sell_price': 5000,
                  'is_raw': raw,
                },
            ]),
            200,
          );
        }
        saved = jsonDecode(req.body);
        return http.Response(
          jsonEncode({
            ...saved!,
            'id': 1,
            'branch': 'prambanan',
            'actor': 'owner',
            'created': '2026-12-13',
            'amount': 10000,
            'status': 'done',
            'items': [
              {
                'name': 'Koro 100 g',
                'quantity': 2,
                'unit': 'bungkus',
                'price': 5000,
              },
            ],
          }),
          200,
        );
      }),
    );
    await tester.pumpWidget(MaterialApp(home: OperationPage(api, 'pos')));
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      await tester.ensureVisible(find.text(label).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await tap('Pilih barang');
    expect(find.text('Curah'), findsNothing);
    await tap('Koro 100 g');
    await tester.enterText(find.widgetWithText(TextFormField, 'Jumlah'), '2');
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Uang diterima (Rp)'),
      '15000',
    );
    await tester.pumpAndSettle();
    expect(find.text('Kembalian Rp5.000'), findsOneWidget);
    await tap('Selesaikan transaksi');
    await tap('Konfirmasi');
    expect(saved!['lines'].first['quantity'], 2);
    expect(find.text('Kasir #1'), findsOneWidget);
  });
}
