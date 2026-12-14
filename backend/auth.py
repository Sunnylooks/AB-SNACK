"""Penyimpanan akun dan sesi untuk API AB SNACK."""
# create_user() menyimpan hash kata sandi. login() memeriksa kredensial
# dan menerbitkan token. get_user() mencari pengguna berdasarkan token.
# logout() mengakhiri sesi dan change_password() menangani perubahan kata sandi.

import hashlib
import hmac
import secrets
import time

PASSWORD_ROUNDS = 600_000
SESSION_SECONDS = 12 * 60 * 60


class AuthStore:
    def __init__(self, connect):
        self.connect = connect

    def init(self):
        with self.connect() as db:
            db.executescript('''
                CREATE TABLE IF NOT EXISTS users (
                    id INTEGER PRIMARY KEY,
                    username TEXT NOT NULL COLLATE NOCASE UNIQUE,
                    password_hash TEXT NOT NULL,
                    role TEXT NOT NULL CHECK(role IN ('owner', 'staff'))
                );
                CREATE TABLE IF NOT EXISTS login_attempts (
                    user_id INTEGER PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
                    failures INTEGER NOT NULL DEFAULT 0,
                    locked_until INTEGER NOT NULL DEFAULT 0
                );
                CREATE TABLE IF NOT EXISTS sessions (
                    token_hash TEXT PRIMARY KEY,
                    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                    expires_at INTEGER NOT NULL
                );
            ''')

            db.execute('BEGIN IMMEDIATE')
            if 'branch' not in {r['name'] for r in db.execute('PRAGMA table_info(users)')}:
                db.execute("ALTER TABLE users ADD COLUMN branch TEXT NOT NULL DEFAULT 'prambanan'")

    @staticmethod
    def password_hash(password):
        salt = secrets.token_bytes(16)
        digest = hashlib.pbkdf2_hmac('sha256', password.encode('utf-8'), salt, PASSWORD_ROUNDS)
        return f'pbkdf2_sha256${PASSWORD_ROUNDS}${salt.hex()}${digest.hex()}'

    @staticmethod
    def verify_password(password, encoded):
        try:
            algorithm, rounds, salt, expected = encoded.split('$')
            if algorithm != 'pbkdf2_sha256':
                return False
            actual = hashlib.pbkdf2_hmac('sha256', password.encode('utf-8'), bytes.fromhex(salt), int(rounds))
            return hmac.compare_digest(actual.hex(), expected)
        except (ValueError, TypeError):
            return False

    @staticmethod
    def validate_credentials(username, password):
        username = username.strip()
        if not 3 <= len(username) <= 40 or not all(c.isascii() and (c.isalnum() or c in '._-') for c in username):
            raise ValueError('Username harus 3-40 karakter: huruf, angka, titik, garis bawah, atau strip.')
        if len(password) < 8 or len(password.encode('utf-8')) > 256:
            raise ValueError('Password minimal 8 karakter dan maksimal 256 byte.')
        return username

    def create_user(self, username, password, role, *, branch="prambanan", first_owner=False):
        username = self.validate_credentials(username, password)
        if role not in ('owner', 'staff'):
            raise ValueError('Peran tidak valid.')
        encoded = self.password_hash(password)
        with self.connect() as db:
            db.execute('BEGIN IMMEDIATE')
            if first_owner and db.execute("SELECT 1 FROM users WHERE role='owner'").fetchone():
                raise ValueError('Akun owner sudah ada.')
            db.execute('INSERT INTO users(username,password_hash,role,branch) VALUES(?,?,?,?)', (username, encoded, role, branch))

    def login(self, username, password):
        with self.connect() as db:
            db.execute('BEGIN IMMEDIATE')
            user = db.execute('SELECT * FROM users WHERE username=?', (username.strip(),)).fetchone()
            if user is None:
                return None
            now = int(time.time())
            attempts = db.execute('SELECT failures,locked_until FROM login_attempts WHERE user_id=?', (user['id'],)).fetchone()
            if attempts and attempts['locked_until'] > now:
                return None
            if not self.verify_password(password, user['password_hash']):
                failures = 1 if not attempts or attempts['locked_until'] else attempts['failures'] + 1
                db.execute('''INSERT INTO login_attempts(user_id,failures,locked_until) VALUES(?,?,?)
                              ON CONFLICT(user_id) DO UPDATE SET failures=excluded.failures,locked_until=excluded.locked_until''',
                           (user['id'], failures, now + 300 if failures >= 5 else 0))
                return None
            db.execute('DELETE FROM login_attempts WHERE user_id=?', (user['id'],))
            token = secrets.token_urlsafe(32)
            db.execute('DELETE FROM sessions WHERE expires_at<=?', (now,))
            db.execute('INSERT INTO sessions(token_hash,user_id,expires_at) VALUES(?,?,?)',
                       (hashlib.sha256(token.encode()).hexdigest(), user['id'], now + SESSION_SECONDS))
            return {'token': token, 'username': user['username'], 'role': user['role'], 'branch': user['branch']}

    def get_user(self, token):
        token_hash = hashlib.sha256(token.encode()).hexdigest()
        with self.connect() as db:
            user = db.execute('''SELECT u.id,u.username,u.role,u.branch FROM sessions s JOIN users u ON u.id=s.user_id
                                 WHERE s.token_hash=? AND s.expires_at>?''', (token_hash, int(time.time()))).fetchone()
            return dict(user) if user else None

    def logout(self, token):
        with self.connect() as db:
            db.execute('DELETE FROM sessions WHERE token_hash=?', (hashlib.sha256(token.encode()).hexdigest(),))

    def change_password(self, user_id, password, *, current_password=None, keep_token=None, staff_only=False):
        with self.connect() as db:
            db.execute('BEGIN IMMEDIATE')
            user = db.execute('SELECT * FROM users WHERE id=?', (user_id,)).fetchone()
            if not user or (staff_only and user['role'] != 'staff'):
                raise ValueError('Akun staff tidak ditemukan.')
            if current_password is not None and not self.verify_password(current_password, user['password_hash']):
                raise ValueError('Password saat ini salah.')
            self.validate_credentials(user['username'], password)
            db.execute('UPDATE users SET password_hash=? WHERE id=?', (self.password_hash(password), user_id))
            db.execute('DELETE FROM login_attempts WHERE user_id=?', (user_id,))
            if keep_token:
                token_hash = hashlib.sha256(keep_token.encode()).hexdigest()
                db.execute('DELETE FROM sessions WHERE user_id=? AND token_hash!=?', (user_id, token_hash))
            else:
                db.execute('DELETE FROM sessions WHERE user_id=?', (user_id,))
