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
        self.assertEqual(self.client.post('/users', json={'username': 'staff', 'password': 'password-staff-123'}).status_code, 200)
        self.assertEqual(self.client.get('/users').status_code, 200)
        staff = self.client.post('/auth/login', json={'username': 'staff', 'password': 'password-staff-123'}).json()
        self.assertEqual(staff['role'], 'staff')
        self.client.headers['Authorization'] = 'Bearer ' + staff['token']
        self.assertEqual(self.client.get('/users').status_code, 403)
        self.assertEqual(self.client.post('/users', json={'username': 'xstaff', 'password': 'password-staff-123'}).status_code, 403)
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
        self.assertEqual(self.client.post('/users', json={'username': 'staff', 'password': 'password-staff-123'}).status_code, 200)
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
