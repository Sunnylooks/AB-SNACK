// Formulir kasir dan operasional stok. widget.kind menentukan alurnya.
// cashier() mengatur keranjang, pembayaran, dan pilihan di toko atau pengiriman.
// Alamat dan peta pengiriman ada di delivery_address.dart.
// inventory() menangani pengemasan, transfer cabang, dan stok opname.
// save() mengirim transaksi ke API melalui POST /documents.

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:uuid/uuid.dart';

import '../models/inventory.dart';
import '../services/inventory_api.dart';
import 'branch_widgets.dart';
import 'documents_page.dart';
import 'delivery_address.dart';
import 'weight_field.dart';

class OperationPage extends StatefulWidget {
  final InventoryApi api;
  final String kind;
  const OperationPage(this.api, this.kind, {super.key});
  @override
  State<OperationPage> createState() => _OperationPageState();
}

class _OperationPageState extends State<OperationPage> {
  final form = GlobalKey<FormState>();
  final requestId = const Uuid().v4();
  final cart = <Product, int>{};
  int additions = 0;
  final prices = <Product, int>{};
  final weight = TextEditingController();
  final loss = TextEditingController(text: '0');
  final measured = TextEditingController();
  late Future<List<Product>> products = pos
      ? Future.value([])
      : widget.api.products();
  Product? chosen;
  Product? variant;
  late final previousPacks = widget.api.request('GET', '/documents');
  String name = '', phone = '', address = '', note = '', payment = 'Tunai';
  String? destination;
  int qty = 0, price = 0, cash = 0;
  bool busy = false, loadingItems = false, delivery = false;
  LatLng? point;
  bool get pos => widget.kind == 'pos';
  bool get pack => widget.kind == 'pack';
  bool get count => widget.kind == 'count';
  int get total =>
      cart.entries.fold(0, (sum, e) => sum + e.value * prices[e.key]!);

  @override
  void dispose() {
    weight.dispose();
    loss.dispose();
    measured.dispose();
    super.dispose();
  }

