import 'package:flutter/material.dart';

import '../models/inventory.dart';
import '../services/inventory_api.dart';
import 'branch_widgets.dart';
import 'movement_page.dart';
import 'initial_cost_page.dart';

class ProductPage extends StatefulWidget {
  const ProductPage({super.key, required this.api});
  final InventoryApi api;

  @override
  State<ProductPage> createState() => _ProductPageState();
}

class _ProductPageState extends State<ProductPage> {
  List<Product> items = [];
  bool loading = true;
  String? error;
  String query = '';

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.api.products();
      if (mounted) {
        setState(() {
          items = result;
          loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          loading = false;
        });
      }
    }
  }

  Future<void> openForm([Product? product]) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ProductEditor(api: widget.api, product: product),
      ),
    );
    if (changed == true && mounted) await refresh();
  }

  Future<void> remove(Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus barang?'),
        content: Text(
          'Hapus ${product.name}? Barang dengan riwayat transaksi tidak dapat dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.api.request('DELETE', '/products/${product.id}');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Barang berhasil dihapus.')));
      await refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> openMovement(String kind) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => MovementPage(api: widget.api, kind: kind),
      ),
    );
    if (changed == true && mounted) await refresh();
  }

  void showDetails(Product product) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                product.name,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text('Stok tersedia: ${product.stock} ${product.unit}'),
              Text(
                product.costInitialized
                    ? 'Modal rata-rata: ${rupiah(product.averageCost ?? 0)} / ${product.unit}'
                    : 'Modal awal belum diisi',
              ),
              const SizedBox(height: 12),
              if (!product.costInitialized)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Isi modal awal'),
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    final changed = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            InitialCostPage(api: widget.api, product: product),
                      ),
                    );
                    if (changed == true && mounted) await refresh();
                  },
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Ubah barang'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  openForm(product);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Hapus barang'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  remove(product);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = items
        .where((item) => item.name.toLowerCase().contains(query.toLowerCase()))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Barang')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(error!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: refresh,
                      child: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: TextField(
                    onChanged: (value) => setState(() => query = value),
                    decoration: const InputDecoration(
                      labelText: 'Cari nama barang',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                Expanded(
                  child: visible.isEmpty
                      ? Center(
                          child: Text(
                            items.isEmpty
                                ? 'Belum ada barang. Tambahkan barang pertama.'
                                : 'Barang tidak ditemukan.',
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          itemCount: visible.length,
                          separatorBuilder: (_, index) =>
                              const Divider(height: 1),
                          itemBuilder: (_, index) {
                            final item = visible[index];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(item.name),
                              subtitle: Text(item.unit),
                              trailing: Text(
                                '${item.stock}',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              onTap: () => showDetails(item),
                            );
                          },
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => openMovement('in'),
                          child: const Text('Barang masuk'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => openMovement('out'),
                          child: const Text('Barang keluar'),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => openForm(),
                      child: const Text('Tambah barang'),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class ProductEditor extends StatefulWidget {
  const ProductEditor({super.key, required this.api, this.product});
  final InventoryApi api;
  final Product? product;
  @override
  State<ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<ProductEditor> {
  final form = GlobalKey<FormState>();
  late final TextEditingController name, unit, initial, initialCost;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.product?.name);
    unit = TextEditingController(text: widget.product?.unit);
    initial = TextEditingController(
      text: '${widget.product?.initialStock ?? 0}',
    );
    initialCost = TextEditingController();
  }

  @override
  void dispose() {
    name.dispose();
    unit.dispose();
    initial.dispose();
    initialCost.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() => saving = true);
    try {
      final product = widget.product;
      await widget.api.request(
        product == null ? 'POST' : 'PUT',
        product == null ? '/products' : '/products/${product.id}',
        {
          'name': name.text.trim(),
          'unit': unit.text.trim(),
          'initial_stock': int.parse(initial.text),
          if (product == null)
            'initial_cost': int.tryParse(initialCost.text) ?? 0,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Barang berhasil disimpan.')),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: BranchTitle(
        widget.product == null ? 'Tambah barang' : 'Ubah barang',
        widget.api,
      ),
    ),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Nama barang'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Nama barang wajib diisi.'
                  : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: unit,
              readOnly: widget.product?.costInitialized == true,
              decoration: const InputDecoration(
                labelText: 'Satuan',
                hintText: 'Contoh: bungkus',
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Satuan wajib diisi.'
                  : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: initial,
              readOnly: widget.product?.costInitialized == true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Stok awal',
                helperText: 'Jumlah stok saat pertama kali dicatat.',
              ),
              validator: (value) {
                final amount = int.tryParse(value ?? '');
                return amount == null || amount < 0
                    ? 'Masukkan angka nol atau lebih.'
                    : null;
              },
            ),
            if (widget.product == null) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: initialCost,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Modal awal per satuan (Rp)',
                  helperText: 'Wajib jika stok awal lebih dari 0.',
                ),
                validator: (value) {
                  final n = int.tryParse(value ?? '');
                  if ((int.tryParse(initial.text) ?? 0) == 0 &&
                      (value == null || value.isEmpty)) {
                    return null;
                  }
                  return n == null || n < 0 || n > 1000000000
                      ? 'Masukkan harga dalam rupiah bulat.'
                      : null;
                },
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: saving ? null : save,
              child: Text(saving ? 'Menyimpan...' : 'Simpan barang'),
            ),
          ],
        ),
      ),
    ),
  );
}
