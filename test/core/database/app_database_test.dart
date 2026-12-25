import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/database/local_meta_keys.dart';
import 'package:penyintas_app/features/challenge/domain/entities/challenge_status.dart';
import 'package:sqlite3/sqlite3.dart';

AppDatabase _openTestDb() => AppDatabase(NativeDatabase.memory());

// DB nyata pra-v13 SELALU punya tabel goals (dibuat di from<4, tak berubah
// sampai v12). Fixture yang menyeberang ke v13 wajib memuatnya agar migrasi
// from<13 (ALTER TABLE goals ADD firestore_id) tak gagal "no such table: goals"
// — pola yang sama seperti categories pada migrasi from<12.
const _createGoalsPreV13 = '''
  CREATE TABLE goals (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL,
    target_amount INTEGER NOT NULL,
    target_date INTEGER NOT NULL,
    is_completed INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL
  )
''';

// DB nyata pra-v14 SELALU punya tabel transactions (skema dasar sejak v1,
// goal_id ditambah di from<4, tak berubah lagi sampai v13). Fixture yang
// menyeberang ke v14 wajib memuatnya agar migrasi from<14 (ALTER TABLE
// transactions ADD source_bill_id) tak gagal "no such table: transactions"
// — pola yang sama seperti goals/categories di atas (A1 Tagihan).
const _createTransactionsPreV14 = '''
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
    goal_id INTEGER
  )
''';

class _VacuumGagal extends QueryInterceptor {
  @override
  Future<void> runCustom(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => statement == 'VACUUM'
      ? Future.error(StateError('disk penuh'))
      : super.runCustom(executor, statement, args);
}

void main() {
  late AppDatabase db;

  setUp(() => db = _openTestDb());
  tearDown(() => db.close());

  // Isi SETIAP tabel dengan satu baris. Dipakai bersama oleh test-test wipe di
  // bawah. Kalau tabel baru lahir dan lupa ditambahkan di sini, tripwire
  // 'daftar tabel tak berubah diam-diam' yang akan menagihnya.
  Future<void> seedSemuaTabel() async {
    await db
        .into(db.appSettings)
        .insert(const AppSettingsCompanion(id: Value(1)));
    await db
        .into(db.transactions)
        .insert(
          TransactionsCompanion.insert(
            txId: 'tx-1',
            amount: 1000,
            category: 'food',
            type: 'expense',
            date: DateTime(2026, 6, 1),
            createdAt: DateTime(2026, 6, 1),
            updatedAt: DateTime(2026, 6, 1),
          ),
        );
    await db
        .into(db.goals)
        .insert(
          GoalsCompanion.insert(
            title: 'Laptop',
            targetAmount: 5000000,
            targetDate: DateTime(2026, 12, 1),
            createdAt: DateTime(2026, 6, 1),
            updatedAt: DateTime(2026, 6, 1),
          ),
        );
    await db
        .into(db.budgetLimits)
        .insert(
          BudgetLimitsCompanion.insert(
            category: 'food',
            limitAmount: 500000,
            updatedAt: DateTime(2026, 6, 1),
          ),
        );
    await db
        .into(db.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            itemId: 'i-1',
            collectionPath: 'users/{uid}/x',
            data: '{}',
            operation: SyncOperation.create,
            createdAt: DateTime(2026, 6, 1),
          ),
        );
    await db
        .into(db.preferences)
        .insert(
          const PreferencesCompanion(
            id: Value(1),
            language: Value('en'),
            displayName: Value('Akun Lama'),
          ),
          mode: InsertMode.insertOrReplace,
        );
    // Built-in tak perlu diselipkan — onCreate sudah menyemai 8 di fresh DB.
    // Yang ditambahkan di sini hanya kategori buatan pengguna.
    await db
        .into(db.categories)
        .insert(
          CategoriesCompanion.insert(
            slug: 'kopi-senin',
            isBuiltIn: const Value(false),
          ),
        );
    await db
        .into(db.bills)
        .insert(
          BillsCompanion.insert(
            name: 'Kos Bu Tini',
            estimatedAmount: 800000,
            category: 'fixed_need',
            isFixedNeed: true,
            dueDate: DateTime(2026, 9, 1),
            recurrence: 'monthly',
            status: 'active',
            createdAt: DateTime(2026, 6, 1),
            updatedAt: DateTime(2026, 6, 1),
          ),
        );
    await db
        .into(db.streakDayMarks)
        .insert(
          StreakDayMarksCompanion.insert(
            dayKey: const Value(20260601),
            markedAt: DateTime(2026, 6, 1),
            timezone: 'Asia/Jakarta',
          ),
        );
    // Baris singleton streak_meta sudah di-seed onCreate — update, bukan insert.
    await db
        .into(db.streakMeta)
        .insert(
          const StreakMetaCompanion(id: Value(1), lastSeenDay: Value(20260601)),
          mode: InsertMode.insertOrReplace,
        );
    await db
        .into(db.weeklyChallenges)
        .insert(
          WeeklyChallengesCompanion.insert(
            weekKey: const Value(20260601),
            status: ChallengeStatus.active,
            timezone: 'Asia/Jakarta',
            createdAt: DateTime(2026, 6, 1),
            updatedAt: DateTime(2026, 6, 1),
          ),
        );
    await db
        .into(db.splits)
        .insert(
          SplitsCompanion.insert(
            id: 's-1',
            title: 'Warung',
            dayKey: 20260601,
            mode: 'equal',
            total: 100000,
            myShare: 33334,
            paidByMe: true,
            payload: '{}',
            createdAt: DateTime(2026, 6, 1),
            updatedAt: DateTime(2026, 6, 1),
          ),
        );
    await db
        .into(db.localMeta)
        .insert(LocalMetaCompanion.insert(key: 'owner_uid', value: 'u-lama'));
  }

