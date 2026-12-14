"""HPP rata-rata berjalan tanpa mengubah riwayat sebelum modal awal dicatat."""
# replay() mulai dari modal awal, lalu membaca mutasi menurut tanggal dan ID.
# Barang masuk menambah jumlah dan nilai stok. Barang keluar mengurangi nilai
# stok sebesar jumlah keluar dikali modal rata-rata saat itu. Untuk penjualan,
# laba kotor adalah nilai penjualan dikurangi HPP.

from datetime import date
from decimal import Decimal, ROUND_HALF_UP


def rupiah(value):
    return int(value.quantize(Decimal('1'), rounding=ROUND_HALF_UP))


def init_cost_schema(db):
    columns = {row['name'] for row in db.execute('PRAGMA table_info(movements)')}
    if 'unit_price' not in columns:
        db.execute('ALTER TABLE movements ADD COLUMN unit_price INTEGER')
    if 'total_cost' not in columns:
        db.execute('ALTER TABLE movements ADD COLUMN total_cost INTEGER')
    if 'reason' not in columns:
        db.execute('ALTER TABLE movements ADD COLUMN reason TEXT')
    db.execute('''CREATE TABLE IF NOT EXISTS cost_baselines (
        product_id INTEGER PRIMARY KEY REFERENCES products(id) ON DELETE CASCADE,
        anchor_id INTEGER NOT NULL, quantity INTEGER NOT NULL,
        unit_cost INTEGER NOT NULL, start_date TEXT NOT NULL
    )''')


    if 'total_cost' not in {r['name'] for r in db.execute('PRAGMA table_info(cost_baselines)')}:
        db.execute('ALTER TABLE cost_baselines ADD COLUMN total_cost INTEGER')


def replay(db, product_id):
    base = db.execute('SELECT * FROM cost_baselines WHERE product_id=?', (product_id,)).fetchone()
    if base is None:
        return None, {}
    quantity = base['quantity']
    value = Decimal(quantity) * base['unit_cost']
    if base['total_cost'] is not None:
        value = Decimal(base['total_cost'])
    results = {}
    rows = db.execute('SELECT * FROM movements WHERE product_id=? AND id>? ORDER BY date,id',
                      (product_id, base['anchor_id']))
    for row in rows:
        if row['date'] < base['start_date']:
            raise ValueError('Tanggal transaksi tidak boleh sebelum tanggal modal awal.')
        if (row['unit_price'] is None and row['total_cost'] is None) or row['reason'] is None:
            raise ValueError('Transaksi setelah modal awal harus memiliki harga dan alasan.')
        amount = row['total_cost']
        if amount is None:
            amount = row['quantity'] * row['unit_price']
        cost = None
        if row['kind'] == 'in':
            quantity += row['quantity']
            value += amount
        else:
            if row['quantity'] > quantity:
                raise ValueError('Perubahan membuat stok negatif pada urutan tanggal transaksi.')
            cost_value = value * Decimal(row['quantity']) / Decimal(quantity)
            quantity -= row['quantity']
            value -= cost_value
            cost = rupiah(cost_value)
            if quantity == 0:
                value = Decimal(0)
        results[row['id']] = {
            'cost': cost,
            'total': amount if row['reason'] in ('purchase', 'sale') else None,
            'hpp': cost if row['reason'] == 'sale' else None,
            'profit': amount - cost if row['reason'] == 'sale' else None,
        }
    average = value / quantity if quantity else Decimal(0)
    return {'quantity': quantity, 'value': value, 'average_cost': rupiah(average), 'cost_per_kg': rupiah(average * 1000)}, results


def validate_price(price):
    if isinstance(price, bool) or not isinstance(price, int) or not 0 <= price <= 1_000_000_000:
        raise ValueError('Harga harus berupa rupiah bulat antara 0 dan 1.000.000.000.')
    return price


def validate_date(value):
    try:
        if len(value) != 10 or date.fromisoformat(value).isoformat() != value:
            raise ValueError()
    except (ValueError, TypeError):
        raise ValueError('Tanggal tidak valid.')
    return value
