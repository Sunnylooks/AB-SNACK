import 'dart:convert';

import 'package:ab_snack/services/inventory_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('membaca daftar barang dari respons API', () async {
    final api = InventoryApi(
      baseUrl: 'http://example.test',
      client: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/products');
        return http.Response(
          jsonEncode([
            {
              'id': 1,
              'name': 'Keripik',
              'unit': 'bungkus',
              'initial_stock': 10,
              'stock': 14,
            },
          ]),
          200,
        );
      }),
    );
    final items = await api.products();
    expect(items.single.name, 'Keripik');
    expect(items.single.stock, 14);
  });

  test('mengirim transaksi dan meneruskan pesan validasi server', () async {
    final api = InventoryApi(
      baseUrl: 'http://example.test',
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/movements');
        expect(jsonDecode(request.body)['quantity'], 12);
        return http.Response(jsonEncode({'error': 'Stok tidak cukup.'}), 400);
      }),
    );
    await expectLater(
      api.request('POST', '/movements', {'quantity': 12}),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'pesan',
          'Stok tidak cukup.',
        ),
      ),
    );
  });

  test('menampilkan pesan ketika koneksi gagal', () async {
    final api = InventoryApi(
      baseUrl: 'http://example.test',
      client: MockClient(
        (request) async => throw http.ClientException('offline'),
      ),
    );
    await expectLater(
      api.products(),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'pesan',
          contains('Tidak dapat terhubung'),
        ),
      ),
    );
  });
}
