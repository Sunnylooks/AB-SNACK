// Formulir tambah dan ubah transaksi barang masuk atau keluar.
// selectProduct() menyesuaikan isian dengan barang yang dipilih. Formulir
// mencakup jumlah atau berat, harga, tanggal, catatan, dan alasan barang keluar.
// Untuk transaksi dengan beberapa produk dalam satu nota, lihat OperationPage.

import 'package:flutter/material.dart';

import '../models/inventory.dart';
import '../services/inventory_api.dart';
import 'branch_widgets.dart';
import 'initial_cost_page.dart';
import 'weight_field.dart';

class MovementPage extends StatefulWidget {
  const MovementPage({
    super.key,
    required this.api,
    required this.kind,
    this.movement,
  });
  final InventoryApi api;
  final String kind;
  final Movement? movement;

  @override
  State<MovementPage> createState() => _MovementPageState();
}

class _MovementPageState extends State<MovementPage> {
  final form = GlobalKey<FormState>();
  final quantity = TextEditingController();
  final note = TextEditingController();
  final price = TextEditingController();
  String reason = 'sale';
  List<Product> products = [];
  int? selectedId;
  DateTime day = DateTime.now();
  String? error;
  bool loading = true;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    final movement = widget.movement;
    if (movement != null) {
      quantity.text = '${movement.quantity}';
      note.text = movement.note;
      price.text = (movement.unitPrice ?? movement.total)?.toString() ?? '';
      reason = movement.reason ?? 'sale';
      day = DateTime.parse(movement.date);
    }
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final data = await widget.api.products();
      if (!mounted) return;
      setState(() {
        products = data;
        selectedId = data.isEmpty
            ? null
            : data.any((p) => p.id == selectedId)
            ? selectedId
            : data.any((p) => p.id == widget.movement?.productId)
            ? widget.movement!.productId
            : widget.kind == 'out'
            ? data
                  .firstWhere(
                    (p) => !p.isRaw && p.costInitialized && p.stock > 0,
                    orElse: () => data.first,
                  )
                  .id
            : data.first.id;
        if (widget.movement == null && data.isNotEmpty) {
          selectProduct(data.firstWhere((p) => p.id == selectedId));
        }
        loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          loading = false;
        });
      }
    }
  }

  void selectProduct(Product product) {
    selectedId = product.id;
    quantity.clear();
    reason = product.isRaw ? 'damaged' : 'sale';
    price.text = widget.kind == 'out' && !product.isRaw && product.sellPrice > 0
        ? '${product.sellPrice}'
        : '';
  }

  @override
  void dispose() {
    quantity.dispose();
    note.dispose();
    price.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (selectedId == null || !form.currentState!.validate()) return;
    setState(() => saving = true);
    try {
      final movement = widget.movement;
      final raw = products.firstWhere((p) => p.id == selectedId).isRaw;
      await widget.api.request(
        movement == null ? 'POST' : 'PUT',
        movement == null ? '/movements' : '/movements/${movement.id}',
        {
          'product_id': selectedId,
          'kind': widget.kind,
          'quantity': int.parse(quantity.text),
          'date': day.toIso8601String().substring(0, 10),
          'note': note.text.trim(),
          'reason': widget.kind == 'in' ? 'purchase' : reason,
          if (raw && widget.kind == 'in')
            'total_cost': int.parse(price.text)
          else
            'unit_price': widget.kind == 'in' || reason == 'sale'
                ? int.parse(price.text)
                : 0,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Transaksi berhasil disimpan.')),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.clearSnackBars();
        messenger.showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isIncoming = widget.kind == 'in';
    final Product? selected = selectedId == null
        ? null
        : products.firstWhere((p) => p.id == selectedId);
    return Scaffold(
      appBar: AppBar(
        title: BranchTitle(
          widget.movement != null
              ? 'Ubah transaksi'
              : isIncoming
              ? 'Barang masuk'
              : 'Barang keluar',
          widget.api,
        ),
      ),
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
                      onPressed: load,
                      child: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
            )
          : products.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Belum ada barang. Tambahkan barang terlebih dahulu.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : SafeArea(
              child: Form(
                key: form,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: selectedId,
                      decoration: const InputDecoration(
                        labelText: 'Pilih barang',
                      ),
                      items: products
                          .map(
                            (p) => DropdownMenuItem(
                              value: p.id,
                              child: Text(
                                p.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: saving
                          ? null
                          : widget.movement != null
                          ? null
                          : (value) => setState(() {
                              if (selectedId == value) return;
                              selectProduct(
                                products.firstWhere((p) => p.id == value),
                              );
                            }),
                    ),
                    const SizedBox(height: 16),
                    Text('Stok tersedia: ${selected!.stockLabel}'),
                    if (!isIncoming && selected.isRaw)
                      const Text(
                        'Untuk penjualan, pilih hasil Kemas barang. Bahan curah dicatat berdasarkan berat.',
                      ),
                    if (!selected.costInitialized) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Isi modal awal barang sebelum mencatat transaksi baru.',
                      ),
                      OutlinedButton(
                        onPressed: () async {
                          final changed = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => InitialCostPage(
                                api: widget.api,
                                product: selected,
                              ),
                            ),
                          );
                          if (changed == true && mounted) await load();
                        },
                        child: const Text('Isi modal awal'),
                      ),
                    ] else
                      Text('Modal rata-rata: ${selected.costLabel}'),
                    const SizedBox(height: 16),
                    if (selected.isRaw)
                      WeightField(
                        isIncoming ? 'Berat masuk' : 'Berat keluar',
                        quantity,
                        key: ValueKey(selected.id),
                      )
                    else
                      TextFormField(
                        controller: quantity,
                        onChanged: (_) => setState(() {}),
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: isIncoming
                              ? 'Jumlah masuk'
                              : 'Jumlah keluar',
                          suffixText: selected.unit,
                        ),
                        validator: (value) {
                          final n = int.tryParse(value ?? '');
                          return n == null || n <= 0
                              ? 'Masukkan jumlah lebih dari nol.'
                              : null;
                        },
                      ),
                    if (!isIncoming) ...[
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        key: ValueKey(selected.id),
                        initialValue: reason,
                        decoration: const InputDecoration(
                          labelText: 'Alasan barang keluar',
                        ),
                        items: [
                          if (!selected.isRaw)
                            const DropdownMenuItem(
                              value: 'sale',
                              child: Text('Terjual'),
                            ),
                          const DropdownMenuItem(
                            value: 'damaged',
                            child: Text('Rusak / kedaluwarsa'),
                          ),
                          const DropdownMenuItem(
                            value: 'other',
                            child: Text('Lainnya'),
                          ),
                        ],
                        onChanged: saving
                            ? null
                            : (value) => setState(() => reason = value!),
                      ),
                    ],
                    if (isIncoming || reason == 'sale') ...[
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: price,
                        onChanged: (_) => setState(() {}),
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: selected.isRaw
                              ? 'Total harga beli (Rp)'
                              : isIncoming
                              ? 'Harga beli per satuan (Rp)'
                              : 'Harga jual per satuan (Rp)',
                        ),
                        validator: (value) {
                          final n = int.tryParse(value ?? '');
                          return n == null || n < 0 || n > 1000000000
                              ? 'Masukkan harga dalam rupiah bulat.'
                              : null;
                        },
                      ),
                      if (!selected.isRaw &&
                          int.tryParse(quantity.text) != null &&
                          int.tryParse(price.text) != null)
                        Text(
                          'Total: ${rupiah(int.parse(quantity.text) * int.parse(price.text))}',
                        ),
                    ],
                    const SizedBox(height: 16),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Tanggal'),
                      subtitle: Text(day.toIso8601String().substring(0, 10)),
                      trailing: const Icon(
                        Icons.calendar_today_outlined,
                        size: 20,
                      ),
                      onTap: saving
                          ? null
                          : () async {
                              final result = await showDatePicker(
                                context: context,
                                initialDate: day,
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2100),
                              );
                              if (result != null && mounted) {
                                setState(() => day = result);
                              }
                            },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: note,
                      minLines: 1,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Catatan (opsional)',
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: saving || !selected.costInitialized
                          ? null
                          : save,
                      child: Text(saving ? 'Menyimpan...' : 'Simpan transaksi'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
