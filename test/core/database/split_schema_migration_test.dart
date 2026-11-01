import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/database/local_meta_keys.dart';
import 'package:sqlite3/sqlite3.dart';

// Bentuk MINIMAL tabel `transactions` di skema v16 (kolom s.d. source_bill_id,
// v14). Blok `if (from < 17)` hanya menambah satu kolom + satu index di tabel
// ini dan membuat tabel `splits` baru. `beforeOpen` cuma menyetel PRAGMA.
const _createTransactionsV16 = '''
  CREATE TABLE transactions (
    tx_id TEXT NOT NULL PRIMARY KEY,
    amount INTEGER NOT NULL,
    category TEXT NOT NULL,
    type TEXT NOT NULL,
    note TEXT,
    date INTEGER NOT NULL,
    is_fixed INTEGER NOT NULL DEFAULT 0,
    is_synced INTEGER NOT NULL DEFAULT 0,
    synced_at INTEGER,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    goal_id INTEGER,
    source_bill_id INTEGER
  )
''';

void main() {
  group('migrasi 16 → 17', () {
    late Database raw;
    AppDatabase? db;

    setUp(() {
      raw = sqlite3.openInMemory();
      raw.execute(_createTransactionsV16);
      // Transaksi milik user lama — WAJIB selamat melewati migrasi.
      raw.execute(
        "INSERT INTO transactions (tx_id, amount, category, type, date, "
        "created_at, updated_at) VALUES ('tx-lama', 50000, 'food', 'expense', "
        '1790000000, 1790000000, 1790000000)',
      );
      raw.execute('PRAGMA user_version = 16');
    });

    tearDown(() async {
      if (db != null) {
        await db!.close(); // NativeDatabase.opened ikut menutup `raw`
      } else {
        raw.close(); // tak pernah dibuka Drift — tutup manual, jangan bocor
      }
      db = null;
    });

    Future<void> openAtV17() async {
      db = AppDatabase(NativeDatabase.opened(raw));
      await db!.customSelect('SELECT 1').get(); // sentuh agar migrasi jalan
    }

    test('T1.1 · membuat tabel splits dengan kolom lengkap', () async {
      await openAtV17();
      final cols = raw
          .select("PRAGMA table_info('splits')")
          .map((r) => r['name'] as String)
          .toSet();
      expect(
        cols,
        equals(<String>{
          'id',
          'title',
          'day_key',
          'mode',
          'total',
          'my_share',
          'paid_by_me',
          'payload',
          'payload_state',
          'created_at',
          'updated_at',
        }),
      );
    });

    test(
      'T1.2 · menambah transactions.source_split_id, baris lama utuh',
      () async {
        await openAtV17();
        final row = raw
            .select(
              "SELECT amount, source_split_id FROM transactions "
              "WHERE tx_id = 'tx-lama'",
            )
            .first;
        expect(row['amount'], 50000);
        expect(row['source_split_id'], isNull);
      },
    );

    test(
      'T1.3 · index idx_transactions_source_split_id ada setelah upgrade',
      () async {
        await openAtV17();
        final names = raw
            .select("PRAGMA index_list('transactions')")
            .map((r) => r['name'] as String)
            .toSet();
        expect(names, contains('idx_transactions_source_split_id'));
      },
    );

    test('T1.4 · payload_state berdefault 0 bila tak diisi', () async {
      await openAtV17();
      raw.execute(
        "INSERT INTO splits (id, title, day_key, mode, total, my_share, "
        "paid_by_me, payload, created_at, updated_at) VALUES "
        "('s1', '', 20260924, 'equal', 100000, 33334, 1, '{}', 0, 0)",
      );
      final row = raw
          .select("SELECT payload_state FROM splits WHERE id = 's1'")
          .first;
      expect(row['payload_state'], 0);
    });

    test(
      'T1.9 · V15: skema SETENGAH JADI (kolom sudah ada, user_version masih 16) → tetap terbuka, tanpa duplicate column',
      () async {
        // Meniru app yang mati SETELAH `ALTER TABLE` tetapi SEBELUM user_version naik:
        // Drift tak membungkus onUpgrade dalam transaksi (BeforeOpenRunner).
        raw.execute('ALTER TABLE transactions ADD COLUMN source_split_id TEXT');
        await openAtV17();
        final cols = raw
            .select("PRAGMA table_info('transactions')")
            .map((r) => r['name'] as String)
            .where((n) => n == 'source_split_id');
        expect(cols, hasLength(1));
        expect(raw.select('PRAGMA user_version').first.values.first, 17);
      },
    );

    test('T1.10 · V1/V5: tabel local_meta dibuat oleh upgrade', () async {
      await openAtV17();
      final cols = raw
          .select("PRAGMA table_info('local_meta')")
          .map((r) => r['name'] as String)
          .toSet();
      expect(cols, {'key', 'value'});
    });
  });

  group('instal baru (onCreate) & sapuan', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('T1.5 · schemaVersion = 17', () {
      expect(db.schemaVersion, 17);
    });

    test('T1.6 · instal baru juga mendapat index source_split_id', () async {
      final rows = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'index' "
            "AND name = 'idx_transactions_source_split_id'",
          )
          .get();
      expect(rows, hasLength(1));
    });

    test('T1.7 · clearAllLocalData menyapu splits (E26, §7.2)', () async {
      await db
          .into(db.splits)
          .insert(
            SplitsCompanion.insert(
              id: 's1',
              title: 'Warung',
              dayKey: 20260924,
              mode: 'equal',
              total: 100000,
              myShare: 33334,
              paidByMe: true,
              payload: '{}',
              createdAt: DateTime(2026, 9, 24),
              updatedAt: DateTime(2026, 9, 24),
            ),
          );
      await db.clearAllLocalData();
      expect(await db.select(db.splits).get(), isEmpty);
    });

    test(
      'T1.11 · LocalMeta tersapu clearAllLocalData (pemilik & watermark tak melintasi akun)',
      () async {
        await db
            .into(db.localMeta)
            .insert(
              LocalMetaCompanion.insert(key: kLocalMetaOwnerUid, value: 'u1'),
            );
        await db
            .into(db.localMeta)
            .insert(
              LocalMetaCompanion.insert(
                key: kLocalMetaSplitRestoreMark,
                value: '1790000000000',
              ),
            );
        await db.clearAllLocalData();
        expect(await db.select(db.localMeta).get(), isEmpty);
      },
    );

    test(
      'T1.8 · kolom sourceSplitId terbaca/tertulis lewat companion',
      () async {
        await db
            .into(db.transactions)
            .insert(
              TransactionsCompanion.insert(
                txId: 'split_s1',
                amount: 33334,
                category: 'food',
                type: 'expense',
                date: DateTime(2026, 9, 24, 12),
                createdAt: DateTime(2026, 9, 24, 12),
                updatedAt: DateTime(2026, 9, 24, 12),
                sourceSplitId: const Value('s1'),
              ),
            );
        final row = await (db.select(
          db.transactions,
        )..where((t) => t.txId.equals('split_s1'))).getSingle();
        expect(row.sourceSplitId, 's1');
      },
    );
  });
}
