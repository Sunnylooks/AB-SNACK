class Product {
  final int id, initialStock, stock;
  final String name, unit;
  Product({
    required this.id,
    required this.name,
    required this.unit,
    required this.initialStock,
    required this.stock,
  });
  factory Product.fromJson(Map<String, dynamic> j) => Product(
    id: j['id'],
    name: j['name'],
    unit: j['unit'],
    initialStock: j['initial_stock'],
    stock: j['stock'],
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
  Movement({
    required this.id,
    required this.productId,
    required this.quantity,
    required this.kind,
    required this.date,
    required this.note,
    required this.name,
    required this.unit,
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
  );
  Map<String, dynamic> toJson() => {
    'product_id': productId,
    'quantity': quantity,
    'kind': kind,
    'date': date,
    'note': note,
  };
}
