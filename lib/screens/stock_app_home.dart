import 'package:flutter/material.dart';

import '../models/inventory.dart';
import '../services/inventory_api.dart';
import 'branch_widgets.dart';
import 'movement_page.dart';
import 'operation_page.dart';
import 'documents_page.dart';
import 'product_page.dart';
import 'users_page.dart';
import 'summary_page.dart';

class StockAppHome extends StatefulWidget {
  const StockAppHome({super.key, required this.api, this.onLogout});
  final InventoryApi api;
  final Future<void> Function()? onLogout;
  @override
  State<StockAppHome> createState() => _StockAppHomeState();
}

class _StockAppHomeState extends State<StockAppHome> {
  int page = 0;
  bool restockOnly = false;
  int revision = 0;
  void changed() => setState(() => revision++);
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.onLogout == null
        ? null
        : AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${widget.api.username} · ${widget.api.role == 'owner' ? 'Owner' : 'Staff'}',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                if (widget.api.role == 'owner')
                  DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isDense: true,
                      isExpanded: true,
                      value: widget.api.branch,
                      items: branchOptions,
                      onChanged: (value) {
                        if (value == null || value == widget.api.branch) return;
                        setState(() {
                          restockOnly = false;
                          widget.api.branch = value;
                          revision++;
                        });
                      },
                    ),
                  )
                else
                  Text(
                    widget.api.branchName,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: widget.onLogout,
                child: const Text('Keluar'),
              ),
            ],
          ),
    body: SafeArea(
      child: switch (page) {
        0 => DashboardPage(
          key: ValueKey('dashboard-$revision'),
          api: widget.api,
          onChanged: changed,
          onRestock: () => setState(() {
            restockOnly = true;
            page = 1;
          }),
        ),
        1 => ProductPage(
          key: ValueKey('products-$revision'),
          api: widget.api,
          restockOnly: restockOnly,
        ),
        3 => HistoryPage(
          key: ValueKey('history-$revision'),
          api: widget.api,
          onChanged: changed,
        ),
        _ => UsersPage(api: widget.api),
      },
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: page,
      onDestinationSelected: (value) async {
        if (value == 2) {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => OperationPage(widget.api, 'pos')),
          );
          if (mounted) changed();
          return;
        }
        setState(() {
          restockOnly = false;
          page = value;
          revision++;
        });
      },
      destinations: [
        NavigationDestination(
          icon: Icon(Icons.home_outlined),
          label: 'Beranda',
        ),
        NavigationDestination(
          icon: Icon(Icons.inventory_2_outlined),
          label: 'Barang',
        ),
        const NavigationDestination(
          icon: Icon(Icons.point_of_sale_outlined),
          label: 'Kasir',
        ),
        const NavigationDestination(
          icon: Icon(Icons.list_alt_outlined),
          label: 'Riwayat',
        ),
        if (widget.api.role == 'owner')
          const NavigationDestination(
            icon: Icon(Icons.people_outline),
            label: 'Akun',
          ),
      ],
    ),
  );
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    required this.api,
    required this.onChanged,
    required this.onRestock,
  });
  final VoidCallback onRestock;
  final InventoryApi api;
  final VoidCallback onChanged;
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late Future<(List<Product>, List<Movement>)> data;
  Future<(List<Product>, List<Movement>)> fetch() async {
    final products = await widget.api.products();
    final movements = await widget.api.movements();
    return (products, movements);
  }

  @override
  void initState() {
    super.initState();
    data = fetch();
  }

  Future<void> openMovement(String kind) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => MovementPage(api: widget.api, kind: kind),
      ),
    );
    if (changed == true && mounted) widget.onChanged();
  }

  @override
  Widget build(
    BuildContext context,
  ) => FutureBuilder<(List<Product>, List<Movement>)>(
    future: data,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text('${snapshot.error}', textAlign: TextAlign.center),
              ),
              FilledButton(
                onPressed: () => setState(() {
                  data = fetch();
                }),
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        );
      }
      final products = snapshot.data!.$1;
      final restock = products.where((p) => p.needsRestock).length;
      final movements = snapshot.data!.$2;
      final today = DateTime.now().toIso8601String().substring(0, 10);
      final todayItems = movements.where((item) => item.date == today);
      final incoming = todayItems.where((item) => item.kind == 'in').length;
      final outgoing = todayItems.where((item) => item.kind == 'out').length;
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
        children: [
          const Text(
            'AB SNACK',
            style: TextStyle(
              color: Color(0xffa51f27),
              fontSize: 25,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
            ),
          ),
          const SizedBox(height: 32),
          const Text(
            'Catatan stok',
            style: TextStyle(fontSize: 29, fontWeight: FontWeight.w800),
          ),
          const Text('Pantau barang masuk dan keluar.'),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xffffd44a),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Jenis barang'),
                Text(
                  '${products.length}',
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (restock > 0)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: widget.onRestock,
                child: Text('$restock barang perlu diisi ulang'),
              ),
            ),
          Text('Transaksi hari ini: $incoming masuk · $outgoing keluar'),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => SummaryPage(api: widget.api)),
              ),
              child: const Text('Lihat ringkasan penjualan'),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: FilledButton(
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
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final kind in ['pack', 'transfer', 'count'])
                ActionChip(
                  label: Text(titles[kind]!),
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => OperationPage(widget.api, kind),
                      ),
                    );
                    if (mounted) widget.onChanged();
                  },
                ),
              ActionChip(
                label: const Text('Nota dan kiriman'),
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DocumentsPage(widget.api),
                    ),
                  );
                  if (mounted) widget.onChanged();
                },
              ),
            ],
          ),
          const SizedBox(height: 28),
          const Text(
            'Aktivitas terbaru',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          if (movements.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text('Belum ada aktivitas stok.'),
            )
          else
            ...movements.take(4).map((item) => MovementTile(movement: item)),
        ],
      );
    },
  );
}

