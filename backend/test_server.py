# StockTests memeriksa validasi dan pembatalan perubahan saat stok menjadi negatif.
# HttpApiTests memakai TestClient dan SQLite sementara untuk menguji rute FastAPI.
# Cari test_login_and_roles() untuk hak akses dan test_pack_sell_deliver_transfer_and_count()
# untuk alur dari pengemasan hingga stok opname.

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
            db.execute('INSERT INTO products(branch,name,unit,initial_stock) VALUES(?,?,?,?)',('prambanan','Keripik','bungkus',10))
            db.execute('INSERT INTO movements(product_id,kind,quantity,date,note) VALUES(?,?,?,?,?)',(1,'in',5,'2026-12-11',''))
            db.execute('INSERT INTO movements(product_id,kind,quantity,date,note) VALUES(?,?,?,?,?)',(1,'out',12,'2026-12-11',''))
            self.assertEqual(server.products(db, 'prambanan')[0]['stock'],3)
        with self.assertRaises(ValueError):
            with server.connect() as db:
                db.execute('DELETE FROM movements WHERE kind=?',('in',));server.ensure_stocks(db, 'prambanan')
        with server.connect() as db: self.assertEqual(server.products(db, 'prambanan')[0]['stock'],3)
    def test_validation(self):
        with self.assertRaises(ValueError): server.validate_movement({'product_id':1,'kind':'out','quantity':0,'date':'2026-12-11'})
        with self.assertRaises(ValueError): server.validate_product({'name':'','unit':'pcs','initial_stock':0})



