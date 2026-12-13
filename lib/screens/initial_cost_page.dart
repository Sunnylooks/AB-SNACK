// Formulir penetapan modal awal untuk barang yang belum memiliki modal.
// Pengguna memeriksa stok dan mengisi modal per satuan. save() meminta
// konfirmasi sebelum menyimpan modal sebagai dasar perhitungan HPP.

import 'package:flutter/material.dart';

import '../models/inventory.dart';
import '../services/inventory_api.dart';
import 'branch_widgets.dart';

class InitialCostPage extends StatefulWidget {
  const InitialCostPage({super.key, required this.api, required this.product});
  final InventoryApi api;
  final Product product;
  @override
  State<InitialCostPage> createState() => _InitialCostPageState();
}

class _InitialCostPageState extends State<InitialCostPage> {
  final form = GlobalKey<FormState>();
  final price = TextEditingController();
  bool saving = false;
  String? error;

  @override
  void dispose() {
    price.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Tetapkan modal awal?'),
        content: const Text(
          'Stok saat ini menjadi titik awal perhitungan HPP. Riwayat sebelumnya tetap disimpan dan tidak dihitung sebagai penjualan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Tetapkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.api.request(
        'POST',
        '/products/${widget.product.id}/initial-cost',
        {
          'unit_cost': int.parse(price.text),
          'expected_stock': widget.product.stock,
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: BranchTitle('Modal awal barang', widget.api)),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              widget.product.name,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Stok saat ini: ${widget.product.stock} ${widget.product.unit}',
            ),
            const SizedBox(height: 12),
            const Text(
              'Masukkan modal rata-rata per satuan untuk stok saat ini. Jika stok kosong, masukkan 0.',
            ),
            TextFormField(
              controller: price,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Modal per satuan (Rp)',
              ),
              validator: (value) {
                final n = int.tryParse(value ?? '');
                return n == null || n < 0 || n > 1000000000
                    ? 'Masukkan rupiah bulat dari 0 sampai 1.000.000.000.'
                    : null;
              },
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
              onPressed: saving ? null : save,
              child: Text(saving ? 'Menyimpan...' : 'Simpan modal awal'),
            ),
          ],
        ),
      ),
    ),
  );
}
