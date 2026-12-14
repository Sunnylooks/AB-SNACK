"""Buat akun owner pertama secara interaktif tanpa menaruh password di source."""
# getpass() menyembunyikan kata sandi saat diketik. Jika konfirmasi cocok,
# AuthStore.create_user() memeriksa syarat pembuatan pemilik pertama.

import getpass
import sqlite3

from auth import AuthStore
from server import connect, init

if __name__ == '__main__':
    init()
    store = AuthStore(connect)
    store.init()
    username = input('Username owner: ')
    password = getpass.getpass('Password owner (minimal 8 karakter): ')
    confirmation = getpass.getpass('Ulangi password: ')
    if password != confirmation:
        raise SystemExit('Password tidak sama. Akun tidak dibuat.')
    try:
        store.create_user(username, password, 'owner', first_owner=True)
    except (ValueError, sqlite3.IntegrityError) as exc:
        raise SystemExit(f'Akun tidak dibuat: {exc}') from exc
    print('Akun owner berhasil dibuat.')
