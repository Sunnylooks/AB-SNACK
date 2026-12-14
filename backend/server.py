# Pusat rute FastAPI. init() menyiapkan SQLite dan connect() membuka koneksi.
# current_user() memeriksa sesi, active_branch() memeriksa akses cabang,
# dan owner_only() membatasi pengelolaan akun untuk pemilik.
# Cari /products untuk barang, /movements untuk mutasi, dan /summary untuk
# ringkasan penjualan. Rute /documents meneruskan transaksi ke operations.py.

import os, sqlite3
from typing import Literal
from operations import Branch, Operation, today, init_documents, submit, finish, unpack
from contextlib import asynccontextmanager
from fastapi import Header, Depends, FastAPI, HTTPException, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from auth import AuthStore
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field, StrictBool, StrictInt, StrictStr
from datetime import date

from inventory_cost import init_cost_schema, replay, validate_price, validate_date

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
        # Bangun ulang products untuk mengganti UNIQUE(name) tanpa menghapus relasi lama.
        db.execute('PRAGMA foreign_keys=OFF')
        db.execute('BEGIN IMMEDIATE')
        columns = {r['name'] for r in db.execute('PRAGMA table_info(products)')}
        if 'branch' not in columns:
            db.execute('''CREATE TABLE products_new(
                id INTEGER PRIMARY KEY, name TEXT NOT NULL COLLATE NOCASE, unit TEXT NOT NULL,
                initial_stock INTEGER NOT NULL CHECK(initial_stock>=0),
                branch TEXT NOT NULL, UNIQUE(branch,name))''')
            if columns:
                db.execute('''INSERT INTO products_new
                    SELECT id,name,unit,initial_stock,'prambanan' FROM products''')
                db.execute('DROP TABLE products')
            db.execute('ALTER TABLE products_new RENAME TO products')
        if 'is_raw' not in columns:
            db.execute('ALTER TABLE products ADD COLUMN is_raw INTEGER NOT NULL DEFAULT 0')
        if 'category' not in columns:
            db.execute("ALTER TABLE products ADD COLUMN category TEXT NOT NULL DEFAULT ''")
        if 'min_stock' not in columns:
            db.execute('ALTER TABLE products ADD COLUMN min_stock INTEGER NOT NULL DEFAULT 0 CHECK(min_stock>=0)')
        db.execute('''CREATE TABLE IF NOT EXISTS movements(id INTEGER PRIMARY KEY, product_id INTEGER NOT NULL REFERENCES products(id), kind TEXT NOT NULL CHECK(kind IN ('in','out')), quantity INTEGER NOT NULL CHECK(quantity>0), date TEXT NOT NULL, note TEXT NOT NULL DEFAULT '')''')
        for column in ('weight_g', 'sell_price'):
            if column not in columns:
                db.execute(f'ALTER TABLE products ADD COLUMN {column} INTEGER NOT NULL DEFAULT 0')
        init_cost_schema(db)
        init_documents(db)
        if db.execute('PRAGMA foreign_key_check').fetchone():
            raise RuntimeError('Relasi database tidak valid. Migrasi dibatalkan.')

def products(db, branch):
    result = [dict(r) for r in db.execute('''SELECT p.*, p.initial_stock + COALESCE(SUM(CASE WHEN m.kind='in' THEN m.quantity ELSE -m.quantity END),0) stock FROM products p LEFT JOIN movements m ON m.product_id=p.id WHERE p.branch=? GROUP BY p.id ORDER BY p.name''', (branch,))]
    for product in result:
        cost, _ = replay(db, product['id'])
        product['average_cost'] = cost['average_cost'] if cost is not None else None
        product['cost_initialized'] = cost is not None
        product['is_raw'] = bool(product['is_raw'])
        if product['is_raw'] and cost:
            product['cost_per_kg'] = cost['cost_per_kg']
    return result

def movements(db, branch):
    result = [dict(r) for r in db.execute('''SELECT m.*,p.name,p.unit FROM movements m JOIN products p ON p.id=m.product_id WHERE p.branch=? ORDER BY m.date DESC,m.id DESC''', (branch,))]
    costs = {}
    for product_id in {row['product_id'] for row in result}:
        _, priced = replay(db, product_id)
        costs.update(priced)
    locks = {}
    for row in result:
        if row['doc_id']:
            locks[row['product_id']] = True
        row['locked'] = row['product_id'] in locks
        row.update(costs.get(row['id'], {'total': None, 'hpp': None, 'profit': None}))
        row['costed'] = row['id'] in costs
    return result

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

