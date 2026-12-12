import os, tempfile, unittest
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
import server

class StockTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory(); server.DB=os.path.join(self.temp.name,'test.db');server.init()
    def tearDown(self): self.temp.cleanup()
    def test_stock_and_rollback(self):
        with server.connect() as db:
            db.execute('INSERT INTO products(name,unit,initial_stock) VALUES(?,?,?)',('Keripik','bungkus',10))
            db.execute('INSERT INTO movements(product_id,kind,quantity,date,note) VALUES(?,?,?,?,?)',(1,'in',5,'2026-12-11',''))
            db.execute('INSERT INTO movements(product_id,kind,quantity,date,note) VALUES(?,?,?,?,?)',(1,'out',12,'2026-12-11',''))
            self.assertEqual(server.products(db)[0]['stock'],3)
        with self.assertRaises(ValueError):
            with server.connect() as db:
                db.execute('DELETE FROM movements WHERE kind=?',('in',));server.ensure_stocks(db)
        with server.connect() as db: self.assertEqual(server.products(db)[0]['stock'],3)
    def test_validation(self):
        with self.assertRaises(ValueError): server.validate_movement({'product_id':1,'kind':'out','quantity':0,'date':'2026-12-11'})
        with self.assertRaises(ValueError): server.validate_product({'name':'','unit':'pcs','initial_stock':0})



class HttpApiTests(unittest.TestCase):
    def setUp(self):
        from fastapi.testclient import TestClient
        self.temp = tempfile.TemporaryDirectory()
        server.DB = os.path.join(self.temp.name, 'api.db')
        self.client = TestClient(server.app)
        self.client.__enter__()

    def tearDown(self):
        self.client.__exit__(None, None, None)
        self.temp.cleanup()

    def request(self, method, path, data=None):
        response = self.client.request(method, path, json=data)
        return response.status_code, response.json()

    def test_validation_and_api_docs(self):
        self.assertEqual(self.request('GET', '/health'), (200, {'ok': True}))
        self.assertEqual(self.request('GET', '/openapi.json')[0], 200)
        for payload in [
            {'name': ' ', 'unit': 'pcs', 'initial_stock': 1},
            {'name': 'Keripik', 'unit': 'pcs', 'initial_stock': True},
            {'name': 'Keripik', 'unit': 'pcs', 'initial_stock': -1},
        ]:
            status, result = self.request('POST', '/products', payload)
            self.assertEqual(status, 400)
            self.assertIn('error', result)
        response = self.client.options('/products', headers={
            'Origin': 'http://localhost:19091',
            'Access-Control-Request-Method': 'POST',
            'Access-Control-Request-Headers': 'content-type',
        })
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.headers['access-control-allow-origin'], '*')

    def test_crud_and_stock_guard(self):
        self.assertEqual(self.request('POST', '/products',
            {'name': 'Keripik', 'unit': 'bungkus', 'initial_stock': 10})[0], 200)
        product = self.request('GET', '/products')[1][0]
        product_id = product['id']
        movement = {'product_id': product_id, 'kind': 'out', 'quantity': 4,
                    'date': '2026-12-12', 'note': 'uji'}
        self.assertEqual(self.request('POST', '/movements', movement)[0], 200)
        self.assertEqual(self.request('GET', '/products')[1][0]['stock'], 6)
        movement_id = self.request('GET', '/movements')[1][0]['id']
        movement['quantity'] = 11
        self.assertEqual(self.request('PUT', f'/movements/{movement_id}', movement)[0], 400)
        self.assertEqual(self.request('GET', '/products')[1][0]['stock'], 6)
        self.assertEqual(self.request('DELETE', f'/products/{product_id}')[0], 400)
        movement['quantity'] = 3
        self.assertEqual(self.request('PUT', f'/movements/{movement_id}', movement)[0], 200)
        self.assertEqual(self.request('GET', '/products')[1][0]['stock'], 7)
        self.assertEqual(self.request('DELETE', f'/movements/{movement_id}')[0], 200)
        self.assertEqual(self.request('GET', '/products')[1][0]['stock'], 10)
        self.assertEqual(self.request('DELETE', f'/products/{product_id}')[0], 200)
        self.assertEqual(self.request('GET', '/products')[1], [])

if __name__ == '__main__':
    unittest.main()
