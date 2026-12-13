// Halaman Akun untuk pemilik.
// UsersPage menampilkan akun staf serta pilihan pindah cabang dan hapus akun.
// StaffForm membuat akun staf. PasswordForm digunakan untuk mengganti kata
// sandi pemilik atau mengatur ulang kata sandi staf.

import 'package:flutter/material.dart';

import '../services/inventory_api.dart';
import 'branch_widgets.dart';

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

  Future<void> changePassword({int? id, required String name}) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PasswordForm(api: widget.api, id: id, name: name),
      ),
    );
    if (changed == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password berhasil diubah.')),
      );
    }
  }

  Future<void> moveStaff(Map account) async {
    final branch = await showDialog<String>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text('Pindahkan ${account['username']}'),
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Text(
              'Pilih cabang baru. Staff harus login kembali. Riwayat tetap di cabang asal.',
            ),
          ),
          for (final entry in branches.entries)
            if (entry.key != account['branch'])
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialog, entry.key),
                child: Text(entry.value),
              ),
        ],
      ),
    );
    if (branch == null || !mounted) return;
    try {
      await widget.api.request('PUT', '/users/${account['id']}/branch', {
        'branch': branch,
      });
      if (mounted) refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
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
                    accounts[index]['role'] == 'owner'
                        ? 'Owner'
                        : 'Staff · ${branches[accounts[index]['branch']]}',
                  ),
                  trailing: accounts[index]['role'] == 'staff'
                      ? PopupMenuButton<String>(
                          tooltip: 'Pilihan akun',
                          onSelected: (action) {
                            if (action == 'branch') {
                              moveStaff(accounts[index]);
                            } else if (action == 'password') {
                              changePassword(
                                id: accounts[index]['id'],
                                name: accounts[index]['username'],
                              );
                            } else {
                              removeStaff(
                                accounts[index]['id'],
                                accounts[index]['username'],
                              );
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'branch',
                              child: Text('Pindah cabang'),
                            ),
                            PopupMenuItem(
                              value: 'password',
                              child: Text('Ganti password'),
                            ),
                            PopupMenuItem(
                              value: 'hapus',
                              child: Text('Hapus akun'),
                            ),
                          ],
                        )
                      : null,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => changePassword(
                          name: widget.api.username ?? 'Owner',
                        ),
                        child: const Text('Ganti password owner'),
                      ),
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: addStaff,
                        child: const Text('Tambah akun staff'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class PasswordForm extends StatefulWidget {
  const PasswordForm({
    super.key,
    required this.api,
    required this.name,
    this.id,
  });
  final InventoryApi api;
  final String name;
  final int? id;
  @override
  State<PasswordForm> createState() => _PasswordFormState();
}

class _PasswordFormState extends State<PasswordForm> {
  final form = GlobalKey<FormState>();
  final current = TextEditingController();
  final password = TextEditingController();
  final confirm = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    current.dispose();
    password.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.request(
        'PUT',
        widget.id == null ? '/auth/password' : '/users/${widget.id}/password',
        {
          if (widget.id == null) 'current_password': current.text,
          'password': password.text,
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ganti password')),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('Akun: ${widget.name}'),
            if (widget.id == null)
              TextFormField(
                controller: current,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Password saat ini',
                ),
                validator: (v) => v == null || v.isEmpty
                    ? 'Masukkan password saat ini.'
                    : null,
              )
            else
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'Staff akan keluar dari semua perangkat setelah password diganti.',
                ),
              ),
            TextFormField(
              controller: password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password baru'),
              validator: (v) => v == null || v.length < 8
                  ? 'Password minimal 8 karakter.'
                  : null,
            ),
            TextFormField(
              controller: confirm,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Ulangi password baru',
              ),
              validator: (v) =>
                  v != password.text ? 'Password tidak sama.' : null,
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
              child: Text(busy ? 'Menyimpan...' : 'Simpan password'),
            ),
          ],
        ),
      ),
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
  late String branch = widget.api.branch;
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
        'branch': branch,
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
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: branch,
              decoration: const InputDecoration(labelText: 'Cabang staff'),
              items: branchOptions,
              onChanged: busy ? null : (value) => branch = value!,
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
