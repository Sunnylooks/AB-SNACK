// Product mewakili satu barang, sedangkan Movement mencatat satu mutasi stok.
// fromJson() mengubah data dari API menjadi objek Dart. toJson() memilih kolom
// yang dikirim saat menyimpan perubahan. rupiah() memformat angka untuk tampilan.

class Product {
  final int id, initialStock, stock;
  final String name, unit, category;
  final int minStock, sellPrice, weight;
  bool get needsRestock => stock <= minStock;
  String get categoryLabel => category.isEmpty ? 'Tanpa kategori' : category;
  final bool costInitialized;
  final int? averageCost, costPerKg;
  final bool isRaw;
  String get stockLabel =>
      '$stock $unit${weight > 0 ? ' · $weight g/$unit' : ''}';
  String get costLabel => isRaw
      ? '${rupiah(costPerKg ?? 0)} / kg'
      : '${rupiah(averageCost ?? 0)} / $unit';
  Product({
    required this.id,
    required this.name,
    required this.unit,
    required this.initialStock,
    required this.stock,
    this.category = '',
    this.minStock = 0,
    this.sellPrice = 0,
    this.weight = 0,
    this.costInitialized = false,
    this.averageCost,
    this.costPerKg,
    this.isRaw = false,
  });
  factory Product.fromJson(Map<String, dynamic> j) => Product(
    id: j['id'],
    name: j['name'],
    unit: j['unit'],
    initialStock: j['initial_stock'],
    stock: j['stock'],
    category: j['category'] ?? '',
    minStock: j['min_stock'] ?? 0,
    sellPrice: j['sell_price'] ?? 0,
    weight: j['weight_g'] ?? 0,
    costInitialized: j['cost_initialized'] == true,
    averageCost: j['average_cost'],
    costPerKg: j['cost_per_kg'],
    isRaw: j['is_raw'] == true,
  );
  Map<String, dynamic> toJson() => {
    'name': name,
    'unit': unit,
    'initial_stock': initialStock,
    'category': category,
    'min_stock': minStock,
    'sell_price': sellPrice,
    'is_raw': isRaw,
  };
}

class Movement {
  final int id, productId, quantity;
  final String kind, date, note, name, unit;
  final String? reason;
  final int? unitPrice, total, hpp, profit;
  final bool costed, locked;
  Movement({
    required this.id,
    required this.productId,
    required this.quantity,
    required this.kind,
    required this.date,
    required this.note,
    required this.name,
    required this.unit,
    this.reason,
    this.unitPrice,
    this.total,
    this.hpp,
    this.profit,
    this.costed = false,
    this.locked = false,
  });
  factory Movement.fromJson(Map<String, dynamic> j) => Movement(
    id: j['id'],
    productId: j['product_id'],
    quantity: j['quantity'],
    kind: j['kind'],
    date: j['date'],
    note: j['note'],
    name: j['name'],
    unit: j['unit'],
    reason: j['reason'],
    unitPrice: j['unit_price'],
    total: j['total'],
    hpp: j['hpp'],
    profit: j['profit'],
    costed: j['costed'] == true,
    locked: j['locked'] == true,
  );
  Map<String, dynamic> toJson() => {
    'product_id': productId,
    'quantity': quantity,
    'kind': kind,
    'date': date,
    'note': note,
    'reason': reason,
    if (unitPrice == null && reason == 'purchase')
      'total_cost': total
    else
      'unit_price': unitPrice,
  };
}

String rupiah(int amount) {
  final digits = amount.abs().toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (m) => '.',
  );
  return '${amount < 0 ? '-' : ''}Rp$digits';
}
