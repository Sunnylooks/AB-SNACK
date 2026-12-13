// Halaman Nota dan kiriman.
// DocumentsPage menampilkan daftar dokumen cabang. Receipt menampilkan rincian
// dan tindakan sesuai jenis serta status nota, seperti membuka rute di Google Maps,
// mengonfirmasi penerimaan, membatalkan kiriman, atau mencatat retur.

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../models/inventory.dart';
import '../services/inventory_api.dart';
import 'branch_widgets.dart';

const titles = {
  'pos': 'Kasir',
  'delivery': 'Pengiriman',
  'pack': 'Kemas barang',
  'transfer': 'Transfer cabang',
  'count': 'Stok opname',
  'refund': 'Retur',
};

class DocumentsPage extends StatefulWidget {
  final InventoryApi api;
  const DocumentsPage(this.api, {super.key});
  @override
  State<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends State<DocumentsPage> {
  late Future<dynamic> docs = widget.api.request('GET', '/documents');
  bool pending = false;
  void reload() =>
      setState(() => docs = widget.api.request('GET', '/documents'));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: BranchTitle('Nota dan kiriman', widget.api),
      actions: [
        IconButton(
          onPressed: reload,
          tooltip: 'Muat ulang',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder(
      future: docs,
      builder: (context, s) {
        if (s.hasError) return Center(child: Text('${s.error}'));
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final rows = (s.data as List)
            .where((d) => !pending || d['status'] == 'sent')
            .toList();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                label: const Text('Dalam perjalanan'),
                selected: pending,
                onSelected: (v) => setState(() => pending = v),
              ),
            ),
            if (rows.isEmpty) const Text('Belum ada dokumen.'),
            for (final d in rows)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('#${d['id']} · ${titles[d['kind']]}'),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("${d['created']} · ${d['items'][0]['name']}"),
                    StatusLabel(statusText(d), warning: d['status'] != 'done'),
                  ],
                ),
                trailing: d['amount'] == 0 ? null : Text(rupiah(d['amount'])),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => Receipt(widget.api, d)),
                  );
                  if (mounted) reload();
                },
              ),
          ],
        );
      },
    ),
  );
}

String statusText(Map d) {
  if (d['status'] == 'cancelled') return 'Kembali ke asal';
  if (d['kind'] == 'transfer') {
    return '${branches[d['branch']]} → ${branches[d['destination']]} · ${d['status'] == 'sent' ? 'Dikirim' : 'Diterima'}';
  }
  if (d['status'] == 'sent') {
    return d['payment'] == 'COD'
        ? 'Dikirim · Belum dibayar'
        : 'Dikirim · Lunas';
  }
  return d['payment'] == null ? 'Selesai' : 'Lunas · ${d['payment']}';
}

class Receipt extends StatefulWidget {
  final InventoryApi api;
  final Map d;
  const Receipt(this.api, this.d, {super.key});
  @override
  State<Receipt> createState() => _ReceiptState();
}

