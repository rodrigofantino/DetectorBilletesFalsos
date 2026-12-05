import hashlib
import sqlite3
from contextlib import closing, contextmanager


PRIMARY_KEYS = {
    'guest_trial_locks': ('id',),
    'guest_play_receipts': ('token_hash',),
    'users': ('id',),
    'reports': ('user_id', 'id'),
    'purchases': ('token',),
    'identification_usage': ('user_id', 'day'),
    'identifications': ('user_id', 'id'),
    'premium_users': ('user_id',),
    'play_subscriptions': ('user_id', 'token_hash'),
    'apple_subscriptions': ('user_id', 'original_transaction_id'),
    'apple_subscription_owners': ('original_transaction_id',),
    'premium_reservations': ('user_id', 'report_id'),
    'catalog_suggestions': ('id',),
    'deleted_accounts': ('id',),
}

USER_COLLECTIONS = ('reports', 'identification_usage', 'identifications', 'premium_reservations', 'play_subscriptions', 'apple_subscriptions')


@contextmanager
def sqlite_transaction(path):
    with closing(sqlite3.connect(path, timeout=5)) as connection:
        connection.row_factory = sqlite3.Row
        connection.execute('BEGIN IMMEDIATE')
        with connection:
            yield connection


class SqliteStore:
    def __init__(self, path):
        self.path = path

    def atomic(self, operation):
        with sqlite_transaction(self.path) as connection:
            return operation(SqliteSession(connection))

    def purge_account(self, user):
        with sqlite_transaction(self.path) as connection:
            for table in (*USER_COLLECTIONS, 'purchases', 'premium_users'):
                connection.execute(f'DELETE FROM {table} WHERE user_id=?', (user,))
            if connection.execute(
                "SELECT 1 FROM sqlite_master WHERE type='table' AND name='play_ad_entitlements'"
            ).fetchone():
                connection.execute('DELETE FROM play_ad_entitlements WHERE user_id=?', (user,))
            connection.execute('DELETE FROM apple_subscription_owners WHERE user_id=?', (user,))
            connection.execute('DELETE FROM users WHERE id=?', (user,))


class SqliteSession:
    def __init__(self, connection):
        self.connection = connection

    def get(self, table, *keys):
        condition = ' AND '.join(f'{column}=?' for column in PRIMARY_KEYS[table])
        row = self.connection.execute(f'SELECT * FROM {table} WHERE {condition}', keys).fetchone()
        return dict(row) if row else None

    def user_for_token(self, token):
        row = self.connection.execute('SELECT id FROM users WHERE token=?', (token,)).fetchone()
        return row['id'] if row else None

    def add_token(self, user, token):
        pass  # The users table already indexes this token.

    def put(self, table, row):
        keys = PRIMARY_KEYS[table]
        columns = ', '.join(row)
        values = ', '.join('?' for _ in row)
        changes = ', '.join(f'{column}=excluded.{column}' for column in row if column not in keys)
        on_conflict = f'DO UPDATE SET {changes}' if changes else 'DO NOTHING'
        self.connection.execute(
            f'INSERT INTO {table} ({columns}) VALUES ({values}) '
            f'ON CONFLICT ({", ".join(keys)}) {on_conflict}', tuple(row.values()),
        )

    def delete(self, table, *keys):
        condition = ' AND '.join(f'{column}=?' for column in PRIMARY_KEYS[table])
        self.connection.execute(f'DELETE FROM {table} WHERE {condition}', keys)

    def history(self, user):
        return self.connection.execute(
            'SELECT * FROM reports WHERE user_id=? AND report IS NOT NULL '
            'ORDER BY created_at DESC LIMIT 30', (user,),
        ).fetchall()

    def play_subscriptions(self, user):
        rows = self.connection.execute(
            'SELECT * FROM play_subscriptions WHERE user_id=? AND superseded=0', (user,),
        )
        return [dict(row) for row in rows]

    def apple_subscriptions(self, user):
        rows = self.connection.execute(
            'SELECT * FROM apple_subscriptions WHERE user_id=?', (user,),
        )
        return [dict(row) for row in rows]

    def expired(self, table, user, cutoff):
        return ()  # SQLite recovers reservations under the single serving process at startup.

    def catalog_suggestions(self):
        return self.connection.execute('SELECT * FROM catalog_suggestions ORDER BY last_seen DESC').fetchall()