def ensure_stocks(db, branch):
    if any(p['stock'] < 0 for p in products(db, branch)): raise ValueError('Perubahan ini membuat stok menjadi negatif.')

auth = AuthStore(connect)
bearer = HTTPBearer(auto_error=False)

@asynccontextmanager
async def lifespan(app: FastAPI):
    init()
    auth.init()
    yield

app = FastAPI(title="AB SNACK API", lifespan=lifespan)
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])

class LoginInput(BaseModel):
    username: StrictStr
    password: StrictStr

class PasswordInput(BaseModel):
    password: StrictStr

class OwnPasswordInput(PasswordInput):
    current_password: StrictStr


def current_user(credentials: HTTPAuthorizationCredentials = Depends(bearer)):
    user = auth.get_user(credentials.credentials) if credentials else None
    if user is None:
        raise HTTPException(status_code=401, detail='Silakan masuk kembali.')
    return user


def active_branch(user: dict = Depends(current_user), x_branch: Branch = Header()):
    if user['role'] != 'owner' and user['branch'] != x_branch:
        raise HTTPException(status_code=403, detail='Tidak ada akses ke cabang ini.')
    return x_branch


def owner_only(user: dict = Depends(current_user)):
    if user['role'] != 'owner':
        raise HTTPException(status_code=403, detail='Hanya owner yang dapat mengelola akun.')
    return user


@app.exception_handler(HTTPException)
async def http_error(request: Request, exc: HTTPException):
    return JSONResponse(status_code=exc.status_code, content={'error': exc.detail})


@app.post('/auth/login')
def login(data: LoginInput):
    if len(data.password.encode('utf-8')) > 256 or len(data.username) > 40:
        raise HTTPException(status_code=401, detail='Username atau password salah. Setelah 5 percobaan gagal, tunggu 5 menit.')
    session = auth.login(data.username, data.password)
    if session is None:
        raise HTTPException(status_code=401, detail='Username atau password salah. Setelah 5 percobaan gagal, tunggu 5 menit.')
    return session


@app.post('/auth/logout')
def logout(credentials: HTTPAuthorizationCredentials = Depends(bearer), user: dict = Depends(current_user)):
    auth.logout(credentials.credentials)
    return {'ok': True}


@app.get('/auth/me')
def me(user: dict = Depends(current_user)):
    return user


@app.put('/auth/password')
def change_password(data: OwnPasswordInput, credentials: HTTPAuthorizationCredentials = Depends(bearer), user: dict = Depends(owner_only)):
    if len(data.current_password.encode('utf-8')) > 256:
        raise ValueError('Password saat ini salah.')
    auth.change_password(user['id'], data.password, current_password=data.current_password, keep_token=credentials.credentials)
    return {'ok': True}


@app.get('/users', dependencies=[Depends(owner_only)])
def list_users():
    with connect() as db:
        return [dict(row) for row in db.execute('SELECT id, username, role, branch FROM users ORDER BY username')]


class BranchInput(BaseModel):
    branch: Branch

class StaffInput(LoginInput, BranchInput):
    pass

@app.put('/users/{user_id}/branch', dependencies=[Depends(owner_only)])
def move_staff(user_id: int, data: BranchInput):
    with connect() as db:
        if not db.execute("UPDATE users SET branch=? WHERE id=? AND role='staff'", (data.branch, user_id)).rowcount:
            raise HTTPException(status_code=404, detail='Akun staff tidak ditemukan.')
        db.execute('DELETE FROM sessions WHERE user_id=?', (user_id,))
    return {'ok': True}


@app.post('/users', dependencies=[Depends(owner_only)])
def create_staff(data: StaffInput):
    try:
        auth.create_user(data.username, data.password, 'staff', branch=data.branch)
    except sqlite3.IntegrityError:
        raise HTTPException(status_code=400, detail='Username sudah digunakan.')
    return {'ok': True}


@app.delete('/users/{user_id}', dependencies=[Depends(owner_only)])
def delete_staff(user_id: int):
    with connect() as db:
        if not db.execute("DELETE FROM users WHERE id=? AND role='staff'", (user_id,)).rowcount:
            raise HTTPException(status_code=404, detail='Akun staff tidak ditemukan.')
    return {'ok': True}


