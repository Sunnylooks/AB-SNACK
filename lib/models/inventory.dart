class Product {
  final int id, initialStock, stock;
  final String name, unit;
  final bool costInitialized;
  final int? averageCost;
  Product({
    required this.id,
    required this.name,
    required this.unit,
    required this.initialStock,
    required this.stock,
    this.costInitialized = false,
    this.averageCost,
  });
  factory Product.fromJson(Map<String, dynamic> j) => Product(
    id: j['id'],
    name: j['name'],
    unit: j['unit'],
    initialStock: j['initial_stock'],
    stock: j['stock'],
    costInitialized: j['cost_initialized'] == true,
    averageCost: j['average_cost'],
  );
  Map<String, dynamic> toJson() => {
    'name': name,
    'unit': unit,
    'initial_stock': initialStock,
  };
}

class Movement {
  final int id, productId, quantity;
  final String kind, date, note, name, unit;
  final String? reason;
  final int? unitPrice, total, hpp, profit;
  final bool costed;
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
  );
  Map<String, dynamic> toJson() => {
    'product_id': productId,
    'quantity': quantity,
    'kind': kind,
    'date': date,
    'note': note,
    'reason': reason,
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
