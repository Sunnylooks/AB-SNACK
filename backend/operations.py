"""Dokumen stok. Semua baris dan perubahan status disimpan dalam satu transaksi."""
# Transaksi stok yang menghasilkan nota. Operation memuat data transaksi
# dan Line mewakili satu baris barang. submit() memproses pengemasan, kasir,
# pengiriman, transfer cabang, stok opname, dan retur dalam satu transaksi per nota.
# move() mencatat mutasi stok. finish() menyelesaikan atau membatalkan kiriman.

import json
from datetime import datetime, timedelta, timezone
from decimal import Decimal
from typing import Annotated, Literal

from pydantic import BaseModel, Field, StrictInt, StrictStr

from inventory_cost import replay, rupiah

Branch = Literal['prambanan', 'borobudur', 'taman-cibodas']
Number = Annotated[StrictInt, Field(ge=0, le=1_000_000_000)]
Text = Annotated[StrictStr, Field(max_length=300)]


def today():
    return datetime.now(timezone(timedelta(hours=7))).date().isoformat()


def init_documents(db):
    db.execute("""CREATE TABLE IF NOT EXISTS documents(
        id INTEGER PRIMARY KEY, request_id TEXT UNIQUE, branch TEXT, destination TEXT,
        kind TEXT, status TEXT, created TEXT, completed TEXT, actor TEXT,
        amount INTEGER DEFAULT 0, cost INTEGER DEFAULT 0, details TEXT)""")
    if 'doc_id' not in {r['name'] for r in db.execute('PRAGMA table_info(movements)')}:
        db.execute('ALTER TABLE movements ADD COLUMN doc_id INTEGER REFERENCES documents(id)')


class Line(BaseModel):
    product_id: Number
    quantity: Number
    price: Number = 0


class Operation(BaseModel):
    request_id: StrictStr = Field(min_length=12, max_length=100)
    kind: Literal['pack', 'pos', 'delivery', 'transfer', 'count', 'refund']
    lines: list[Line] = Field(min_length=1, max_length=100)
    name: Text = ''
    weight: Number = 0
    loss: Number = 0
    expected: Number | None = None
    note: Text = ''
    destination: Branch | None = None
    payment: Literal['Tunai', 'QRIS', 'Transfer', 'COD'] | None = None
    cash: Number | None = None
    phone: Text = ''
    address: Text = ''
    lat: float | None = Field(default=None, ge=-90, le=90)
    lon: float | None = Field(default=None, ge=-180, le=180)
    invoice: Number | None = None
    damaged: bool = False


def product(db, branch, pid):
    p = db.execute('SELECT * FROM products WHERE branch=? AND id=?', (branch, pid)).fetchone()
    if not p or not db.execute('SELECT 1 FROM cost_baselines WHERE product_id=?', (pid,)).fetchone():
        raise ValueError('Periksa cabang dan modal awal barang.')
    return p


def move(db, doc, pid, reason, qty, note, incoming_cost=None):
    if qty <= 0 or qty > 1_000_000_000:
        raise ValueError('Jumlah tidak valid.')
    if db.execute('SELECT 1 FROM movements WHERE product_id=? AND date>?', (pid, today())).fetchone():
        raise ValueError('Periksa transaksi bertanggal mendatang terlebih dahulu.')
    kind = 'out' if incoming_cost is None else 'in'
    cur = db.execute("""INSERT INTO movements(product_id,kind,quantity,date,note,unit_price,reason,total_cost,doc_id)
                        VALUES(?,?,?,?,?,0,?,?,?)""",
                     (pid, kind, qty, today(), note, reason, incoming_cost, doc))
    _, rows = replay(db, pid)
    return rows[cur.lastrowid]['cost']


def receive(db, branch, doc, item, reason, qty, cost):
    p = db.execute('SELECT * FROM products WHERE name=? AND branch=?', (item['name'], branch)).fetchone()
    if p:
        if any(p[k] != item[k] for k in ('unit', 'is_raw', 'weight_g')):
            raise ValueError('Nama barang sudah dipakai untuk varian berbeda.')
        pid = product(db, branch, p['id'])['id']
        if reason == 'pack':
            db.execute('UPDATE products SET sell_price=? WHERE id=?', (item['price'], pid))
    else:
        pid = db.execute("""INSERT INTO products(name,unit,branch,category,initial_stock,is_raw,weight_g,sell_price)
                            VALUES(?,?,?,?,0,?,?,?)""",
                         (item['name'], item['unit'], branch, item['category'], item['is_raw'],
                          item['weight_g'], item['price'])).lastrowid
        db.execute('INSERT INTO cost_baselines(product_id,anchor_id,quantity,unit_cost,start_date) VALUES(?,0,0,0,?)',
                   (pid, today()))
    move(db, doc, pid, reason, qty, f'#{doc}', cost)


def document(db, branch, doc):
    row = db.execute('SELECT * FROM documents WHERE id=? AND (branch=? OR destination=?)',
                     (doc, branch, branch)).fetchone()
    if not row:
        raise ValueError('Dokumen tidak ditemukan.')
    return unpack(row)


def unpack(row):
    data = dict(row)
    data.pop('request_id')
    data.update(json.loads(data.pop('details')))
    return data


