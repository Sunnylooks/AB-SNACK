import 'package:flutter_test/flutter_test.dart';
import 'package:ab_snack/models/inventory.dart';

void main() {
  test('product and movement preserve API fields', () {
    final product = Product.fromJson({
      'id': 1,
      'name': 'Keripik',
      'unit': 'bungkus',
      'initial_stock': 10,
      'stock': 14,
    });
    expect(product.stock, 14);
    expect(product.toJson()['initial_stock'], 10);
    final movement = Movement.fromJson({
      'id': 2,
      'product_id': 1,
      'quantity': 4,
      'kind': 'in',
      'date': '2026-12-11',
      'note': '',
      'name': 'Keripik',
      'unit': 'bungkus',
    });
    expect(movement.toJson()['product_id'], 1);
    expect(movement.toJson()['quantity'], 4);
  });
}
