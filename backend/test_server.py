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
        from threading import Thread
        self.temp = tempfile.TemporaryDirectory()
        server.DB = os.path.join(self.temp.name, 'api.db')
        server.init()
        self.http = server.ThreadingHTTPServer(('127.0.0.1', 0), server.Handler)
        self.thread = Thread(target=self.http.serve_forever, daemon=True)
        self.thread.start()
        self.base = f'http://127.0.0.1:{self.http.server_port}'

    def tearDown(self):
        self.http.shutdown()
        self.http.server_close()
        self.thread.join()
        self.temp.cleanup()

    def request(self, method, path, data=None):
        import json
        from urllib.request import Request, urlopen
        from urllib.error import HTTPError
        payload = None if data is None else json.dumps(data).encode('utf-8')
        req = Request(self.base + path, data=payload, method=method,
                      headers={'Content-Type': 'application/json'})
        try:
            with urlopen(req, timeout=5) as response:
                return response.status, json.load(response)
        except HTTPError as error:
            return error.code, json.load(error)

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
