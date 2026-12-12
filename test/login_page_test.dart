import 'dart:convert';

import 'package:ab_snack/screens/login_page.dart';
import 'package:ab_snack/services/inventory_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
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
              }),
              200,
            );
          }
          expect(request.headers['authorization'], 'Bearer test-token');
          if (request.url.path == '/auth/logout') {
            return http.Response('{"ok":true}', 200);
          }
          return http.Response('[]', 200);
        }),
      );
      await tester.pumpWidget(MaterialApp(home: LoginGate(api: api)));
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
