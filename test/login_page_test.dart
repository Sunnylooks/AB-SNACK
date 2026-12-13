import 'dart:convert';

import 'package:ab_snack/screens/login_page.dart';
import 'package:ab_snack/screens/users_page.dart';
import 'package:ab_snack/services/inventory_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  testWidgets('sesi tersimpan dipulihkan dan sesi kedaluwarsa dihapus', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'ab_snack_session_http://example.test': 'token',
    });
    var expired = false;
    final api = InventoryApi(
      baseUrl: 'http://example.test',
      client: MockClient((request) async {
        if (request.url.path == '/auth/me') {
          return expired
              ? http.Response('{"error":"Sesi berakhir"}', 401)
              : http.Response(
                  '{"username":"owner","role":"owner","branch":"prambanan"}',
                  200,
                );
        }
        return http.Response('[]', 200);
      }),
    );
    await tester.pumpWidget(MaterialApp(home: LoginGate(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Catatan stok'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expired = true;
    await tester.pumpWidget(MaterialApp(home: LoginGate(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Masuk'), findsOneWidget);
    expect(
      await const FlutterSecureStorage().read(
        key: 'ab_snack_session_http://example.test',
      ),
      isNull,
    );
  });

  testWidgets('koneksi terputus tidak menghapus sesi dan bisa dicoba lagi', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'ab_snack_session_http://example.test': 'token',
    });
    var online = false;
    final api = InventoryApi(
      baseUrl: 'http://example.test',
      client: MockClient((request) async {
        if (!online) throw http.ClientException('offline');
        if (request.url.path == '/auth/me') {
          return http.Response(
            '{"username":"owner","role":"owner","branch":"prambanan"}',
            200,
          );
        }
        return http.Response('[]', 200);
      }),
    );
    await tester.pumpWidget(MaterialApp(home: LoginGate(api: api)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tidak dapat memeriksa sesi'), findsOneWidget);
    expect(
      await const FlutterSecureStorage().read(
        key: 'ab_snack_session_http://example.test',
      ),
      'token',
    );
    online = true;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Catatan stok'), findsOneWidget);
  });

  testWidgets(
    'form ganti password memvalidasi konfirmasi dan mengirim password lama',
    (tester) async {
      Map<String, dynamic>? submitted;
      final api = InventoryApi(
        baseUrl: 'http://example.test',
        client: MockClient((request) async {
          expect(request.url.path, '/auth/password');
          submitted = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response('{"ok":true}', 200);
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PasswordForm(api: api, name: 'owner'),
        ),
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password saat ini'),
        'password-lama',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password baru'),
        'password-baru',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Ulangi password baru'),
        'tidak-sama',
      );
      await tester.tap(find.text('Simpan password'));
      await tester.pumpAndSettle();
      expect(find.text('Password tidak sama.'), findsOneWidget);
      expect(submitted, isNull);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Ulangi password baru'),
        'password-baru',
      );
      await tester.tap(find.text('Simpan password'));
      await tester.pumpAndSettle();
      expect(submitted, {
        'current_password': 'password-lama',
        'password': 'password-baru',
      });
    },
  );
  for (final role in ['owner', 'staff']) {
    testWidgets('login $role, navigasi akun, dan logout', (tester) async {
      final api = InventoryApi(
        baseUrl: 'http://example.test',
        client: MockClient((request) async {
          if (request.url.path == '/auth/login') {
            return http.Response(
              jsonEncode({
                'token': 'test-token',
                'username': 'uji',
                'role': role,
                'branch': 'borobudur',
              }),
              200,
            );
          }
          expect(request.headers['authorization'], 'Bearer test-token');
          if (request.url.path == '/movements' &&
              request.headers['x-branch'] == 'taman-cibodas') {
            final today = DateTime.now().toIso8601String().substring(0, 10);
            return http.Response(
              jsonEncode([
                {
                  'id': 1,
                  'product_id': 1,
                  'name': 'Keripik',
                  'unit': 'pcs',
                  'quantity': 1,
                  'date': today,
                  'kind': 'in',
                  'note': '',
                },
              ]),
              200,
            );
          }
          if (request.url.path == '/auth/logout') {
            return http.Response('{"ok":true}', 200);
          }
          return http.Response('[]', 200);
        }),
      );
      await tester.pumpWidget(MaterialApp(home: LoginGate(api: api)));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Username'),
        'uji',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'password123',
      );
      await tester.tap(find.text('Masuk'));
      await tester.pumpAndSettle();
      expect(find.text('Catatan stok'), findsOneWidget);
      expect(
        find.text('Akun'),
        role == 'owner' ? findsOneWidget : findsNothing,
      );
      expect(find.text('Borobudur'), findsOneWidget);
      if (role == 'owner') {
        await tester.tap(find.text('Borobudur'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Taman Cibodas').last);
        await tester.pumpAndSettle();
        expect(api.branch, 'taman-cibodas');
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
            matching: find.text('0'),
          ),
          findsOneWidget,
        );
      } else {
        expect(find.byType(DropdownButton<String>), findsNothing);
      }
      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
      expect(find.text('Masuk'), findsOneWidget);
    });
  }
  testWidgets('owner membuat akun staff melalui halaman akun', (tester) async {
    Map<String, dynamic>? submitted;
    final api = InventoryApi(
      baseUrl: 'http://example.test',
      client: MockClient((request) async {
        if (request.url.path == '/auth/login') {
          return http.Response(
            jsonEncode({
              'token': 'token',
              'username': 'owner',
              'role': 'owner',
              'branch': 'prambanan',
            }),
            200,
          );
        }
        if (request.url.path == '/users' && request.method == 'POST') {
          submitted = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response('{"ok":true}', 200);
        }
        return http.Response('[]', 200);
      }),
    );
    await tester.pumpWidget(MaterialApp(home: LoginGate(api: api)));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Username'),
      'owner',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'password123',
    );
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Akun'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah akun staff'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Username'),
      'staff1',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password awal'),
      'staffpass123',
    );
    await tester.tap(find.text('Jl. Prambanan').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Borobudur').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan akun'));
    await tester.pumpAndSettle();
    expect(submitted?['branch'], 'borobudur');
    expect(submitted?['username'], 'staff1');
    expect(submitted?['password'], 'staffpass123');
  });
  testWidgets('sesi berakhir saat form terbuka kembali ke login', (
    tester,
  ) async {
    final api = InventoryApi(
      baseUrl: 'http://example.test',
      client: MockClient((request) async {
        if (request.url.path == '/auth/login') {
          return http.Response(
            jsonEncode({
              'token': 'token',
              'username': 'owner',
              'role': 'owner',
              'branch': 'prambanan',
            }),
            200,
          );
        }
        if (request.url.path == '/users' && request.method == 'POST') {
          return http.Response(
            jsonEncode({'error': 'Silakan masuk kembali.'}),
            401,
          );
        }
        return http.Response('[]', 200);
      }),
    );
    await tester.pumpWidget(MaterialApp(home: LoginGate(api: api)));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Username'),
      'owner',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'password123',
    );
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Akun'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah akun staff'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Username'),
      'staff1',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password awal'),
      'staffpass123',
    );
    await tester.tap(find.text('Simpan akun'));
    await tester.pumpAndSettle();
    expect(find.text('Sesi berakhir. Silakan masuk kembali.'), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);
  });
}