def submit(db, branch, actor, op):
    prev = db.execute('SELECT id FROM documents WHERE request_id=?', (op.request_id,)).fetchone()
    if prev:
        prior = document(db, branch, prev['id'])
        if prior['branch'] != branch or prior['actor'] != actor or prior['kind'] != op.kind:
            raise ValueError('ID permintaan sudah terpakai.')
        return prior
    kind = op.kind
    if kind not in ('pos', 'delivery') and len(op.lines) != 1:
        raise ValueError('Pilih satu barang.')
    if len({l.product_id for l in op.lines}) != len(op.lines):
        raise ValueError('Gabungkan barang yang sama.')
    dest = op.destination if kind == 'transfer' else None
    doc = db.execute("""INSERT INTO documents(request_id,branch,destination,kind,created,actor)
                        VALUES(?,?,?,?,?,?)""", (op.request_id, branch, dest, kind, today(), actor)).lastrowid
    details = {'note': op.note, 'items': []}
    status = 'done'
    amount = cost = 0
    for line in op.lines:
        pid, qty = line.product_id, line.quantity
        p = product(db, branch, pid)
        item = {k: p[k] for k in ('name', 'unit', 'weight_g', 'is_raw', 'category')}
        item.update(product_id=pid, quantity=qty, price=line.price)
        details['items'].append(item)
        if kind == 'pack':
            if not p['is_raw'] or not op.weight or not qty or not line.price or not op.name.strip():
                raise ValueError('Lengkapi bahan, varian, isi, jumlah dan harga jual.')
            grams = qty * op.weight
            cost = move(db, doc, pid, kind, grams, f'Kemas {op.name} × {qty}')
            if op.loss:
                move(db, doc, pid, 'loss', op.loss, 'Susut pengemasan')
            details.update(source=p['name'], grams=grams, loss=op.loss)
            item.update(name=op.name.strip(), unit='bungkus', is_raw=0, weight_g=op.weight)
            receive(db, branch, doc, item, kind, qty, cost)
        elif kind == 'count':
            balance, _ = replay(db, pid)
            if balance['quantity'] != op.expected:
                raise ValueError('Stok berubah. Muat ulang dan hitung kembali.')
            diff = qty - op.expected
            if not diff or not op.note.strip():
                raise ValueError('Isi alasan dan jumlah fisik yang berbeda.')
            if diff > 0 and not op.expected and not line.price:
                raise ValueError('Isi total modal barang yang ditemukan.')
            value = rupiah(balance['value'] * diff / op.expected) if op.expected else line.price
            move(db, doc, pid, kind, abs(diff), op.note, value if diff > 0 else None)
            details.update(before=op.expected)
        elif kind == 'transfer':
            if not dest or dest == branch:
                raise ValueError('Pilih cabang lain.')
            item['price'] = p['sell_price']
            cost = move(db, doc, pid, kind, qty, f'Kirim ke {dest}')
            status = 'sent'
        elif kind == 'refund':
            original = document(db, branch, op.invoice)
            if original['kind'] not in ('pos','delivery') or original['status'] != 'done':
                raise ValueError('Nota belum selesai.')
            sold = next((x for x in original['items'] if x['product_id'] == pid), None)
            if not sold or not qty or qty + sold.get('returned', 0) > sold['quantity']:
                raise ValueError('Jumlah retur melebihi sisa pembelian.')
            returned = sold.get('returned', 0) + qty
            portion = rupiah(Decimal(sold['cost']) * returned / sold['quantity'])
            cost = sold.get('returned_cost', 0) - portion
            sold.update(returned=returned, returned_cost=portion)
            db.execute("UPDATE documents SET details=json_set(details,'$.items',json(?)) WHERE id=?",
                       (json.dumps(original['items']), op.invoice))
            amount = -qty * sold['price']
            item.update(price=sold['price'], name=sold['name'])
            details.update(invoice=op.invoice, damaged=op.damaged)
            if not op.damaged:
                move(db, doc, pid, kind, qty, f'Retur #{op.invoice}', -cost)
        else:
            if p['is_raw'] or not line.price:
                raise ValueError('Pilih kemasan siap jual dengan harga positif.')
            item['cost'] = move(db, doc, pid, kind, qty, f'Nota #{doc}')
            cost += item['cost']
            amount += qty * line.price
            if amount > 1_000_000_000:
                raise ValueError('Total transaksi melebihi batas.')
    if kind in ('pos','delivery'):
        if not op.payment or (kind == 'pos' and op.payment == 'COD'):
            raise ValueError('Periksa metode pembayaran.')
        if op.payment == 'Tunai' and (op.cash or 0) < amount:
            raise ValueError('Uang tunai kurang.')
        details.update(payment=op.payment, cash=op.cash, name=op.name.strip())
        if kind == 'delivery':
            if not all(v.strip() for v in (op.name, op.phone, op.address)) or (op.lat is None) != (op.lon is None):
                raise ValueError('Lengkapi penerima, nomor telepon dan alamat.')
            details.update(phone=op.phone, address=op.address, lat=op.lat, lon=op.lon)
            status = 'sent'
    db.execute('UPDATE documents SET status=?,completed=?,amount=?,cost=?,details=? WHERE id=?',
               (status, today() if status == 'done' else None, amount, cost, json.dumps(details), doc))
    return document(db, branch, doc)


def finish(db, branch, actor, doc, cancel):
    data = document(db, branch, doc)
    if data['status'] != 'sent' or branch != (data['destination'] or data['branch']):
        raise ValueError('Periksa status dokumen dan cabang penerima.')
    if cancel:
        for item in data['items']:
            move(db, doc, item['product_id'], 'back', item['quantity'], f'Kembali #{doc}', item.get('cost', data['cost']))
    elif data['kind'] == 'transfer':
        item = data['items'][0]
        receive(db, branch, doc, item, 'transfer', item['quantity'], data['cost'])
    db.execute("""UPDATE documents SET status=?,completed=?,details=json_set(details,'$.confirmed_by',?) WHERE id=?""",
               ('cancelled' if cancel else 'done', today(), actor, doc))
    return document(db, branch, doc)
