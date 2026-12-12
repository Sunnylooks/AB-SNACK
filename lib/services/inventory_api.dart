import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/inventory.dart';

class InventoryApi {
  static const base = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );

  InventoryApi({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? base;

  final http.Client _client;
  final String _baseUrl;

  Future<dynamic> request(
    String method,
    String path, [
    Map<String, dynamic>? data,
  ]) async {
    try {
      final uri = Uri.parse('$_baseUrl$path');
      final headers = {'Content-Type': 'application/json'};
      final response = await (switch (method) {
        'POST' => _client.post(uri, headers: headers, body: jsonEncode(data)),
        'PUT' => _client.put(uri, headers: headers, body: jsonEncode(data)),
        'DELETE' => _client.delete(uri),
        'GET' => _client.get(uri),
        _ => throw ApiException('Metode permintaan tidak didukung.'),
      }).timeout(const Duration(seconds: 10));
      final value = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode >= 400) {
        throw ApiException(value['error'] ?? 'Permintaan gagal.');
      }
      return value;
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(
        'Tidak dapat terhubung. Periksa koneksi dan coba lagi.',
      );
    }
  }

  Future<List<Product>> products() async =>
      (await request('GET', '/products') as List)
          .map((e) => Product.fromJson(e))
          .toList();

  Future<List<Movement>> movements() async =>
      (await request('GET', '/movements') as List)
          .map((e) => Movement.fromJson(e))
          .toList();
}

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}
