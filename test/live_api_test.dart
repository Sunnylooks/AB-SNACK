import 'dart:io';

import 'package:ab_snack/services/inventory_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const runLive = bool.fromEnvironment('RUN_LIVE_API', defaultValue: false);
const apiUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://127.0.0.1:18135',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('alur CRUD stok dengan FastAPI dan database uji', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final previous = HttpOverrides.current;
    HttpOverrides.global = null;
    try {
      final api = InventoryApi(baseUrl: apiUrl);
      final username = Platform.environment['AB_TEST_USER'];
      final password = Platform.environment['AB_TEST_PASSWORD'];
      if (username == null || password == null) {
        throw StateError(
          'Siapkan AB_TEST_USER dan AB_TEST_PASSWORD untuk database uji.',
        );
      }
      await api.login(username, password);
      expect(
        await api.products(),
        isEmpty,
        reason: 'Gunakan database uji yang kosong.',
      );
      await api.request('POST', '/products', {
        'name': 'Keripik Uji',
        'unit': 'bungkus',
        'initial_stock': 10,
        'initial_cost': 3000,
      });
      var product = (await api.products()).single;
      await api.request('PUT', '/products/${product.id}', {
        'name': 'Keripik Uji Baru',
        'unit': 'bungkus',
        'initial_stock': 10,
      });
      await api.request('POST', '/movements', {
        'product_id': product.id,
        'kind': 'in',
        'quantity': 5,
        'date': today,
        'unit_price': 4000,
        'reason': 'purchase',
        'note': 'uji',
      });
      await api.request('POST', '/movements', {
        'product_id': product.id,
        'kind': 'out',
        'quantity': 4,
        'date': today,
        'unit_price': 5000,
        'reason': 'sale',
        'note': '',
      });
      product = (await api.products()).single;
      expect(product.name, 'Keripik Uji Baru');
      expect(product.stock, 11);
      api.branch = 'borobudur';
      expect(await api.products(), isEmpty);
      expect(await api.movements(), isEmpty);
      final summary = '/summary?start=$today&end=$today';
      expect((await api.request('GET', summary))['profit'], 0);
      api.branch = 'prambanan';
      expect((await api.request('GET', summary))['profit'], 6667);
      var movements = await api.movements();
      final outgoing = movements.firstWhere((item) => item.kind == 'out');
      await expectLater(
        api.request('PUT', '/movements/${outgoing.id}', {
          'product_id': product.id,
          'kind': 'out',
          'quantity': 20,
          'date': today,
          'unit_price': 5000,
          'reason': 'sale',
          'note': '',
        }),
        throwsA(isA<ApiException>()),
      );
      expect((await api.products()).single.stock, 11);
      await api.request('PUT', '/movements/${outgoing.id}', {
        'product_id': product.id,
        'kind': 'out',
        'quantity': 2,
        'date': today,
        'unit_price': 5000,
        'reason': 'sale',
        'note': '',
      });
      expect((await api.products()).single.stock, 13);
      movements = await api.movements();
      for (final movement in movements) {
        await api.request('DELETE', '/movements/${movement.id}');
      }
      await api.request('DELETE', '/products/${product.id}');
      expect(await api.products(), isEmpty);
      await api.request('POST', '/products', {
        'name': 'Koro',
        'is_raw': true,
        'initial_stock': 1500,
        'unit': 'g',
        'initial_total': 48750,
      });
      final raw = (await api.products()).single;
      expect(raw.costPerKg, 32500);
      await api.request('POST', '/documents', {
        'request_id': 'test-live-pack',
        'kind': 'pack',
        'weight': 100,
        'name': 'Koro 100 g',
        'lines': [
          {'product_id': raw.id, 'quantity': 10, 'price': 5000},
        ],
      });
      final packed = (await api.products()).firstWhere((p) => !p.isRaw);
      expect(packed.averageCost, 3250);
      await api.request('POST', '/documents', {
        'request_id': 'test-live-sale',
        'kind': 'pos',
        'payment': 'QRIS',
        'lines': [
          {'product_id': packed.id, 'quantity': 2, 'price': 5000},
        ],
      });
      expect((await api.request('GET', summary))['profit'], 3500);
    } finally {
      HttpOverrides.global = previous;
    }
  }, skip: !runLive);
}
