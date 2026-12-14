// InventoryApi menghubungkan layar Flutter dengan REST API FastAPI.
// login(), restoreSession(), dan logout() mengelola sesi pengguna.
// request() menyertakan cabang aktif dan token jika tersedia, lalu menangani
// respons JSON dan kesalahan. products() dan movements() mengubah hasil GET
// menjadi daftar objek Product dan Movement dari models/inventory.dart.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/inventory.dart';

const branches = {
  'prambanan': 'Jl. Prambanan',
  'borobudur': 'Borobudur',
  'taman-cibodas': 'Taman Cibodas',
};

class InventoryApi {
  String branch = 'prambanan';
  String get branchName => branches[branch]!;

  void loadUser(dynamic user) {
    if (!branches.containsKey(user['branch'])) {
      throw ApiException('Server belum mendukung cabang. Perbarui backend.');
    }
    branch = user['branch'] as String;
    username = user['username'] as String;
    role = user['role'] as String;
  }

  static const base = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );

  InventoryApi({
    http.Client? client,
    String? baseUrl,
    FlutterSecureStorage? storage,
  }) : _client = client ?? http.Client(),
       _baseUrl = baseUrl ?? base,
       _storage = storage ?? const FlutterSecureStorage();

  final http.Client _client;
  final String _baseUrl;
  final FlutterSecureStorage _storage;
  String get _sessionKey => 'ab_snack_session_$_baseUrl';
  String? token;
  String? username;
  String? role;
  void Function()? onUnauthorized;

  Future<void> login(String name, String password) async {
    final result = await request('POST', '/auth/login', {
      'username': name.trim(),
      'password': password,
    });
    loadUser(result);
    token = result['token'] as String;
    try {
      await _storage.write(key: _sessionKey, value: token);
    } catch (_) {
      token = username = role = null;
      throw ApiException('Sesi tidak dapat disimpan di perangkat.');
    }
  }

  Future<bool> restoreSession() async {
    token = await _storage.read(key: _sessionKey);
    if (token == null) return false;
    try {
      final user = await request('GET', '/auth/me');
      loadUser(user);
      return true;
    } on ApiException {
      if (token == null) return false;
      rethrow;
    }
  }

  Future<void> clearSession() async {
    token = null;
    username = null;
    role = null;
    await _storage.delete(key: _sessionKey);
  }

  Future<void> logout() async {
    try {
      if (token != null) await request('POST', '/auth/logout');
    } finally {
      await clearSession();
    }
  }

  Future<dynamic> request(
    String method,
    String path, [
    Map<String, dynamic>? data,
  ]) async {
    try {
      final requestToken = token;
      final uri = Uri.parse('$_baseUrl$path');
      final headers = {
        'Content-Type': 'application/json',
        'X-Branch': branch,
        if (requestToken != null) 'Authorization': 'Bearer $requestToken',
      };
      final response = await (switch (method) {
        'POST' => _client.post(uri, headers: headers, body: jsonEncode(data)),
        'PUT' => _client.put(uri, headers: headers, body: jsonEncode(data)),
        'DELETE' => _client.delete(uri, headers: headers),
        'GET' => _client.get(uri, headers: headers),
        _ => throw ApiException('Metode permintaan tidak didukung.'),
      }).timeout(const Duration(seconds: 10));
      final value = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode >= 400) {
        if (response.statusCode == 401 &&
            path != '/auth/login' &&
            requestToken != null &&
            token == requestToken) {
          await clearSession();
          onUnauthorized?.call();
        }
        throw ApiException(value['error'] ?? 'Permintaan gagal.');
      }
      return value;
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(
        method == 'GET' || path == '/auth/login'
            ? 'Tidak dapat terhubung. Periksa koneksi dan coba lagi.'
            : 'Koneksi terputus. Periksa hasil perubahan sebelum mencoba lagi.',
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