class HttpApiTests(unittest.TestCase):
    def setUp(self):
        from fastapi.testclient import TestClient
        self.temp = tempfile.TemporaryDirectory()
        server.DB = os.path.join(self.temp.name, 'api.db')
        self.client = TestClient(server.app, headers={'X-Branch': 'prambanan'})
        self.client.__enter__()
        server.auth.create_user('owner', 'password-demo-123', 'owner', first_owner=True)
        login = self.client.post('/auth/login', json={'username': 'owner', 'password': 'password-demo-123'})
        self.client.headers['Authorization'] = 'Bearer ' + login.json()['token']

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

    def test_login_and_roles(self):
        self.client.headers.pop('Authorization')
        self.assertEqual(self.client.get('/products').status_code, 401)
        self.assertEqual(self.client.post('/auth/login', json={'username': 'owner', 'password': 'salah'}).status_code, 401)
        owner = self.client.post('/auth/login', json={'username': 'owner', 'password': 'password-demo-123'}).json()
        self.client.headers['Authorization'] = 'Bearer ' + owner['token']
        self.assertEqual(self.client.post('/users', json={'branch': 'prambanan', 'username': 'staff', 'password': 'password-staff-123'}).status_code, 200)
        self.assertEqual(self.client.get('/users').status_code, 200)
        staff = self.client.post('/auth/login', json={'username': 'staff', 'password': 'password-staff-123'}).json()
        self.assertEqual(staff['role'], 'staff')
        self.client.headers['Authorization'] = 'Bearer ' + staff['token']
        self.assertEqual(self.client.get('/users').status_code, 403)
        self.assertEqual(self.client.post('/users', json={'branch': 'prambanan', 'username': 'xstaff', 'password': 'password-staff-123'}).status_code, 403)
        self.assertEqual(self.client.post('/products', json={'name': 'Uji', 'unit': 'pcs', 'initial_stock': 1, 'initial_cost': 3000}).status_code, 200)
        self.assertEqual(self.client.get('/products').status_code, 200)
        product_id = self.client.get('/products').json()[0]['id']
        self.assertEqual(self.client.put(f'/products/{product_id}', json={'name': 'Uji Baru', 'unit': 'pcs', 'initial_stock': 1}).status_code, 200)
        movement = {'product_id': product_id, 'kind': 'out', 'quantity': 1, 'date': server.today(), 'note': '', 'unit_price': 5000, 'reason': 'sale'}
        self.assertEqual(self.client.post('/movements', json=movement).status_code, 200)
        movement_id = self.client.get('/movements').json()[0]['id']
        self.assertEqual(self.client.put(f'/movements/{movement_id}', json=movement).status_code, 200)
        self.assertEqual(self.client.delete(f'/movements/{movement_id}').status_code, 200)
        self.assertEqual(self.client.delete(f'/products/{product_id}').status_code, 200)
        self.assertEqual(self.client.delete('/users/1').status_code, 403)
        self.assertEqual(self.client.post('/auth/logout').status_code, 200)
        self.assertEqual(self.client.get('/products').status_code, 401)
        self.client.headers['Authorization'] = 'Bearer ' + owner['token']
        staff_id = next(user['id'] for user in self.client.get('/users').json() if user['role'] == 'staff')
        self.assertEqual(self.client.delete(f'/users/{staff_id}').status_code, 200)
        self.client.headers['Authorization'] = 'Bearer ' + staff['token']
        self.assertEqual(self.client.get('/products').status_code, 401)

    def test_pack_sell_deliver_transfer_and_count(self):
        c = self.client
        def post(kind, pid, qty, price=0, status=200, **kwargs):
            import uuid
            data = dict(kind=kind, lines=[dict(product_id=pid, quantity=qty, price=price)],
                        request_id=str(uuid.uuid4()))
            data.update(kwargs)
            res = c.post('/documents', json=data)
            self.assertEqual(res.status_code, status, res.text)
            return res.json()
        def items():
            return c.get('/products').json()
        def summary():
            return c.get(f'/summary?start={server.today()}&end={server.today()}').json()
        def act(doc, action='receive', status=200):
            res = c.post(f"/documents/{doc['id']}/{action}")
            self.assertEqual(res.status_code, status, res.text)
        self.assertEqual(c.post('/products',json=dict(name='Koro', unit='g', is_raw=True,
            initial_stock=1500, initial_total=48750)).status_code,200)
        raw = items()[0]['id']
        purchase = dict(product_id=raw, kind='in', quantity=500, date=server.today(), reason='purchase', total_cost=16250)
        self.assertEqual(c.post('/movements',json=purchase).status_code,200)
        self.assertEqual(items()[0]['cost_per_kg'],32500)
        post('pos',raw,1,100,status=400,payment='QRIS')
        post('pack',raw,21,5000,status=400,name='Koro 100 g',weight=100)
        post('pack',raw,10,5000,name='Koro 100 g',weight=100,loss=10)
        self.assertEqual(c.delete('/movements/1').status_code,400)
        self.assertEqual(items()[0]['stock'],990)
        pack = items()[1]
        self.assertEqual((pack['stock'],pack['average_cost'],pack['sell_price']),(10,3250,5000))
        pid = pack['id']
        post('pack',raw,1,8000,name='Koro 250 g',weight=250)
        lines=[dict(product_id=pid,quantity=3,price=5000),dict(product_id=items()[2]['id'],quantity=2,price=8000)]
        post('pos',pid,1,status=400,lines=lines,payment='QRIS')
        self.assertEqual(items()[1]['stock'],10)
        lines[1]['quantity']=1
        sale = post('pos',pid,1,lines=lines,payment='Tunai',cash=25000,request_id='one-checkout-only')
        self.assertEqual(post('pos',pid,1,lines=lines,payment='Tunai',cash=25000,request_id='one-checkout-only')['id'],sale['id'])
        self.assertEqual(summary()['sales'],23000)
        self.assertEqual(summary()['hpp'],17875)
        post('refund',pid,1,invoice=sale['id'])
        post('refund',pid,3,status=400,invoice=sale['id'])
        self.assertEqual(items()[1]['stock'],8)
        self.assertEqual(summary()['sales'],18000)
        delivery=dict(name='Uji',phone='08',address='Toko',lat=-6.2,lon=106.5)
        sent=post('delivery',pid,2,5000,payment='COD',**delivery)
        self.assertEqual(summary()['sales'],18000)
        act(sent)
        act(sent,status=400)
        self.assertEqual(summary()['sales'],28000)
        act(post('delivery',pid,1,5000,payment='Transfer',**delivery),'cancel')
        self.assertEqual(items()[1]['stock'],6)
        transfer=post('transfer',pid,2,destination='borobudur')
        act(transfer,status=400)
        c.headers['X-Branch']='borobudur'
        self.assertEqual(len(c.get('/documents').json()),1)
        act(transfer)
        self.assertEqual(items()[0]['average_cost'],3250)
        self.assertEqual(summary()['sales'],0)
        c.headers['X-Branch']='prambanan'
        post('count',pid,3,status=400,expected=5,note='selisih')
        post('count',pid,3,expected=4,note='selisih')
        self.assertEqual(items()[1]['stock'],3)
        self.assertEqual(summary()['purchases'],16250)

    def test_category_and_minimum_by_branch(self):
        c = self.client
        item = dict(name='Koro', unit='bungkus', initial_stock=4, initial_cost=2000)
        for value in [-1, True, 1.5, 1000000001]:
            self.assertEqual(c.post('/products', json=dict(item, min_stock=value)).status_code, 400)
        self.assertEqual(c.post('/products', json=dict(item, category='a'*41)).status_code, 400)
        self.assertEqual(c.post('/products', json=dict(item, category=' Kacang ', min_stock=4)).status_code, 200)
        other = {'X-Branch':'borobudur'}
        self.assertEqual(c.post('/products', headers=other, json=item).status_code, 200)
        server.init()
        first = c.get('/products').json()[0]
        self.assertEqual((first['category'], first['min_stock']), ('Kacang', 4))
        path = f"/products/{first['id']}"
        self.assertEqual(c.put(path, json=dict(item, category='Snack', min_stock=2)).status_code, 200)
        self.assertEqual(c.put(path, json=item).status_code, 200)
        edited = c.get('/products').json()[0]
        self.assertEqual((edited['category'], edited['min_stock'], edited['stock'], edited['average_cost']),
                         ('Snack', 2, 4, 2000))
        second = c.get('/products', headers=other).json()[0]
        self.assertEqual((second['category'], second['min_stock']), ('', 0))

    def test_branches_and_staff_transfer(self):
        c = self.client
        owner = c.headers['Authorization']
        product = dict(name='Keripik', unit='pcs', initial_stock=5, initial_cost=2000)
        self.assertEqual(c.post('/products', json=product).status_code, 200)
        self.assertEqual(c.post('/products', json=product).status_code, 400)
        pid = c.get('/products').json()[0]['id']
        today = server.today()
        sale = dict(product_id=pid, kind='out', quantity=2, date=today, unit_price=5000, reason='sale')
        self.assertEqual(c.post('/movements', json=sale).status_code, 200)
        mid = c.get('/movements').json()[0]['id']
        summary = f'/summary?start={today}&end={today}'
        self.assertEqual(c.get(summary).json()['profit'], 6000)
        c.headers['X-Branch'] = 'borobudur'
        self.assertEqual(c.get('/products').json(), [])
        self.assertEqual(c.get('/movements').json(), [])
        self.assertEqual(c.get(summary).json()['profit'], 0)
        self.assertEqual(c.post('/products', json=dict(product, initial_cost=4000)).status_code, 200)
        self.assertEqual(c.get('/products').json()[0]['average_cost'], 4000)
        staff = dict(username='staff', password='password-staff-123')
        self.assertEqual(c.post('/users', json=dict(staff, branch='borobudur')).status_code, 200)
        uid = next(u['id'] for u in c.get('/users').json() if u['role'] == 'staff')
        token = c.post('/auth/login', json=staff).json()['token']
        c.headers['Authorization'] = 'Bearer ' + token
        self.assertEqual(c.get('/auth/me').json()['branch'], 'borobudur')
        self.assertEqual(c.put(f'/users/{uid}/branch', json={'branch':'prambanan'}).status_code, 403)
        for path in ['/products', '/movements', summary]:
            self.assertEqual(c.get(path, headers={'X-Branch':'prambanan'}).status_code, 403)
        self.assertEqual(c.post('/movements', json=sale).status_code, 400)
        self.assertEqual(c.put(f'/movements/{mid}', json=sale).status_code, 400)
        self.assertEqual(c.delete(f'/movements/{mid}').status_code, 400)
        self.assertEqual(c.put(f'/products/{pid}', json=product).status_code, 400)
        self.assertEqual(c.delete(f'/products/{pid}').status_code, 400)
        c.headers['Authorization'] = owner
        self.assertEqual(c.put(f'/users/{uid}/branch', json={'branch':'taman-cibodas'}).status_code, 200)
        self.assertEqual(c.get('/auth/me', headers={'Authorization':'Bearer '+token}).status_code, 401)
        self.assertEqual(c.post('/auth/login', json=staff).json()['branch'], 'taman-cibodas')
        self.assertEqual(c.get('/products', headers={'X-Branch':'taman-cibodas'}).json(), [])
        self.assertEqual(c.get('/products', headers={'X-Branch':'asing'}).status_code, 400)
        del c.headers['X-Branch']
        self.assertEqual(c.post('/products', json=product).status_code, 400)
        c.headers['X-Branch'] = 'prambanan'
        self.assertEqual(c.get('/products').json()[0]['stock'], 3)
        self.assertEqual(c.get(summary).json()['profit'], 6000)

    def test_failed_login_is_temporarily_limited(self):
        self.client.headers.pop('Authorization')
        for _ in range(5):
            self.assertEqual(self.client.post('/auth/login', json={'username': 'owner', 'password': 'salah'}).status_code, 401)
        self.assertEqual(self.client.post('/auth/login', json={'username': 'owner', 'password': 'password-demo-123'}).status_code, 401)
        with server.connect() as db:
            db.execute('UPDATE login_attempts SET locked_until=1')
        self.assertEqual(self.client.post('/auth/login', json={'username': 'owner', 'password': 'password-demo-123'}).status_code, 200)

    def test_password_changes_and_session_revocation(self):
        owner_token = self.client.headers['Authorization']
        second_owner = self.client.post('/auth/login', json={'username': 'owner', 'password': 'password-demo-123'}).json()['token']
        self.assertEqual(self.client.post('/users', json={'branch': 'prambanan', 'username': 'staff', 'password': 'password-staff-123'}).status_code, 200)
        staff_id = next(u['id'] for u in self.client.get('/users').json() if u['role'] == 'staff')
        staff_token = self.client.post('/auth/login', json={'username': 'staff', 'password': 'password-staff-123'}).json()['token']
        self.assertEqual(self.client.get('/auth/me').json()['role'], 'owner')
        self.assertEqual(self.client.put('/auth/password', json={'current_password': 'salah', 'password': 'password-baru-123'}).status_code, 400)
        self.assertEqual(self.client.put('/auth/password', json={'current_password': 'password-demo-123', 'password': 'pendek'}).status_code, 400)
        self.assertEqual(self.client.put('/auth/password', json={'current_password': 'password-demo-123', 'password': 'password-baru-123'}).status_code, 200)
        self.assertEqual(self.client.get('/auth/me').status_code, 200)
        self.client.headers['Authorization'] = 'Bearer ' + second_owner
        self.assertEqual(self.client.get('/auth/me').status_code, 401)
        self.client.headers['Authorization'] = 'Bearer ' + staff_token
        self.assertEqual(self.client.put(f'/users/{staff_id}/password', json={'password': 'password-baru-staff'}).status_code, 403)
        self.assertEqual(self.client.put('/auth/password', json={'current_password': 'password-staff-123', 'password': 'password-baru-staff'}).status_code, 403)
        self.client.headers['Authorization'] = owner_token
        self.assertEqual(self.client.put('/users/1/password', json={'password': 'password-baru-123'}).status_code, 400)
        self.assertEqual(self.client.put(f'/users/{staff_id}/password', json={'password': 'password-baru-staff'}).status_code, 200)
        self.client.headers['Authorization'] = 'Bearer ' + staff_token
        self.assertEqual(self.client.get('/products').status_code, 401)
        self.assertEqual(self.client.post('/auth/login', json={'username': 'staff', 'password': 'password-staff-123'}).status_code, 401)
        self.assertEqual(self.client.post('/auth/login', json={'username': 'staff', 'password': 'password-baru-staff'}).status_code, 200)

    def test_existing_stock_survives_auth_setup(self):
        self.assertEqual(self.client.post('/products', json={'name': 'Keripik', 'unit': 'pcs', 'initial_stock': 8, 'initial_cost': 3000}).status_code, 200)
        server.auth.init()
        self.assertEqual(self.client.get('/products').json()[0]['stock'], 8)
        with server.connect() as db:
            self.assertNotIn('password-demo-123', db.execute('SELECT password_hash FROM users WHERE username=?', ('owner',)).fetchone()[0])

    def test_crud_and_stock_guard(self):
        self.assertEqual(self.request('POST', '/products',
            {'name': 'Keripik', 'unit': 'bungkus', 'initial_stock': 10, 'initial_cost': 3000})[0], 200)
        product = self.request('GET', '/products')[1][0]
        product_id = product['id']
        movement = {'product_id': product_id, 'kind': 'out', 'quantity': 4,
                    'date': server.today(), 'note': 'uji', 'unit_price': 5000, 'reason': 'sale'}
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