  test('clearAllLocalData mengosongkan SETIAP tabel berdata-akun', () async {
    await seedSemuaTabel();

    await db.clearAllLocalData();

    expect(await db.select(db.appSettings).get(), isEmpty);
    expect(await db.select(db.transactions).get(), isEmpty);
    expect(await db.select(db.goals).get(), isEmpty);
    expect(await db.select(db.budgetLimits).get(), isEmpty);
    expect(await db.select(db.syncQueue).get(), isEmpty);
    // Tabel bills lahir di schemaVersion 14 dan luput dari daftar hapus manual
    // sampai 2026-08-30. Akibatnya tagihan akun lama menyambut akun berikutnya
    // yang login di device yang sama — tak ada satu pun tabel yang menyimpan
    // pemiliknya, jadi wipe inilah satu-satunya pembatas antar akun.
    expect(
      await db.select(db.bills).get(),
      isEmpty,
      reason: 'tagihan akun lama bocor ke akun berikutnya',
    );
    // A4: streak_day_marks tersapu generik lewat loop allTables — tak ada
    // pengecualian khusus seperti categories.
    expect(await db.select(db.streakDayMarks).get(), isEmpty);
    // streak_meta ikut tersapu generik dan TIDAK dibuat ulang oleh
    // clearAllLocalData (beda dari preferences yang punya re-seed eksplisit).
    expect(await db.select(db.streakMeta).get(), isEmpty);
    // A4 Fase 2: weekly_challenges adalah data akun tersinkron (isSynced,
    // updatedAt, resolvedAt mengarah ke Firestore per-user) — tersapu generik
    // lewat loop allTables, tak ada pengecualian.
    expect(await db.select(db.weeklyChallenges).get(), isEmpty);
    // A3: splits (riwayat Bagi Tagihan) dan local_meta (pemilik data + watermark
    // restore) tersapu generik lewat loop allTables — tak ada pengecualian.
    expect(await db.select(db.splits).get(), isEmpty);
    expect(await db.select(db.localMeta).get(), isEmpty);
  });

  test('clearAllLocalData mempertahankan bahasa & kategori built-in', () async {
    await seedSemuaTabel();

    await db.clearAllLocalData();

    // Bahasa itu preferensi device, bukan data akun — sengaja bertahan.
    final prefs = await db.select(db.preferences).getSingle();
    expect(prefs.language, 'en');
    // Sisa profil di baris singleton itu data akun — wajib kembali ke default.
    expect(prefs.displayName, isNull);

    // Built-in bertahan (label bersama, bukan milik siapa pun); kategori buatan
    // pengguna ikut terhapus karena ia data akun.
    final kategori = await db.select(db.categories).get();
    expect(kategori.map((c) => c.slug), isNot(contains('kopi-senin')));
    expect(kategori, isNotEmpty);
    expect(kategori.every((c) => c.isBuiltIn), isTrue);
  });

  Future<Map<String, String>> meta() async => {
    for (final m in await db.select(db.localMeta).get()) m.key: m.value,
  };

  test('sapuan dengan signingOutUid → tabel kosong dan barisnya ada', () async {
    await seedSemuaTabel();
    await db.clearAllLocalData(signingOutUid: 'u-lama');
    expect(await db.select(db.transactions).get(), isEmpty);
    // Pemilik lama ikut tersapu; hanya penanda keluar yang tersisa.
    expect(await meta(), {kLocalMetaSignOutPendingUid: 'u-lama'});
  });