  void message(String text) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    final p = chosen;
    if (pos && cart.isEmpty) {
      message('Tambahkan barang dahulu.');
      return;
    }
    if (!pos && p == null) return;
    if (pos && payment == 'Tunai' && cash < total) {
      message('Uang tunai kurang.');
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(widget.api.branchName),
        content: Text(
          pos
              ? payment == 'COD'
                    ? 'Kirim pesanan COD senilai ${rupiah(total)}?'
                    : 'Sudah menerima pembayaran ${rupiah(total)} melalui $payment?'
              : pack
              ? 'Gunakan ${(int.tryParse(weight.text) ?? 0) * qty} g ${p!.name} dengan susut ${loss.text} g untuk $qty bungkus? Harga jual varian akan diperbarui.'
              : count
              ? 'Sesuaikan stok ${p!.name} dengan hasil hitung fisik?'
              : 'Kirim ${p!.name} ke ${branches[destination]}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Konfirmasi'),
          ),
        ],
      ),
    );
    if (!mounted || confirm != true) return;
    setState(() => busy = true);
    try {
      final result = await widget.api.request('POST', '/documents', {
        'request_id': requestId,
        'kind': delivery ? 'delivery' : widget.kind,
        'note': note,
        'lines': pos
            ? [
                for (final e in cart.entries)
                  {
                    'product_id': e.key.id,
                    'quantity': e.value,
                    'price': prices[e.key],
                  },
              ]
            : [
                {
                  'product_id': p!.id,
                  'quantity': p.isRaw && !pack ? int.parse(measured.text) : qty,
                  'price': price,
                },
              ],
        if (pack) ...{
          'name': name,
          'weight': int.parse(weight.text),
          'loss': int.parse(loss.text),
        },
        if (count) 'expected': p!.stock,
        if (destination != null) 'destination': destination,
        if (pos) ...{
          'payment': payment,
          'name': name,
          if (payment == 'Tunai') 'cash': cash,
        },
        if (delivery) ...{
          'address': address,
          'phone': phone,
          'lat': point?.latitude,
          'lon': point?.longitude,
        },
      });
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => Receipt(widget.api, result)),
      );
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        message('$e');
      }
    }
  }

  Widget field(
    String label,
    ValueChanged<String> change, {
    bool required = true,
    String? initial,
  }) => TextFormField(
    key: ValueKey(label == 'Nama penerima' ? 'Nama pembeli (opsional)' : label),
    initialValue: initial,
    decoration: InputDecoration(labelText: label),
    onChanged: (s) => change(s.trim()),
    validator: (s) => required && s!.trim().isEmpty ? 'Wajib diisi' : null,
  );

  Widget number(
    String label,
    ValueChanged<int> change, {
    bool zero = false,
    int? initial,
  }) => TextFormField(
    key: ValueKey(label),
    initialValue: initial?.toString(),
    keyboardType: TextInputType.number,
    decoration: InputDecoration(labelText: label),
    onChanged: (s) => setState(() => change(int.tryParse(s) ?? 0)),
    validator: (s) {
      final n = int.tryParse(s ?? '');
      return n == null || n < (zero ? 0 : 1) || n > 1000000000
          ? 'Periksa jumlah.'
          : null;
    },
  );

  Future<void> pick() async {
    setState(() => loadingItems = true);
    final List<Product> items;
    try {
      items = await widget.api.products();
    } catch (e) {
      if (mounted) message('$e');
      return;
    } finally {
      if (mounted) setState(() => loadingItems = false);
    }
    if (!mounted) return;
    final options = items.where((p) => !p.isRaw && p.costInitialized).toList();
    final byId = {for (final p in options) p.id: p};
    for (final old in cart.keys.toList()) {
      final fresh = byId[old.id];
      if (fresh == null) {
        cart.remove(old);
        prices.remove(old);
        message(
          '${old.name} tidak tersedia lagi dan dikeluarkan dari keranjang.',
        );
      } else {
        cart[fresh] = cart.remove(old)!;
        final previous = prices.remove(old)!;
        prices[fresh] = previous == old.sellPrice ? fresh.sellPrice : previous;
      }
    }
    String search = '';
    final p = await showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => StatefulBuilder(
        builder: (c, update) {
          final filtered = options
              .where(
                (p) =>
                    p.name.toLowerCase().contains(search) ||
                    (p.weight > 0 && '${p.weight} g'.contains(search)),
              )
              .toList();
          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              MediaQuery.viewInsetsOf(c).bottom,
            ),
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(labelText: 'Cari barang'),
                  onChanged: (s) =>
                      update(() => search = s.trim().toLowerCase()),
                ),
                if (items.any((p) => !p.costInitialized))
                  const Text(
                    'Barang tanpa modal awal perlu dilengkapi di menu Barang.',
                  ),
                if (items.any((p) => p.isRaw))
                  TextButton(
                    onPressed: () async {
                      Navigator.pop(c);
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => OperationPage(widget.api, 'pack'),
                        ),
                      );
                      if (mounted) await pick();
                    },
                    child: const Text('Kemas bahan baku dulu'),
                  ),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Text(
                            search.isEmpty
                                ? 'Belum ada kemasan siap jual di ${widget.api.branchName}.'
                                : 'Barang tidak ditemukan.',
                          ),
                        )
                      : ListView.builder(
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final item = filtered[i];
                            return ListTile(
                              title: Text(item.name),
                              subtitle: Text(item.stockLabel),
                              trailing: Text(rupiah(item.sellPrice)),
                              enabled: item.stock > (cart[item] ?? 0),
                              onTap: () => Navigator.pop(c, item),
                            );
                          },
                        ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: const Text('Tutup'),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (p == null || !mounted) return;
    setState(() {
      additions++;
      cart[p] = (cart[p] ?? 0) + 1;
      prices.putIfAbsent(p, () => p.sellPrice);
    });
  }

  List<Widget> cashier() => [
    OutlinedButton(
      onPressed: pick,
      child: Text(loadingItems ? 'Memuat barang...' : 'Pilih barang'),
    ),
    for (final p in cart.keys)
      Card(
        key: ValueKey((p.id, p.sellPrice)),
        margin: const EdgeInsets.only(top: 10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.name, style: Theme.of(context).textTheme.titleMedium),
              Text('Tersedia ${p.stockLabel}'),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: ValueKey('$additions-${p.id}'),
                      initialValue: '${cart[p]}',
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Jumlah'),
                      onChanged: (s) =>
                          setState(() => cart[p] = int.tryParse(s) ?? 0),
                      validator: (_) => cart[p]! < 1 || cart[p]! > p.stock
                          ? 'Maks. ${p.stock}'
                          : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: number(
                      'Harga (Rp)',
                      (n) => prices[p] = n,
                      initial: prices[p],
                    ),
                  ),
                ],
              ),
              if (prices[p]! < (p.averageCost ?? 0))
                const Text(
                  'Harga di bawah modal',
                  style: TextStyle(color: Colors.red),
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: Text(rupiah(cart[p]! * prices[p]!))),
                  TextButton(
                    onPressed: () => setState(() => cart.remove(p)),
                    child: const Text('Hapus'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    const SizedBox(height: 8),
    SegmentedButton<bool>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: false, label: Text('Di toko')),
        ButtonSegment(value: true, label: Text('Pengiriman')),
      ],
      selected: {delivery},
      onSelectionChanged: (v) => setState(() {
        delivery = v.first;
        if (!delivery && payment == 'COD') payment = 'Tunai';
      }),
    ),
    field(
      delivery ? 'Nama penerima' : 'Nama pembeli (opsional)',
      (s) => name = s,
      required: delivery,
    ),
    if (delivery) ...[
      field('Nomor HP', (s) => phone = s, initial: phone),
      DeliveryAddress(address, point, (text, destination) {
        address = text;
        point = destination;
      }),
    ],
    DropdownButtonFormField<String>(
      key: ValueKey(delivery),
      initialValue: payment,
      decoration: const InputDecoration(labelText: 'Pembayaran'),
      items: [
        for (final m in ['Tunai', 'QRIS', 'Transfer', if (delivery) 'COD'])
          DropdownMenuItem(value: m, child: Text(m)),
      ],
      onChanged: (m) => setState(() => payment = m!),
    ),
    if (payment == 'Tunai') ...[
      number(
        'Uang diterima (Rp)',
        (n) => cash = n,
        initial: cash == 0 ? null : cash,
      ),
      if (cash >= total) Text('Kembalian ${rupiah(cash - total)}'),
    ],
  ];

  Widget variants(Product raw, List<Product> items) => FutureBuilder(
    future: previousPacks,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Text(
          'Riwayat kemasan gagal dimuat. Isi varian secara manual.',
        );
      }
      if (!snapshot.hasData) return const LinearProgressIndicator();
      final names = {
        for (final doc in snapshot.data as List)
          if (doc['kind'] == 'pack' && doc['items'][0]['product_id'] == raw.id)
            doc['items'][0]['name'],
      };
      final matches = items.where(
        (x) => x.weight > 0 && names.contains(x.name),
      );
      if (matches.isEmpty) return const SizedBox.shrink();
      return DropdownButtonFormField<Product>(
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Varian kemasan'),
        hint: const Text('Varian baru'),
        items: [
          const DropdownMenuItem(value: null, child: Text('Varian baru')),
          for (final x in matches)
            DropdownMenuItem(
              value: x,
              child: Text('${x.name} · ${x.weight} g'),
            ),
        ],
        onChanged: (x) => setState(() {
          variant = x;
          name = x?.name ?? '';
          weight.text = x == null ? '' : '${x.weight}';
          price = x?.sellPrice ?? 0;
        }),
      );
    },
  );

  List<Widget> inventory(List<Product> options, List<Product> items) {
    final p = chosen;
    return [
      DropdownButtonFormField<Product>(
        isExpanded: true,
        decoration: InputDecoration(
          labelText: pack ? 'Pilih bahan' : 'Pilih barang',
        ),
        items: [
          for (final x in options)
            DropdownMenuItem(
              value: x,
              child: Text(x.name, overflow: TextOverflow.ellipsis),
            ),
        ],
        validator: (v) => v == null ? 'Pilih barang dahulu.' : null,
        onChanged: (v) => setState(() {
          chosen = v;
          variant = null;
          measured.clear();
          qty = price = 0;
          name = '';
          weight.clear();
          loss.text = '0';
        }),
      ),
      if (p != null)
        KeyedSubtree(
          key: ValueKey(p.id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              Text('Stok ${p.stock} ${p.unit} · ${p.costLabel}'),
              if (pack) ...[
                variants(p, items),
                if (variant == null) ...[
                  field('Nama varian, misalnya Koro 100 g', (s) => name = s),
                  WeightField('Isi per bungkus', weight, startInKg: false),
                ],
                number('Jumlah bungkus', (n) => qty = n),
                KeyedSubtree(
                  key: ValueKey(variant?.id),
                  child: number(
                    'Harga jual per bungkus (Rp)',
                    (n) => price = n,
                    initial: variant?.sellPrice,
                  ),
                ),
                WeightField('Susut', loss, allowZero: true, startInKg: false),
                ListenableBuilder(
                  listenable: Listenable.merge([weight, loss]),
                  builder: (context, _) {
                    final g = int.tryParse(weight.text) ?? 0;
                    final left =
                        p.stock - g * qty - (int.tryParse(loss.text) ?? 0);
                    if (g == 0) return const SizedBox.shrink();
                    return StatusLabel(
                      left < 0
                          ? 'Bahan kurang ${-left} g'
                          : 'Sisa bahan $left g\nPerkiraan HPP ${rupiah(((p.costPerKg ?? 0) * g / 1000).round())} per bungkus',
                      warning: left < 0,
                    );
                  },
                ),
              ] else ...[
                if (p.isRaw)
                  WeightField(
                    count ? 'Berat fisik' : 'Berat dikirim',
                    measured,
                    allowZero: count,
                  )
                else
                  number(
                    count ? 'Jumlah fisik' : 'Jumlah dikirim',
                    (n) => qty = n,
                    zero: count,
                  ),
                if (count && p.stock == 0)
                  number('Total modal yang ditemukan (Rp)', (n) => price = n),
              ],
            ],
          ),
        ),
      if (widget.kind == 'transfer')
        DropdownButtonFormField<String>(
          decoration: const InputDecoration(labelText: 'Cabang tujuan'),
          items: branchOptions
              .where((x) => x.value != widget.api.branch)
              .toList(),
          onChanged: (v) => destination = v,
          validator: (s) => s == null ? 'Pilih tujuan.' : null,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: BranchTitle(titles[widget.kind]!, widget.api)),
    body: FutureBuilder(
      future: products,
      builder: (context, s) {
        if (s.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() => products = widget.api.products()),
              child: Text('${s.error} Coba lagi'),
            ),
          );
        }
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final options = s.data!
            .where((p) => p.costInitialized && (!pack || p.isRaw))
            .toList();
        if (!pos && options.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                pack ? 'Tambahkan bahan baku dengan modal awal dahulu.' : 'Belum ada barang yang siap digunakan. Periksa modal awal.',
              ),
            ),
          );
        }
        return AbsorbPointer(
          absorbing: busy || loadingItems,
          child: Form(
            key: form,
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ...pos ? cashier() : inventory(options, s.data!),
                          field(
                            count
                                ? 'Alasan selisih'
                                : delivery
                                ? 'Nomor rumah dan patokan (opsional)'
                                : 'Catatan (opsional)',
                            (s) => note = s,
                            required: count,
                            initial: note,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      border: Border(
                        top: BorderSide(color: Theme.of(context).dividerColor),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (pos)
                          Text(
                            'Total ${rupiah(total)}',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        FilledButton(
                          onPressed: busy ? null : save,
                          child: Text(
                            busy
                                ? 'Menyimpan...'
                                : delivery
                                ? 'Kirim pesanan'
                                : pos
                                ? 'Selesaikan transaksi'
                                : titles[widget.kind]!,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