@app.put('/users/{user_id}/password', dependencies=[Depends(owner_only)])
def reset_staff_password(user_id: int, data: PasswordInput):
    auth.change_password(user_id, data.password, staff_only=True)
    return {'ok': True}


class ProductInput(BaseModel):
    name: StrictStr
    unit: StrictStr
    initial_stock: StrictInt
    initial_cost: StrictInt | None = None
    is_raw: StrictBool = False
    sell_price: StrictInt = Field(default=0, ge=0, le=1_000_000_000)
    initial_total: StrictInt | None = None
    category: StrictStr = Field(default='', max_length=40)
    min_stock: StrictInt = Field(default=0, ge=0, le=1_000_000_000)

class MovementInput(BaseModel):
    product_id: StrictInt
    kind: StrictStr
    quantity: StrictInt
    date: StrictStr
    note: StrictStr = ""
    unit_price: StrictInt | None = None
    total_cost: StrictInt | None = None
    reason: StrictStr | None = None

class InitialCostInput(BaseModel):
    unit_cost: StrictInt
    expected_stock: StrictInt

def set_baseline(db, product_id, stock, unit_cost, total_cost=None):
    anchor = db.execute('SELECT COALESCE(MAX(id),0) FROM movements WHERE product_id=?', (product_id,)).fetchone()[0]
    db.execute('INSERT INTO cost_baselines(product_id,anchor_id,quantity,unit_cost,start_date,total_cost) VALUES(?,?,?,?,?,?)', (product_id, anchor, stock, validate_price(unit_cost), today(), total_cost))

def movement_values(db, data, branch):
    product = db.execute('''SELECT p.is_raw FROM cost_baselines b JOIN products p ON p.id=b.product_id
                            WHERE p.id=? AND p.branch=?''', (data.product_id, branch)).fetchone()
    if not product:
        raise ValueError('Isi modal awal barang terlebih dahulu.')
    values = validate_movement(data.model_dump())
    validate_date(values[3])
    if db.execute('SELECT 1 FROM movements WHERE product_id=? AND doc_id IS NOT NULL AND date>?',
                  (data.product_id, data.date)).fetchone():
        raise ValueError('Tanggal mendahului dokumen stok yang sudah dikunci.')
    valid_reason = ('purchase',) if data.kind == 'in' else ('sale', 'damaged', 'other')
    if data.reason not in valid_reason:
        raise ValueError('Pilih alasan transaksi yang sesuai.')
    if product['is_raw'] and data.quantity > 1_000_000_000:
        raise ValueError('Berat di luar batas.')
    if product['is_raw'] and data.reason == 'sale':
        raise ValueError('Kemas bahan baku sebelum dijual.')
    if product['is_raw'] and data.kind == 'in':
        if data.unit_price is not None:
            raise ValueError('Masukkan total harga beli bahan baku.')
        return (*values, None, data.reason, validate_price(data.total_cost))
    if data.total_cost is not None:
        raise ValueError('Total harga beli hanya untuk penerimaan bahan baku.')
    if data.reason in ('purchase', 'sale'):
        price = validate_price(data.unit_price)
    else:
        price = 0
    return (*values, price, data.reason, None)

def editable_movement(db, item_id, branch):
    row = db.execute('''SELECT m.*,b.anchor_id FROM movements m LEFT JOIN cost_baselines b
                         ON b.product_id=m.product_id JOIN products p ON p.id=m.product_id WHERE m.id=? AND p.branch=?''', (item_id, branch)).fetchone()
    if not row:
        raise ValueError('Transaksi tidak ditemukan.')
    if row['doc_id'] or db.execute('''SELECT 1 FROM movements WHERE product_id=? AND doc_id IS NOT NULL
                                      AND (date,id)>(?,?)''', (row['product_id'],row['date'],item_id)).fetchone():
        raise ValueError('Stok sudah dipakai dalam dokumen. Gunakan retur atau opname.')
    if row['anchor_id'] is not None and item_id <= row['anchor_id']:
        raise ValueError('Transaksi lama tidak dapat diubah setelah modal awal ditetapkan.')
    return row