  test('sapuan gagal → data utuh dan barisnya tidak ada', () async {
    await seedSemuaTabel();
    await db.customStatement(
      'CREATE TRIGGER gagal BEFORE INSERT ON preferences '
      "BEGIN SELECT RAISE(ABORT, 'gagal'); END",
    );
    await expectLater(
      db.clearAllLocalData(signingOutUid: 'u-lama'),
      throwsA(anything),
    );
    expect(await db.select(db.transactions).get(), hasLength(1));
    expect(await meta(), {'owner_uid': 'u-lama'});
  });

  test('VACUUM gagal → sapuan sukses, data kosong', () async {
    await db.close();
    db = AppDatabase(NativeDatabase.memory().interceptWith(_VacuumGagal()));
    await seedSemuaTabel();
    await db.clearAllLocalData();
    expect(await db.select(db.transactions).get(), isEmpty);
  });

  // Tripwire, bukan uji perilaku: memaksa penambah tabel BARU mengambil
  // keputusan sadar — "data akun (ikut terhapus)" atau "milik device
  // (dikecualikan)" — lalu memperbarui kedua test di atas. Tanpa ini, tabel
  // ke-9 bisa lahir tanpa seorang pun memikirkan nasibnya saat pindah akun.
  test('daftar tabel tak berubah diam-diam', () {
    expect(db.allTables.map((t) => t.actualTableName).toSet(), {
      'app_settings',
      'sync_queue',
      'transactions',
      'goals',
      'budget_limits',
      'categories',
      'preferences',
      'bills',
      'streak_day_marks',
      'streak_meta',
      'weekly_challenges',
      'splits',
      'local_meta',
    });
  });

  group('migrasi v8→v9 (#234)', () {
    // Skema app_settings persis bentuk v8 (semua kolom KECUALI dua partial).
    const createV8 = '''
      CREATE TABLE app_settings (
        id INTEGER NOT NULL PRIMARY KEY,
        locale TEXT NOT NULL DEFAULT 'id',
        theme_mode TEXT NOT NULL DEFAULT 'system',
        onboarding_completed INTEGER NOT NULL DEFAULT 0,
        monthly_income INTEGER NOT NULL DEFAULT 0,
        payment_date INTEGER NOT NULL DEFAULT 1,
        fixed_expenses INTEGER NOT NULL DEFAULT 0,
        emergency_fund_pct REAL NOT NULL DEFAULT 0.10,
        onboarding_created_at INTEGER,
        reminder_enabled INTEGER NOT NULL DEFAULT 1,
        reminder_hour INTEGER NOT NULL DEFAULT 20,
        reminder_minute INTEGER NOT NULL DEFAULT 0,
        rent_expense INTEGER NOT NULL DEFAULT 0,
        utilities_expense INTEGER NOT NULL DEFAULT 0,
        internet_expense INTEGER NOT NULL DEFAULT 0,
        phone_expense INTEGER NOT NULL DEFAULT 0,
        other_fixed_expense INTEGER NOT NULL DEFAULT 0,
        survival_mode_activated_at INTEGER
      )
    ''';

    test(
      'upgrade menambah kolom partial (NULL) & mempertahankan data budget',
      () async {
        final raw = sqlite3.openInMemory();
        raw.execute(createV8);
        // DB v8 nyata SELALU punya tabel categories (dibuat di from<7, +icon_slug
        // di from<8). Fixture wajib memuatnya agar migrasi 8→12 (yang kini re-seed
        // categories di from<12) tidak gagal "no such table".
        raw.execute('''
        CREATE TABLE categories (
          id             INTEGER PRIMARY KEY AUTOINCREMENT,
          slug           TEXT NOT NULL,
          label_key      TEXT,
          label_override TEXT,
          is_built_in    INTEGER NOT NULL DEFAULT 1,
          is_limitable   INTEGER NOT NULL DEFAULT 0,
          type           TEXT NOT NULL DEFAULT 'expense',
          sort_order     INTEGER NOT NULL DEFAULT 0,
          icon_slug      TEXT,
          UNIQUE(slug)
        )
      ''');
        raw.execute(_createGoalsPreV13);
        raw.execute(_createTransactionsPreV14);
        raw.execute(
          'INSERT INTO app_settings '
          '(id, monthly_income, payment_date, fixed_expenses, rent_expense, '
          'onboarding_completed) '
          'VALUES (1, 3000000, 25, 1000000, 1000000, 1)',
        );
        raw.execute('PRAGMA user_version = 8');

        // Membuka AppDatabase di atas DB v8 → migrasi 8→9 berjalan saat query.
        final migrated = AppDatabase(NativeDatabase.opened(raw));
        addTearDown(migrated.close);

        final row = await (migrated.select(
          migrated.appSettings,
        )..where((t) => t.id.equals(1))).getSingleOrNull();

        expect(row, isNotNull);
        // Data existing v8 TIDAK hilang saat upgrade.
        expect(row!.monthlyIncome, 3000000);
        expect(row.paymentDate, 25);
        expect(row.rentExpense, 1000000);
        expect(row.onboardingCompleted, true);
        // Kolom baru v9 ADA & NULL (bukan crash NOT NULL).
        // Kalau migrasi tak jalan, baca kolom ini akan throw "no such column".
        expect(row.partialOnboardingStep, isNull);
        expect(row.partialOnboardingAt, isNull);
      },
    );
  });

