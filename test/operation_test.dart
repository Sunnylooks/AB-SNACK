import 'dart:convert';

import 'package:ab_snack/screens/operation_page.dart';
import 'package:ab_snack/screens/weight_field.dart';
import 'package:ab_snack/services/inventory_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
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