class _ReceiptState extends State<Receipt> {
  bool busy = false;
  Map get d => widget.d;
  Future<void> send(
    String url,
    String prompt, [
    Map<String, dynamic>? body,
  ]) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Konfirmasi'),
        content: Text(prompt),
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
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    try {
      await widget.api.request('POST', url, body);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  final refundId = const Uuid().v4();
  Future<void> refund(Map item, int remaining) async {
    var qty = 1;
    bool damaged = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => AlertDialog(
          title: Text('Retur ${item['name']}'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Jumlah (maks. $remaining)',
                  hintText: '1',
                ),
                onChanged: (s) => update(() => qty = int.tryParse(s) ?? 0),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Tidak layak jual'),
                value: damaged,
                onChanged: (v) => update(() => damaged = v!),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: qty < 1 || qty > remaining
                  ? null
                  : () => Navigator.pop(c, true),
              child: const Text('Lanjut'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await send(
      '/documents',
      'Sudah mengembalikan ${rupiah(qty * item['price'] as int)} kepada pembeli? ${damaged ? "Stok tidak ditambah." : "Barang kembali ke stok."}',
      {
        'kind': 'refund',
        'request_id': refundId,
        'invoice': d['id'],
        'damaged': damaged,
        'lines': [
          {'product_id': item['product_id'], 'quantity': qty},
        ],
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final sale = d['kind'] == 'pos' || d['kind'] == 'delivery';
    final transfer = d['kind'] == 'transfer';
    return Scaffold(
      appBar: AppBar(title: Text("${titles[d['kind']]} #${d['id']}")),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            "AB SNACK · ${branches[d['branch']]}",
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text("${d['created']} · ${d['actor']}"),
          StatusLabel(statusText(d), warning: d['status'] != 'done'),
          if (d['confirmed_by'] != null)
            Text("Dikonfirmasi oleh ${d['confirmed_by']} · ${d['completed']}"),
          if (d['invoice'] != null)
            Text(
              "Nota asal #${d['invoice']} · ${d['damaged'] ? 'Tidak layak jual' : 'Kembali ke stok'}",
            ),
          if (d['source'] != null)
            Text("${d['source']} · ${d['grams']} g · Susut ${d['loss']} g"),
          if (d['before'] != null) Text("Stok sebelumnya ${d['before']}"),
          const Divider(height: 32),
          for (final item in d['items']) ...[
            Text(
              item['name'],
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              "${item['quantity']} ${item['unit']}${sale || d['kind'] == 'refund' ? ' × ${rupiah(item['price'])} = ${rupiah(item['quantity'] * item['price'])}' : ''}",
            ),
            if (item['returned'] != null)
              Text("Sudah diretur ${item['returned']}"),
            if (sale &&
                d['status'] == 'done' &&
                item['quantity'] > (item['returned'] ?? 0))
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: busy
                      ? null
                      : () => refund(
                          item,
                          item['quantity'] - (item['returned'] ?? 0),
                        ),
                  child: const Text('Retur barang'),
                ),
              ),
            const SizedBox(height: 8),
          ],
          if (sale || d['kind'] == 'refund')
            Text(
              "Total ${rupiah(d['amount'])}",
              style: Theme.of(context).textTheme.titleLarge,
            ),
          if (d['payment'] == 'Tunai')
            Text(
              "Tunai ${rupiah(d['cash'])} · Kembali ${rupiah(d['cash'] - d['amount'])}",
            ),
          if (d['kind'] == 'pack')
            Text("Modal hasil kemas ${rupiah(d['cost'])}"),
          if ((d['name'] ?? '').isNotEmpty) Text("Pembeli ${d['name']}"),
          if (d['address'] != null)
            SelectableText("${d['phone']}\n${d['address']}"),
          if (d['lat'] != null)
            TextButton(
              onPressed: () async {
                final ok = await launchUrl(
                  Uri.https('www.google.com', '/maps/dir/', {
                    'api': '1',
                    'destination': "${d['lat']},${d['lon']}",
                  }),
                );
                if (!ok && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Tidak bisa membuka peta.')),
                  );
                }
              },
              child: const Text('Buka rute Google Maps'),
            ),
          if (d['note'].isNotEmpty) Text(d['note']),
          if (d['status'] == 'sent' &&
              (d['destination'] ?? d['branch']) == widget.api.branch) ...[
            const SizedBox(height: 24),
            FilledButton(
              onPressed: busy
                  ? null
                  : () => send(
                      "/documents/${d['id']}/receive",
                      transfer
                          ? 'Seluruh barang sudah diterima sesuai jumlah?'
                          : 'Pembeli sudah menerima pesanan dan pembayaran sudah lunas?',
                    ),
              child: Text(
                transfer ? 'Terima seluruh barang' : 'Diterima dan lunas',
              ),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () => send(
                      "/documents/${d['id']}/cancel",
                      'Seluruh barang sudah kembali ke asal dalam kondisi layak jual dan pembayaran sudah diselesaikan?',
                    ),
              child: const Text('Kembalikan ke asal'),
            ),
          ],
        ],
      ),
    );
  }
}
