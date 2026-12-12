import 'package:flutter/material.dart';

import '../services/inventory_api.dart';

class UsersPage extends StatefulWidget {
  const UsersPage({super.key, required this.api});
  final InventoryApi api;
  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  late Future<dynamic> users;
  @override
  void initState() {
    super.initState();
    users = widget.api.request('GET', '/users');
  }

  void refresh() => setState(() {
    users = widget.api.request('GET', '/users');
  });

  Future<void> addStaff() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => StaffForm(api: widget.api)),
    );
    if (result == true && mounted) refresh();
  }

  Future<void> removeStaff(int id, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Hapus akun staff?'),
        content: Text('Akun $name tidak dapat masuk lagi.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.api.request('DELETE', '/users/$id');
      if (mounted) refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Kelola akun')),
    body: FutureBuilder<dynamic>(
      future: users,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${snapshot.error}'),
                FilledButton(
                  onPressed: refresh,
                  child: const Text('Coba lagi'),
                ),
              ],
            ),
          );
        }
        final accounts = snapshot.data as List;
        return Column(
          children: [
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: accounts.length,
                separatorBuilder: (_, index) => const Divider(height: 1),
                itemBuilder: (_, index) => ListTile(
                  title: Text(accounts[index]['username']),
                  subtitle: Text(
                    accounts[index]['role'] == 'owner' ? 'Owner' : 'Staff',
                  ),
                  trailing: accounts[index]['role'] == 'staff'
                      ? IconButton(
                          tooltip: 'Hapus akun staff',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => removeStaff(
                            accounts[index]['id'],
                            accounts[index]['username'],
                          ),
                        )
                      : null,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: addStaff,
                  child: const Text('Tambah akun staff'),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class StaffForm extends StatefulWidget {
  const StaffForm({super.key, required this.api});
  final InventoryApi api;
  @override
  State<StaffForm> createState() => _StaffFormState();
}

class _StaffFormState extends State<StaffForm> {
  final form = GlobalKey<FormState>();
  final username = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    username.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.request('POST', '/users', {
        'username': username.text.trim(),
        'password': password.text,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Tambah akun staff')),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: username,
              decoration: const InputDecoration(labelText: 'Username'),
              validator: (v) => v == null || v.trim().length < 3
                  ? 'Username minimal 3 karakter.'
                  : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: password,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password awal',
                helperText:
                    'Berikan password ini kepada staff secara langsung.',
              ),
              validator: (v) => v == null || v.length < 8
                  ? 'Password minimal 8 karakter.'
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
            FilledButton(
              onPressed: busy ? null : save,
              child: Text(busy ? 'Menyimpan...' : 'Simpan akun'),
            ),
          ],
        ),
      ),
    ),
  );
}
