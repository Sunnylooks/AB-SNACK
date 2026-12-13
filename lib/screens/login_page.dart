// Pintu masuk aplikasi. LoginGate menentukan apakah pengguna melihat
// formulir masuk atau StockAppHome. restore() memeriksa sesi tersimpan saat
// aplikasi dibuka, sedangkan login() dan logout() menangani masuk dan keluar.

import 'package:flutter/material.dart';

import '../services/inventory_api.dart';
import 'stock_app_home.dart';

class LoginGate extends StatefulWidget {
  const LoginGate({super.key, required this.api});
  final InventoryApi api;
  @override
  State<LoginGate> createState() => _LoginGateState();
}

class _LoginGateState extends State<LoginGate> {
  final form = GlobalKey<FormState>();
  final username = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  bool hidePassword = true;
  bool restoring = true;
  String? restoreError;
  String? error;

  @override
  void initState() {
    super.initState();
    widget.api.onUnauthorized = () {
      if (mounted) {
        setState(() => error = 'Sesi berakhir. Silakan masuk kembali.');
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    };
    restore();
  }

  Future<void> restore() async {
    setState(() {
      restoring = true;
      restoreError = null;
    });
    try {
      await widget.api.restoreSession();
    } catch (_) {
      if (mounted) {
        setState(
          () => restoreError =
              'Tidak dapat memeriksa sesi. Periksa koneksi dan coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => restoring = false);
    }
  }

  @override
  void dispose() {
    widget.api.onUnauthorized = null;
    username.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.login(username.text, password.text);
      password.clear();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> logout() async {
    try {
      await widget.api.logout();
    } catch (_) {
      await widget.api.clearSession();
    }
    if (mounted) {
      setState(() {
        password.clear();
        error = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (restoreError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(restoreError!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: restore,
                  child: const Text('Coba lagi'),
                ),
                TextButton(
                  onPressed: () async {
                    await widget.api.clearSession();
                    if (mounted) setState(() => restoreError = null);
                  },
                  child: const Text('Masuk dengan akun lain'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (widget.api.token != null) {
      return StockAppHome(api: widget.api, onLogout: logout);
    }
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AB SNACK',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(
                            color: const Color(0xffa51f27),
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                    const SizedBox(height: 12),
                    const Text('Masuk untuk mengelola stok.'),
                    const SizedBox(height: 28),
                    TextFormField(
                      controller: username,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Username',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Masukkan username.'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: password,
                      obscureText: hidePassword,
                      onFieldSubmitted: (_) {
                        if (!busy) login();
                      },
                      decoration: InputDecoration(
                        labelText: 'Password',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: hidePassword
                              ? 'Tampilkan password'
                              : 'Sembunyikan password',
                          onPressed: () =>
                              setState(() => hidePassword = !hidePassword),
                          icon: Icon(
                            hidePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (value) => value == null || value.isEmpty
                          ? 'Masukkan password.'
                          : null,
                    ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          error!,
                          style: const TextStyle(color: Color(0xffa51f27)),
                        ),
                      ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: busy ? null : login,
                        child: Text(busy ? 'Memproses...' : 'Masuk'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
