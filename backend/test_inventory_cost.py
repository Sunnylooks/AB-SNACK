# CostTests membuat database sementara dengan format lama untuk menguji
# pembaruan skema tanpa kehilangan riwayat. Skenario lain memeriksa modal
# rata-rata, pembulatan HPP, barang rusak, dan penjualan di bawah modal.

import os
import sqlite3
import tempfile
import unittest
import gc
from pathlib import Path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parent))
import server
from fastapi.testclient import TestClient


class CostTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        server.DB = os.path.join(self.temp.name, 'old.db')
        with sqlite3.connect(server.DB) as db:
            db.executescript('''
                CREATE TABLE products(id INTEGER PRIMARY KEY, name TEXT NOT NULL COLLATE NOCASE UNIQUE, unit TEXT NOT NULL, initial_stock INTEGER NOT NULL CHECK(initial_stock>=0));
                CREATE TABLE movements(id INTEGER PRIMARY KEY, product_id INTEGER NOT NULL REFERENCES products(id), kind TEXT NOT NULL CHECK(kind IN ('in','out')), quantity INTEGER NOT NULL CHECK(quantity>0), date TEXT NOT NULL, note TEXT NOT NULL DEFAULT '');
                INSERT INTO products VALUES(1,'Keripik','bungkus',15);
                INSERT INTO movements VALUES(1,1,'in',5,'2020-01-01','lama');
            ''')
        db.close()
        self.client = TestClient(server.app, headers={'X-Branch': 'prambanan'})
        self.client.__enter__()
        server.auth.create_user('owner', 'password-demo-123', 'owner', first_owner=True)
        token = self.client.post('/auth/login', json={'username': 'owner', 'password': 'password-demo-123'}).json()['token']
        self.client.headers['Authorization'] = 'Bearer ' + token

    def tearDown(self):
        self.client.__exit__(None, None, None)
        gc.collect()
        self.temp.cleanup()

    def test_upgrade_priced_stock_and_staff(self):
        server.DB = os.path.join(self.temp.name, 'priced.db')
        with server.connect() as db:
            db.executescript("""
                CREATE TABLE products(id INTEGER PRIMARY KEY, name TEXT UNIQUE, unit TEXT, initial_stock INTEGER);
                CREATE TABLE movements(id INTEGER PRIMARY KEY, product_id INTEGER REFERENCES products(id), kind TEXT, quantity INTEGER, date TEXT, note TEXT);
            """)
            server.init_cost_schema(db)
            db.executescript("""
                INSERT INTO products VALUES(2,'Bakpia','pcs',10);
                INSERT INTO cost_baselines(product_id,anchor_id,quantity,unit_cost,start_date) VALUES(2,0,10,2000,'2020-01-01');
                INSERT INTO movements(id,product_id,kind,quantity,date,note,unit_price,reason) VALUES(2,2,'out',2,'2020-01-02','',5000,'sale');
                CREATE TABLE users(id INTEGER PRIMARY KEY, username TEXT UNIQUE, password_hash TEXT, role TEXT);
                INSERT INTO users VALUES(1,'lama','unused','staff');
            """)
        for _ in range(2):
            server.init()
            server.auth.init()
        with server.connect() as db:
            product = server.products(db, 'prambanan')[0]
            self.assertEqual((product['stock'], product['average_cost']), (8, 2000))
            self.assertEqual(server.movements(db, 'prambanan')[0]['profit'], 6000)
            self.assertEqual(db.execute('SELECT branch FROM users').fetchone()[0], 'prambanan')
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])

    def test_legacy_data_average_cost_and_history_safety(self):
        server.init()  # Migrasi aman untuk database yang sudah pernah diperbarui.
        product = self.client.get('/products').json()[0]
        self.assertEqual((product['stock'], product['cost_initialized']), (20, False))
        self.assertEqual(product['branch'], 'prambanan')
        self.assertEqual(self.client.post('/products/1/initial-cost', headers={'X-Branch':'borobudur'},
                                         json={'unit_cost': 3000, 'expected_stock': 20}).status_code, 400)
        old = self.client.get('/movements').json()[0]
        self.assertEqual((old['note'], old['unit_price'], old['costed']), ('lama', None, False))
        self.assertEqual(self.client.post('/products/1/initial-cost', json={'unit_cost': 3000, 'expected_stock': 19}).status_code, 400)
        self.assertEqual(self.client.post('/products/1/initial-cost', json={'unit_cost': 3000, 'expected_stock': 20}).status_code, 200)
        self.assertEqual(self.client.delete('/movements/1').status_code, 400)
        self.assertEqual(self.client.put('/products/1', json={'name': 'Keripik', 'unit': 'kg', 'initial_stock': 15}).status_code, 400)
        today = server.today()
        purchase = {'product_id': 1, 'kind': 'in', 'quantity': 10, 'date': today, 'note': '', 'unit_price': 4500, 'reason': 'purchase'}
        sale = {'product_id': 1, 'kind': 'out', 'quantity': 10, 'date': today, 'note': '', 'unit_price': 5000, 'reason': 'sale'}
        self.assertEqual(self.client.post('/movements', json=purchase).status_code, 200)
        self.assertEqual(self.client.post('/movements', json=sale).status_code, 200)
        product = self.client.get('/products').json()[0]
        self.assertEqual((product['stock'], product['average_cost']), (20, 3500))
        rows = self.client.get('/movements').json()
        sale_row = next(r for r in rows if r['reason'] == 'sale')
        self.assertEqual((sale_row['total'], sale_row['hpp'], sale_row['profit']), (50000, 35000, 15000))
        summary = self.client.get(f'/summary?start=2020-01-01&end={today}').json()
        self.assertEqual(summary, {'purchases': 45000, 'sales': 50000, 'hpp': 35000, 'profit': 15000, 'unpriced_count': 1})
        purchase_id = next(r['id'] for r in rows if r['reason'] == 'purchase')
        purchase['unit_price'] = 6000
        self.assertEqual(self.client.put(f'/movements/{purchase_id}', json=purchase).status_code, 200)
        changed = self.client.get(f'/summary?start={today}&end={today}').json()
        self.assertEqual((changed['hpp'], changed['profit']), (40000, 10000))
        sale['quantity'] = 25
        self.assertEqual(self.client.put(f"/movements/{sale_row['id']}", json=sale).status_code, 200)
        self.assertEqual(self.client.delete(f'/movements/{purchase_id}').status_code, 400)
        self.assertEqual(self.client.get('/products').json()[0]['stock'], 5)
        invalid = dict(sale, date='2020-01-01', quantity=1)
        self.assertEqual(self.client.post('/movements', json=invalid).status_code, 400)
        self.assertEqual(self.client.get('/products').json()[0]['stock'], 5)

    def test_rounding_damage_and_negative_profit(self):
        today = server.today()
        self.assertEqual(self.client.post('/products', json={'name': 'Kacang', 'unit': 'pcs', 'initial_stock': 3, 'initial_cost': 1}).status_code, 200)
        product_id = next(p['id'] for p in self.client.get('/products').json() if p['name'] == 'Kacang')
        def add(kind, quantity, price, reason):
            return self.client.post('/movements', json={'product_id': product_id, 'kind': kind, 'quantity': quantity, 'date': today, 'note': '', 'unit_price': price, 'reason': reason})
        self.assertEqual(add('in', 2, 2, 'purchase').status_code, 200)
        self.assertEqual(add('out', 3, 1, 'sale').status_code, 200)
        summary = self.client.get(f'/summary?start={today}&end={today}').json()
        self.assertEqual((summary['sales'], summary['hpp'], summary['profit']), (3, 4, -1))
        self.assertEqual(add('out', 2, 0, 'damaged').status_code, 200)
        summary = self.client.get(f'/summary?start={today}&end={today}').json()
        self.assertEqual((summary['sales'], summary['hpp'], summary['profit']), (3, 4, -1))
        product = next(p for p in self.client.get('/products').json() if p['id'] == product_id)
        self.assertEqual((product['stock'], product['average_cost']), (0, 0))


if __name__ == '__main__':
    unittest.main()