@app.exception_handler(RequestValidationError)
async def invalid_request(request: Request, exc: RequestValidationError):
    return JSONResponse(status_code=400, content={"error": "Data yang dikirim tidak valid."})

@app.exception_handler(ValueError)
async def invalid_value(request: Request, exc: ValueError):
    return JSONResponse(status_code=400, content={"error": str(exc)})

@app.exception_handler(sqlite3.IntegrityError)
async def integrity_error(request: Request, exc: sqlite3.IntegrityError):
    return JSONResponse(status_code=400, content={"error": "Nama barang sudah digunakan atau data terkait tidak ditemukan."})

@app.get("/health")
def health():
    return {"ok": True}

@app.get("/products")
def list_products(branch: str = Depends(active_branch)):
    with connect() as db:
        return products(db, branch)

@app.get("/movements")
def list_movements(branch: str = Depends(active_branch)):
    with connect() as db:
        return movements(db, branch)

@app.get('/summary')
def summary(start: str, end: str, branch: str = Depends(active_branch)):
    validate_date(start); validate_date(end)
    if start > end:
        raise ValueError('Tanggal awal harus sebelum tanggal akhir.')
    with connect() as db:
        rows = [r for r in movements(db, branch) if start <= r['date'] <= end]
        sales, hpp = db.execute("""SELECT COALESCE(SUM(amount),0), COALESCE(SUM(cost),0) FROM documents
            WHERE branch=? AND kind IN ('pos','delivery','refund') AND status='done' AND completed BETWEEN ? AND ?""",
            (branch, start, end)).fetchone()
        return {
            'purchases': sum(r['total'] for r in rows if r['reason'] == 'purchase' and r['costed']),
            'sales': sales + sum(r['total'] for r in rows if r['reason'] == 'sale' and r['costed']),
            'hpp': hpp + sum(r['hpp'] for r in rows if r['reason'] == 'sale' and r['costed']),
            'profit': sales - hpp + sum(r['profit'] for r in rows if r['reason'] == 'sale' and r['costed']),
            'unpriced_count': sum(1 for r in rows if not r['costed']),
        }

@app.post('/products/{item_id}/initial-cost')
def initialize_cost(item_id: int, data: InitialCostInput, branch: str = Depends(active_branch)):
    with connect() as db:
        db.execute('BEGIN IMMEDIATE')
        product = next((p for p in products(db, branch) if p['id'] == item_id), None)
        if product is None:
            raise ValueError('Barang tidak ditemukan.')
        if product['cost_initialized']:
            raise ValueError('Modal awal barang sudah ditetapkan.')
        if product['stock'] != data.expected_stock:
            raise ValueError('Stok telah berubah. Buka kembali barang untuk memeriksa stok terbaru.')
        set_baseline(db, item_id, product['stock'], data.unit_cost)
    return {'ok': True}

@app.post("/products")
def create_product(data: ProductInput, branch: str = Depends(active_branch)):
    with connect() as db:
        db.execute("BEGIN IMMEDIATE")
        if data.is_raw:
            if data.initial_stock > 1_000_000_000:
                raise ValueError('Berat di luar batas.')
            if data.unit != 'g' or data.initial_cost is not None:
                raise ValueError('Gunakan gram dan total modal untuk bahan baku.')
            if data.initial_stock == 0 and data.initial_total:
                raise ValueError('Modal harus nol jika bahan kosong.')
            if data.initial_stock or data.initial_total is not None:
                validate_price(data.initial_total)
        elif data.initial_total is not None:
            raise ValueError('Total modal hanya untuk bahan baku.')
        elif data.initial_stock > 0:
            validate_price(data.initial_cost)
        cursor = db.execute('''INSERT INTO products(name,unit,initial_stock,branch,category,min_stock,is_raw,sell_price)
                               VALUES(?,?,?,?,?,?,?,?)''',
                            (*validate_product(data.model_dump()), branch, data.category.strip(), data.min_stock, data.is_raw, data.sell_price))
        set_baseline(db, cursor.lastrowid, data.initial_stock, data.initial_cost or 0, data.initial_total)
        ensure_stocks(db, branch)
    return {"ok": True}

