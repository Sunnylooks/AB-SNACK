// Ringkasan penjualan cabang aktif berdasarkan rentang tanggal.
// Halaman ini menampilkan penjualan, HPP barang terjual, laba kotor, dan
// pembelian barang. Laba kotor belum memperhitungkan biaya operasional.

import 'package:flutter/material.dart';

import '../models/inventory.dart';
import '../services/inventory_api.dart';
import 'branch_widgets.dart';

class SummaryPage extends StatefulWidget {
  const SummaryPage({super.key, required this.api});
  final InventoryApi api;
  @override
  State<SummaryPage> createState() => _SummaryPageState();
}

class _SummaryPageState extends State<SummaryPage> {
  late DateTimeRange range;
  late Future<dynamic> data;
  String day(DateTime d) => d.toIso8601String().substring(0, 10);

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    range = DateTimeRange(start: DateTime(now.year, now.month, 1), end: now);
    load();
  }

  void load() => data = widget.api.request(
    'GET',
    '/summary?start=${day(range.start)}&end=${day(range.end)}',
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: BranchTitle('Ringkasan penjualan', widget.api)),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        OutlinedButton(
          onPressed: () async {
            final selected = await showDateRangePicker(
              context: context,
              initialDateRange: range,
              firstDate: DateTime(2020),
              lastDate: DateTime(2100),
            );
            if (selected != null && mounted) {
              setState(() {
                range = selected;
                load();
              });
            }
          },
          child: Text('${day(range.start)} — ${day(range.end)}'),
        ),
        const SizedBox(height: 20),
        FutureBuilder<dynamic>(
          future: data,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Column(
                children: [
                  Text('${snapshot.error}'),
                  TextButton(
                    onPressed: () => setState(load),
                    child: const Text('Coba lagi'),
                  ),
                ],
              );
            }
            final result = snapshot.data as Map<String, dynamic>;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Penjualan'),
                  trailing: Text(rupiah(result['sales'])),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('HPP barang terjual'),
                  trailing: Text(rupiah(result['hpp'])),
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: result['profit'] < 0
                        ? const Color(0xffffe5d9)
                        : const Color(0xffffd44a),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Laba kotor penjualan'),
                      Text(
                        rupiah(result['profit']),
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ],
                  ),
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Pembelian barang'),
                  trailing: Text(rupiah(result['purchases'])),
                ),
                if (result['unpriced_count'] > 0)
                  Text(
                    '${result['unpriced_count']} transaksi lama belum memiliki harga dan tidak termasuk ringkasan.',
                  ),
                const SizedBox(height: 16),
                const Text(
                  'Nilai transaksi belum tentu sama dengan uang yang diterima atau dibayarkan. Laba kotor belum menghitung biaya lain atau barang rusak.',
                ),
              ],
            );
          },
        ),
      ],
    ),
  );
}