def document_id(key):
    return hashlib.sha256(key.encode()).hexdigest()


class FirestoreStore:
    def __init__(self, project=None):
        from google.cloud import firestore

        self.client = firestore.Client(project=project)
        self.transactional = firestore.transactional
        self.root = self.client.document('banknote_backend/v1')

    def atomic(self, operation):
        @self.transactional
        def run(transaction):
            session = FirestoreSession(self.root, transaction)
            result = operation(session)
            session.flush()
            return result

        return run(self.client.transaction())

    def purge_account(self, user):
        from google.cloud.firestore_v1.base_query import FieldFilter

        user_ref = self.root.collection('users').document(document_id(user))
        purchases = self.root.collection('purchases').where(filter=FieldFilter('user_id', '==', user))
        apple_owners = self.root.collection('apple_subscription_owners').where(
            filter=FieldFilter('user_id', '==', user)
        )
        # Account writes are blocked by the deletion marker before this starts.
        for query in [*(user_ref.collection(table) for table in USER_COLLECTIONS), purchases, apple_owners]:
            while documents := query.limit(200).get():
                batch = self.client.batch()
                for document in documents:
                    batch.delete(document.reference)
                batch.commit()
        batch = self.client.batch()
        batch.delete(self.root.collection('premium_users').document(document_id(user)))
        batch.delete(self.root.collection('play_ad_entitlements').document(document_id(user)))
        batch.delete(user_ref)
        batch.commit()


class FirestoreSession:
    def __init__(self, root, transaction):
        self.root = root
        self.transaction = transaction
        self.writes = {}

    def collection(self, table, user=None):
        parent = self.root if user is None else self.reference('users', user)
        return parent.collection(table)

    def reference(self, table, *keys):
        user = keys[0] if len(keys) == 2 else None
        return self.collection(table, user).document(document_id(keys[-1]))

    def read(self, reference):
        if reference in self.writes:
            return self.writes[reference]
        return reference.get(transaction=self.transaction).to_dict()

    def get(self, table, *keys):
        return self.read(self.reference(table, *keys))

    def play_subscriptions(self, user):
        rows = self.collection('play_subscriptions', user).stream(transaction=self.transaction)
        return [row for item in rows if not (row := item.to_dict()).get('superseded')]

    def apple_subscriptions(self, user):
        rows = self.collection('apple_subscriptions', user).stream(transaction=self.transaction)
        return [item.to_dict() for item in rows]

    def user_for_token(self, token):
        row = self.read(self.reference('tokens', token))
        return row['id'] if row else None

    def add_token(self, user, token):
        self.writes[self.reference('tokens', token)] = {'id': user}

    def put(self, table, row):
        data = dict(row)
        if table == 'reports':
            field = 'pending_at' if row['report'] is None else 'completed_at'
            data.pop('pending_at', None)
            data.pop('completed_at', None)
            data[field] = row['created_at']
        elif table == 'identifications':
            data.pop('pending_at', None)
            if row['result'] is None:
                data['pending_at'] = row['created_at']
        self.writes[self.reference(table, *(row[key] for key in PRIMARY_KEYS[table]))] = data

    def delete(self, table, *keys):
        self.writes[self.reference(table, *keys)] = None

    def history(self, user):
        query = self.collection('reports', user).order_by('completed_at', direction='DESCENDING').limit(30)
        return [row.to_dict() for row in query.get(transaction=self.transaction)]

    def expired(self, table, user, cutoff):
        from google.cloud.firestore_v1.base_query import FieldFilter

        query = self.collection(table, user).where(filter=FieldFilter('pending_at', '<=', cutoff)).limit(100)
        return [row.to_dict() for row in query.get(transaction=self.transaction)]

    def catalog_suggestions(self):
        query = self.collection('catalog_suggestions').order_by('last_seen', direction='DESCENDING')
        return [row.to_dict() for row in query.get(transaction=self.transaction)]

    def flush(self):
        for reference, row in self.writes.items():
            if row is None:
                self.transaction.delete(reference)
            else:
                self.transaction.set(reference, row)