@app.put("/products/{item_id}")
def update_product(item_id: int, data: ProductInput, branch: str = Depends(active_branch)):
    with connect() as db:
        db.execute("BEGIN IMMEDIATE")
        original = db.execute('SELECT initial_stock,unit,category,min_stock,sell_price FROM products WHERE id=? AND branch=?', (item_id, branch)).fetchone()
        if not original:
            raise ValueError("Barang tidak ditemukan.")
        if original['initial_stock'] != data.initial_stock and db.execute('SELECT 1 FROM cost_baselines WHERE product_id=?', (item_id,)).fetchone():
            raise ValueError('Stok awal tidak dapat diubah setelah modal awal ditetapkan. Gunakan transaksi stok.')
        if original['unit'] != data.unit.strip() and db.execute('SELECT 1 FROM cost_baselines WHERE product_id=?', (item_id,)).fetchone():
            raise ValueError('Satuan tidak dapat diubah setelah modal awal ditetapkan.')
        changes = data.model_dump(exclude_unset=True)
        db.execute('''UPDATE products SET name=?,unit=?,initial_stock=?,category=?,min_stock=?,sell_price=?
                      WHERE id=? AND branch=?''',
                   (*validate_product(data.model_dump()), changes.get('category', original['category']).strip(),
                    changes.get('min_stock', original['min_stock']), changes.get('sell_price', original['sell_price']), item_id, branch))
        ensure_stocks(db, branch)
    return {"ok": True}

@app.delete("/products/{item_id}")
def delete_product(item_id: int, branch: str = Depends(active_branch)):
    with connect() as db:
        db.execute("BEGIN IMMEDIATE")
        if db.execute("SELECT 1 FROM movements m JOIN products p ON p.id=m.product_id WHERE p.id=? AND p.branch=?", (item_id, branch)).fetchone():
            raise ValueError("Barang memiliki riwayat dan tidak dapat dihapus.")
        if not db.execute("DELETE FROM products WHERE id=? AND branch=?", (item_id, branch)).rowcount:
            raise ValueError("Barang tidak ditemukan.")
    return {"ok": True}

@app.post("/movements")
def create_movement(data: MovementInput, branch: str = Depends(active_branch)):
    with connect() as db:
        db.execute("BEGIN IMMEDIATE")
        db.execute("INSERT INTO movements(product_id,kind,quantity,date,note,unit_price,reason,total_cost) VALUES(?,?,?,?,?,?,?,?)", movement_values(db, data, branch))
        ensure_stocks(db, branch)
    return {"ok": True}

@app.put("/movements/{item_id}")
def update_movement(item_id: int, data: MovementInput, branch: str = Depends(active_branch)):
    with connect() as db:
        db.execute("BEGIN IMMEDIATE")
        original = editable_movement(db, item_id, branch)
        if original['product_id'] != data.product_id:
            raise ValueError('Barang pada transaksi tidak dapat diganti; hapus lalu buat transaksi baru.')
        db.execute("UPDATE movements SET product_id=?,kind=?,quantity=?,date=?,note=?,unit_price=?,reason=?,total_cost=? WHERE id=?", (*movement_values(db, data, branch), item_id))
        ensure_stocks(db, branch)
    return {"ok": True}

@app.delete("/movements/{item_id}")
def delete_movement(item_id: int, branch: str = Depends(active_branch)):
    with connect() as db:
        db.execute("BEGIN IMMEDIATE")
        editable_movement(db, item_id, branch)
        db.execute("DELETE FROM movements WHERE id=?", (item_id,))
        ensure_stocks(db, branch)
    return {"ok": True}

@app.get('/documents')
def documents(branch: str = Depends(active_branch)):
    with connect() as db:
        return [unpack(row) for row in db.execute(
            "SELECT * FROM documents WHERE branch=? OR destination=? ORDER BY id DESC", (branch, branch))]


@app.post('/documents')
def create_document(data: Operation, branch: str = Depends(active_branch), user: dict = Depends(current_user)):
    with connect() as db:
        db.execute("BEGIN IMMEDIATE")
        return submit(db, branch, user['username'], data)


@app.post('/documents/{doc}/{action}')
def confirm_document(doc: int, action: Literal['receive','cancel'], branch: str = Depends(active_branch),
                     user: dict = Depends(current_user)):
    with connect() as db:
        db.execute("BEGIN IMMEDIATE")
        return finish(db, branch, user['username'], doc, action == 'cancel')


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=int(os.environ.get("AB_SNACK_PORT", "8000")))
