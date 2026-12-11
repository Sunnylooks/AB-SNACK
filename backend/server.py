import json, os, sqlite3
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from datetime import date

DB = os.environ.get('AB_SNACK_DB', os.path.join(os.path.dirname(__file__), 'stock.db'))

class ClosingConnection(sqlite3.Connection):
    def __exit__(self, exc_type, exc, tb):
        try:
            return super().__exit__(exc_type, exc, tb)
        finally:
            self.close()

def connect():
    db = sqlite3.connect(DB, timeout=10, factory=ClosingConnection)
    db.row_factory = sqlite3.Row
    db.execute('PRAGMA foreign_keys=ON')
    return db

def init():
    with connect() as db:
        db.executescript('''CREATE TABLE IF NOT EXISTS products(id INTEGER PRIMARY KEY, name TEXT NOT NULL COLLATE NOCASE UNIQUE, unit TEXT NOT NULL, initial_stock INTEGER NOT NULL CHECK(initial_stock>=0));
        CREATE TABLE IF NOT EXISTS movements(id INTEGER PRIMARY KEY, product_id INTEGER NOT NULL REFERENCES products(id), kind TEXT NOT NULL CHECK(kind IN ('in','out')), quantity INTEGER NOT NULL CHECK(quantity>0), date TEXT NOT NULL, note TEXT NOT NULL DEFAULT '');''')

def products(db):
    return [dict(r) for r in db.execute('''SELECT p.*, p.initial_stock + COALESCE(SUM(CASE WHEN m.kind='in' THEN m.quantity ELSE -m.quantity END),0) stock FROM products p LEFT JOIN movements m ON m.product_id=p.id GROUP BY p.id ORDER BY p.name''')]

def movements(db):
    return [dict(r) for r in db.execute('''SELECT m.*,p.name,p.unit FROM movements m JOIN products p ON p.id=m.product_id ORDER BY m.date DESC,m.id DESC''')]

def positive(v, allow_zero=False):
    if isinstance(v, bool) or not isinstance(v, int) or v < (0 if allow_zero else 1): raise ValueError('Jumlah harus berupa bilangan bulat yang valid.')
    return v

def validate_product(d):
    name=str(d.get('name','')).strip(); unit=str(d.get('unit','')).strip()
    if not name or not unit: raise ValueError('Nama dan satuan wajib diisi.')
    return name, unit, positive(d.get('initial_stock'), True)

def validate_movement(d):
    product_id=positive(d.get('product_id')); kind=d.get('kind'); quantity=positive(d.get('quantity'))
    if kind not in ('in','out'): raise ValueError('Jenis transaksi tidak valid.')
    day=str(d.get('date',''))
    try: date.fromisoformat(day)
    except ValueError: raise ValueError('Tanggal tidak valid.')
    return product_id, kind, quantity, day, str(d.get('note','')).strip()

def ensure_stocks(db):
    if any(p['stock'] < 0 for p in products(db)): raise ValueError('Perubahan ini membuat stok menjadi negatif.')

class Handler(BaseHTTPRequestHandler):
    def respond(self, code, data):
        body=json.dumps(data, ensure_ascii=False).encode()
        self.send_response(code); self.send_header('Content-Type','application/json; charset=utf-8'); self.send_header('Access-Control-Allow-Origin','*'); self.send_header('Access-Control-Allow-Headers','Content-Type'); self.send_header('Access-Control-Allow-Methods','GET, POST, PUT, DELETE, OPTIONS'); self.send_header('Content-Length',str(len(body))); self.end_headers(); self.wfile.write(body)
    def do_OPTIONS(self): self.respond(200,{})
    def do_GET(self):
        with connect() as db:
            if self.path=='/products': self.respond(200,products(db))
            elif self.path=='/movements': self.respond(200,movements(db))
            elif self.path=='/health': self.respond(200,{'ok':True})
            else: self.respond(404,{'error':'Data tidak ditemukan.'})
    def do_POST(self): self.mutate('POST')
    def do_PUT(self): self.mutate('PUT')
    def do_DELETE(self): self.mutate('DELETE')
    def mutate(self, method):
        try:
            parts=self.path.strip('/').split('/'); resource=parts[0]; item_id=int(parts[1]) if len(parts)==2 else None
            if resource not in ('products','movements') or (method=='POST' and item_id is not None) or (method!='POST' and item_id is None): raise ValueError('Permintaan tidak valid.')
            data=json.loads(self.rfile.read(int(self.headers.get('Content-Length','0'))) or b'{}') if method!='DELETE' else {}
            with connect() as db:
                db.execute('BEGIN IMMEDIATE')
                if resource=='products':
                    if method=='POST': db.execute('INSERT INTO products(name,unit,initial_stock) VALUES(?,?,?)',validate_product(data))
                    elif method=='PUT':
                        if not db.execute('UPDATE products SET name=?,unit=?,initial_stock=? WHERE id=?',(*validate_product(data),item_id)).rowcount: raise ValueError('Barang tidak ditemukan.')
                    else:
                        if db.execute('SELECT 1 FROM movements WHERE product_id=?',(item_id,)).fetchone(): raise ValueError('Barang memiliki riwayat dan tidak dapat dihapus.')
                        if not db.execute('DELETE FROM products WHERE id=?',(item_id,)).rowcount: raise ValueError('Barang tidak ditemukan.')
                else:
                    if method=='POST': db.execute('INSERT INTO movements(product_id,kind,quantity,date,note) VALUES(?,?,?,?,?)',validate_movement(data))
                    elif method=='PUT':
                        if not db.execute('UPDATE movements SET product_id=?,kind=?,quantity=?,date=?,note=? WHERE id=?',(*validate_movement(data),item_id)).rowcount: raise ValueError('Transaksi tidak ditemukan.')
                    elif not db.execute('DELETE FROM movements WHERE id=?',(item_id,)).rowcount: raise ValueError('Transaksi tidak ditemukan.')
                ensure_stocks(db)
            self.respond(200,{'ok':True})
        except (ValueError, sqlite3.IntegrityError, json.JSONDecodeError) as e: self.respond(400,{'error': 'Nama barang sudah digunakan atau data terkait tidak ditemukan.' if isinstance(e,sqlite3.IntegrityError) else str(e)})
        except Exception as e: print(e); self.respond(500,{'error':'Terjadi kesalahan pada server.'})

if __name__=='__main__':
    init(); port=int(os.environ.get('AB_SNACK_PORT','8000')); print(f'AB SNACK API berjalan di port {port}',flush=True); ThreadingHTTPServer(('0.0.0.0',port),Handler).serve_forever()