class MovementTile extends StatelessWidget {
  const MovementTile({super.key, required this.movement, this.onTap});
  final Movement movement;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(
      movement.name,
      style: const TextStyle(fontWeight: FontWeight.w600),
    ),
    subtitle: Text(
      '${movement.date} · ${movement.kind == 'in' ? 'Masuk' : 'Keluar'}${movement.note.isEmpty ? '' : ' · ${movement.note}'}',
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
    trailing: Text(
      '${movement.kind == 'in' ? '+' : '−'}${movement.quantity} ${movement.unit}',
      style: TextStyle(
        fontWeight: FontWeight.w700,
        color: movement.kind == 'in'
            ? const Color(0xff33664d)
            : const Color(0xffa51f27),
      ),
    ),
    onTap: onTap,
  );
}

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.api, required this.onChanged});
  final InventoryApi api;
  final VoidCallback onChanged;
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late Future<List<Movement>> data;
  String query = '', filter = 'Semua';
  @override
  void initState() {
    super.initState();
    data = widget.api.movements();
  }

  void refresh() => setState(() {
    data = widget.api.movements();
  });
  Future<void> remove(Movement movement) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Hapus transaksi?'),
        content: const Text('Penghapusan akan memengaruhi stok barang.'),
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
      await widget.api.request('DELETE', '/movements/${movement.id}');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Transaksi berhasil dihapus.')),
      );
      widget.onChanged();
    } catch (e) {
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.clearSnackBars();
        messenger.showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  void details(Movement movement) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                movement.name,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                '${movement.kind == 'in' ? 'Barang masuk' : 'Barang keluar'} · ${movement.quantity} ${movement.unit} · ${movement.date}',
              ),
              if (movement.costed) ...[
                Text(
                  'Jenis: ${switch (movement.reason) {
                    'purchase' => 'Pembelian',
                    'sale' => 'Terjual',
                    'pos' => 'Kasir',
                    'delivery' => 'Pengiriman',
                    'pack' => 'Pengemasan',
                    'loss' => 'Susut',
                    'refund' => 'Retur',
                    'back' => 'Kiriman kembali',
                    'count' => 'Opname',
                    'transfer' => 'Transfer cabang',
                    'damaged' => 'Rusak / kedaluwarsa',
                    _ => 'Lainnya',
                  }}',
                ),
                if (movement.total != null)
                  Text(
                    movement.unitPrice == null
                        ? 'Total: ${rupiah(movement.total!)}'
                        : 'Harga: ${rupiah(movement.unitPrice ?? 0)} / ${movement.unit} · Total: ${rupiah(movement.total!)}',
                  ),
                if (movement.hpp != null)
                  Text(
                    'HPP: ${rupiah(movement.hpp!)} · Laba kotor: ${rupiah(movement.profit!)}',
                  ),
              ] else
                const Text(
                  'Transaksi lama tidak memiliki data harga dan tidak termasuk ringkasan.',
                ),
              if (movement.note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(movement.note),
                ),
              if (movement.costed && !movement.locked)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Ubah transaksi'),
                  onTap: () async {
                    Navigator.pop(sheet);
                    final changed = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => MovementPage(
                          api: widget.api,
                          kind: movement.kind,
                          movement: movement,
                        ),
                      ),
                    );
                    if (changed == true && mounted) widget.onChanged();
                  },
                ),
              if (movement.costed && !movement.locked)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Hapus transaksi'),
                  onTap: () {
                    Navigator.pop(sheet);
                    remove(movement);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Riwayat'),
      actions: [
        TextButton(
          onPressed: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => DocumentsPage(widget.api)),
            );
            if (mounted) refresh();
          },
          child: const Text('Nota dan kiriman'),
        ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            onChanged: (value) => setState(() => query = value),
            decoration: const InputDecoration(labelText: 'Cari nama barang'),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: ['Semua', 'Masuk', 'Keluar']
                .map(
                  (value) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(value),
                      selected: filter == value,
                      onSelected: (_) => setState(() => filter = value),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Movement>>(
            future: data,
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
              final items = snapshot.data!
                  .where(
                    (item) =>
                        item.name.toLowerCase().contains(query.toLowerCase()) &&
                        (filter == 'Semua' ||
                            (filter == 'Masuk' && item.kind == 'in') ||
                            (filter == 'Keluar' && item.kind == 'out')),
                  )
                  .toList();
              if (items.isEmpty) {
                return const Center(
                  child: Text('Tidak ada transaksi untuk ditampilkan.'),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: items.length,
                separatorBuilder: (_, index) => const Divider(height: 1),
                itemBuilder: (_, index) => MovementTile(
                  movement: items[index],
                  onTap: () => details(items[index]),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}