  group('seed kategori built-in', () {
    test('fresh install (onCreate) men-seed 8 kategori built-in', () async {
      // Fresh in-memory DB → onCreate berjalan saat query pertama.
      final cats = await db.select(db.categories).get();

      expect(
        cats,
        hasLength(8),
        reason:
            'onCreate harus men-seed 8 kategori built-in — '
            'tanpa ini fresh install punya tabel categories kosong',
      );

      final slugs = cats.map((c) => c.slug).toSet();
      expect(slugs, {
        'food',
        'transport',
        'shopping',
        'health',
        'internet',
        'other',
        'fixed',
        'income',
      });

      // 6 kategori expense limitable; 'fixed' & 'income' tidak limitable.
      final limitable = cats.where((c) => c.isLimitable).map((c) => c.slug);
      expect(limitable, hasLength(6));
      expect(limitable, isNot(contains('fixed')));
      expect(limitable, isNot(contains('income')));

      // Semua seed adalah built-in.
      expect(cats.every((c) => c.isBuiltIn), isTrue);
      // 'income' bertipe income; sisanya expense.
      final income = cats.firstWhere((c) => c.slug == 'income');
      expect(income.type, 'income');
    });
  });

  group('migrasi v11→v12 (heal categories kosong)', () {
    // Skema categories persis bentuk v11 (8 kolom v7 + icon_slug dari v8).
    const createV11Categories = '''
      CREATE TABLE categories (
        id             INTEGER PRIMARY KEY AUTOINCREMENT,
        slug           TEXT NOT NULL,
        label_key      TEXT,
        label_override TEXT,
        is_built_in    INTEGER NOT NULL DEFAULT 1,
        is_limitable   INTEGER NOT NULL DEFAULT 0,
        type           TEXT NOT NULL DEFAULT 'expense',
        sort_order     INTEGER NOT NULL DEFAULT 0,
        icon_slug      TEXT,
        UNIQUE(slug)
      )
    ''';

    test(
      'upgrade men-seed built-in ke DB v11 yang categories-nya kosong',
      () async {
        final raw = sqlite3.openInMemory();
        raw.execute(createV11Categories);
        raw.execute(_createGoalsPreV13);
        raw.execute(_createTransactionsPreV14);
        raw.execute('CREATE TABLE app_settings (id INTEGER PRIMARY KEY)');
        raw.execute('PRAGMA user_version = 11');

        // Buka AppDatabase di atas DB v11 → migrasi 11→12 re-seed kategori.
        final migrated = AppDatabase(NativeDatabase.opened(raw));
        addTearDown(migrated.close);

        final cats = await migrated.select(migrated.categories).get();
        expect(
          cats,
          hasLength(8),
          reason:
              'migrasi from<12 harus men-seed built-in untuk '
              'menyembuhkan fresh install lama yang terlanjur kosong',
        );
        expect(cats.map((c) => c.slug).toSet(), {
          'food',
          'transport',
          'shopping',
          'health',
          'internet',
          'other',
          'fixed',
          'income',
        });
      },
    );

    test(
      're-seed idempoten — kategori built-in yang sudah ada tidak dobel',
      () async {
        final raw = sqlite3.openInMemory();
        raw.execute(createV11Categories);
        raw.execute(_createGoalsPreV13);
        raw.execute(_createTransactionsPreV14);
        raw.execute('CREATE TABLE app_settings (id INTEGER PRIMARY KEY)');
        // Sudah ada 'food' (kasus DB yang seed-nya jalan via jalur onUpgrade<7).
        raw.execute(
          "INSERT INTO categories (slug, label_key, is_built_in, is_limitable, "
          "type, sort_order) VALUES ('food','category_food',1,1,'expense',0)",
        );
        raw.execute('PRAGMA user_version = 11');

        final migrated = AppDatabase(NativeDatabase.opened(raw));
        addTearDown(migrated.close);

        final cats = await migrated.select(migrated.categories).get();
        // Tetap 8 (bukan 9) — INSERT OR IGNORE tidak menduplikasi 'food'.
        expect(cats, hasLength(8));
        expect(cats.where((c) => c.slug == 'food'), hasLength(1));
      },
    );
  });
}
