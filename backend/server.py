import os, sqlite3
from contextlib import asynccontextmanager
from fastapi import Depends, FastAPI, HTTPException, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from auth import AuthStore
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from pydantic import BaseModel, StrictInt, StrictStr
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
        return [dict(row) for row in db.execute('SELECT id, username, role FROM users ORDER BY username')]


@app.post('/users', dependencies=[Depends(owner_only)])
def create_staff(data: LoginInput):
    try:
        auth.create_user(data.username, data.password, 'staff')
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

class MovementInput(BaseModel):
    product_id: StrictInt
    kind: StrictStr
    quantity: StrictInt
    date: StrictStr
    note: StrictStr = ""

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

@app.get("/products", dependencies=[Depends(current_user)])
def list_products():
    with connect() as db:
        return products(db)

@app.get("/movements", dependencies=[Depends(current_user)])
def list_movements():
    with connect() as db:
        return movements(db)

@app.post("/products", dependencies=[Depends(current_user)])
def create_product(data: ProductInput):
    with connect() as db:
        db.execute("BEGIN IMMEDIATE")
        db.execute("INSERT INTO products(name,unit,initial_stock) VALUES(?,?,?)", validate_product(data.model_dump()))
        ensure_stocks(db)
    return {"ok": True}

@app.put("/products/{item_id}", dependencies=[Depends(current_user)])
def update_product(item_id: int, data: ProductInput):
    with connect() as db:
        db.execute("BEGIN IMMEDIATE")
        if not db.execute("UPDATE products SET name=?,unit=?,initial_stock=? WHERE id=?", (*validate_product(data.model_dump()), item_id)).rowcount:
            raise ValueError("Barang tidak ditemukan.")
        ensure_stocks(db)
    return {"ok": True}

@app.delete("/products/{item_id}", dependencies=[Depends(current_user)])
def delete_product(item_id: int):
    with connect() as db:
        db.execute("BEGIN IMMEDIATE")
        if db.execute("SELECT 1 FROM movements WHERE product_id=?", (item_id,)).fetchone():
            raise ValueError("Barang memiliki riwayat dan tidak dapat dihapus.")
        if not db.execute("DELETE FROM products WHERE id=?", (item_id,)).rowcount:
            raise ValueError("Barang tidak ditemukan.")
    return {"ok": True}

@app.post("/movements", dependencies=[Depends(current_user)])
def create_movement(data: MovementInput):
    with connect() as db:
        db.execute("BEGIN IMMEDIATE")
        db.execute("INSERT INTO movements(product_id,kind,quantity,date,note) VALUES(?,?,?,?,?)", validate_movement(data.model_dump()))
        ensure_stocks(db)
    return {"ok": True}

@app.put("/movements/{item_id}", dependencies=[Depends(current_user)])
def update_movement(item_id: int, data: MovementInput):
    with connect() as db:
        db.execute("BEGIN IMMEDIATE")
        if not db.execute("UPDATE movements SET product_id=?,kind=?,quantity=?,date=?,note=? WHERE id=?", (*validate_movement(data.model_dump()), item_id)).rowcount:
            raise ValueError("Transaksi tidak ditemukan.")
        ensure_stocks(db)
    return {"ok": True}

@app.delete("/movements/{item_id}", dependencies=[Depends(current_user)])
def delete_movement(item_id: int):
    with connect() as db:
        db.execute("BEGIN IMMEDIATE")
        if not db.execute("DELETE FROM movements WHERE id=?", (item_id,)).rowcount:
            raise ValueError("Transaksi tidak ditemukan.")
        ensure_stocks(db)
    return {"ok": True}

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=int(os.environ.get("AB_SNACK_PORT", "8000")))
