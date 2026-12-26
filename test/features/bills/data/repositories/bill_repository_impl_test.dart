import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/exceptions.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_local_datasource.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_remote_datasource.dart';
import 'package:penyintas_app/features/bills/data/models/bill_model.dart';
import 'package:penyintas_app/features/bills/data/repositories/bill_repository_impl.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_entity.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_progress.dart';
import 'package:penyintas_app/features/transaction/data/datasources/transaction_local_datasource.dart';

import '../../../../helpers/penulis.dart';

class _Remote extends Mock implements BillRemoteDatasource {}

class _Network extends Mock implements NetworkInfo {}

/// Menjalankan [sesudahSimpan] tepat sesudah baris tagihan ditulis.
class _LokalMenyela extends BillLocalDatasourceImpl {
  _LokalMenyela(super.db);
  void Function() sesudahSimpan = () {};

  @override
  Future<int> createBill(BillModel model) async {
    final id = await super.createBill(model);
    sesudahSimpan();
    return id;
  }
}

BillModel _billModel({
  String? cloudId,
  String name = 'Kos Bu Tini',
  int estimatedAmount = 750000,
  String category = 'kos',
  bool isFixedNeed = true,
  String? notes,
  DateTime? dueDate,
  Recurrence recurrence = Recurrence.monthly,
  int? installmentTotal,
  int installmentsPaid = 0,
  DateTime? recurrenceEndDate,
  int? dueDayOfMonth,
  int? reminderDaysBefore,
  bool reminderEnabled = true,
  BillStatus status = BillStatus.active,
  DateTime? createdAt,
  DateTime? updatedAt,
}) => BillModel(
  cloudId: cloudId,
  name: name,
  estimatedAmount: estimatedAmount,
  category: category,
  isFixedNeed: isFixedNeed,
  notes: notes,
  dueDate: dueDate ?? DateTime(2026, 8, 5),
  recurrence: recurrence,
  installmentTotal: installmentTotal,
  installmentsPaid: installmentsPaid,
  recurrenceEndDate: recurrenceEndDate,
  dueDayOfMonth: dueDayOfMonth,
  reminderDaysBefore: reminderDaysBefore,
  reminderEnabled: reminderEnabled,
  status: status,
  createdAt: createdAt ?? DateTime(2026, 7, 1),
  updatedAt: updatedAt ?? DateTime(2026, 7, 1),
);

void main() {
  late AppDatabase db;
  late AuthTiruan auth;
  late _LokalMenyela local;
  late _Remote remote;
  late _Network network;
  late BillRepositoryImpl repo;
  late List<Object> tercatat;

  setUp(() {
    tercatat = [];
    db = AppDatabase(NativeDatabase.memory());
    auth = authDengan('u1');
    local = _LokalMenyela(db);
    remote = _Remote();
    network = _Network();
    when(() => network.isConnected).thenAnswer((_) async => true);
    repo = BillRepositoryImpl(
      local: local,
      transactions: TransactionLocalDataSourceImpl(db),
      remote: remote,
      networkInfo: network,
      outbox: penulis(db, auth),
      session: SessionGuard(db: db, auth: auth),
      recordError: (e, _) => tercatat.add(e),
    );
  });
  tearDown(() => db.close());

  Future<List<SyncQueueData>> antrean() =>
      (db.select(db.syncQueue)..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
  Map<String, dynamic> isi(SyncQueueData q) =>
      jsonDecode(q.data) as Map<String, dynamic>;
  Future<List<Bill>> baris() => db.select(db.bills).get();
  Failure? gagal(Either<Failure, dynamic> r) => r.fold((f) => f, (_) => null);

  /// Tagihan yang sudah terkirim: antreannya kosong.
  Future<BillEntity> tagihan({String? cloudId = 'c1'}) async {
    final id = await local.createBill(_billModel(cloudId: cloudId));
    if (cloudId == null) {
      await db
          .update(db.bills)
          .write(const BillsCompanion(cloudId: Value(null)));
    }
    return (await local.findEntityById(id))!;
  }

  test('buat → mengembalikan id lokal dan mengantre create '
      'bills/<cloudId>', () async {
    final r = await repo.createBill(_billModel());
    final b = (await baris()).single;
    expect(r, Right<Failure, int>(b.id));
    final q = (await antrean()).single;
    expect(b.cloudId, isNotEmpty);
    expect(
      (q.operation, q.collectionPath, q.itemId),
      (SyncOperation.create, 'users/u1/bills/${b.cloudId}', b.cloudId),
    );
    expect(isi(q)['name'], 'Kos Bu Tini');
  });

  test('ubah → item update berisi baris tersimpan', () async {
    final b = await tagihan();
    final r = await repo.updateBill(
      id: b.id,
      seen: BillProgress.of(b),
      model: _billModel(name: 'Kos baru', dueDate: DateTime(2026, 8, 9)),
    );
    expect(r, const Right<Failure, void>(null));
    final kini = (await baris()).single;
    expect((kini.name, kini.dueDate), ('Kos baru', DateTime(2026, 8, 9)));
    final q = (await antrean()).single;
    expect(
      (q.operation, q.collectionPath),
      (SyncOperation.update, 'users/u1/bills/c1'),
    );
    expect(isi(q), BillModel.fromRow(kini).toFirestore());
  });

  test('ubah tagihan yang sudah dihapus → BillChangedFailure, antrean '
      'kosong', () async {
    final b = await tagihan();
    await db.delete(db.bills).go();
    final r = await repo.updateBill(
      id: b.id,
      seen: BillProgress.of(b),
      model: _billModel(),
    );
    expect(gagal(r), isA<BillChangedFailure>());
    expect(await antrean(), isEmpty);
  });

  test('ubah sesudah tagihan dibayar (seen lama) → BillChangedFailure, baris '
      'dan antrean tidak berubah', () async {
    final b = await tagihan();
    await db
        .update(db.bills)
        .write(
          BillsCompanion(
            dueDate: Value(DateTime(2026, 9, 5)),
            installmentsPaid: const Value(1),
          ),
        );
    final sebelum = await baris();
    final r = await repo.updateBill(
      id: b.id,
      seen: BillProgress.of(b),
      model: _billModel(name: 'Kos baru'),
    );
    expect(gagal(r), isA<BillChangedFailure>());
    expect(await baris(), sebelum);
    expect(await antrean(), isEmpty);
  });

  test('ubah dengan installmentsPaid dan status lama di model → kedua kolom '
      'tidak tertimpa', () async {
    final b = await tagihan();
    await db
        .update(db.bills)
        .write(const BillsCompanion(installmentsPaid: Value(4)));
    final kini = (await local.findEntityById(b.id))!;
    await repo.updateBill(
      id: b.id,
      seen: BillProgress.of(kini),
      model: _billModel(installmentsPaid: 0, status: BillStatus.completed),
    );
    final sesudah = (await baris()).single;
    expect((sesudah.installmentsPaid, sesudah.status), (4, 'active'));
    expect(isi((await antrean()).single)['installmentsPaid'], 4);
  });

  test('ubah tagihan tanpa cloudId → UUID dibuat, baris dan item memakai id '
      'yang sama', () async {
    final b = await tagihan(cloudId: null);
    await repo.updateBill(
      id: b.id,
      seen: BillProgress.of(b),
      model: _billModel(),
    );
    final cloudId = (await baris()).single.cloudId;
    expect(cloudId, isNotEmpty);
    expect((await antrean()).single.collectionPath, 'users/u1/bills/$cloudId');
  });

  test('hapus → item delete dengan cloudId yang benar', () async {
    final b = await tagihan();
    expect(await repo.deleteBill(b.id), const Right<Failure, void>(null));
    expect(await baris(), isEmpty);
    final q = (await antrean()).single;
    expect(
      (q.operation, q.collectionPath),
      (SyncOperation.delete, 'users/u1/bills/c1'),
    );
  });

  test('hapus tanpa cloudId → hanya lokal; hapus yang sudah tiada → '
      'berhasil tanpa antrean', () async {
    final b = await tagihan(cloudId: null);
    for (var i = 0; i < 2; i++) {
      expect(await repo.deleteBill(b.id), const Right<Failure, void>(null));
    }
    expect(await baris(), isEmpty);
    expect(await antrean(), isEmpty);
  });

  test('sesi berganti di tengah → tagihan tidak tersimpan', () async {
    final lain = UserTiruan();
    when(() => lain.uid).thenReturn('u2');
    local.sesudahSimpan = () => when(() => auth.currentUser).thenReturn(lain);
    final r = await repo.createBill(_billModel());
    expect(gagal(r), isA<SessionChangedFailure>());
    expect(await baris(), isEmpty);
    expect(await antrean(), isEmpty);
  });

  test('remote tidak dipanggil saat menulis', () async {
    final id = (await repo.createBill(_billModel())).getOrElse(() => 0);
    final b = (await local.findEntityById(id))!;
    await repo.updateBill(
      id: id,
      seen: BillProgress.of(b),
      model: _billModel(),
    );
    await repo.deleteBill(id);
    expect(await antrean(), hasLength(3));
    verifyZeroInteractions(remote);
  });

  group('syncBillsFromRemote (pull-all-on-first-sync)', () {
    test('lokal sudah berisi → Right(0), remote TIDAK disentuh', () async {
      await tagihan();
      expect(await repo.syncBillsFromRemote(), const Right<Failure, int>(0));
      verifyNever(() => remote.getBills());
    });

    test('lokal kosong + offline → Right(0), remote TIDAK disentuh', () async {
      when(() => network.isConnected).thenAnswer((_) async => false);
      expect(await repo.syncBillsFromRemote(), const Right<Failure, int>(0));
      verifyNever(() => remote.getBills());
    });

    test('lokal kosong + online → pull semua, Right(n)', () async {
      when(
        () => remote.getBills(),
      ).thenAnswer((_) async => [_billModel(cloudId: 'c1')]);
      expect(await repo.syncBillsFromRemote(), const Right<Failure, int>(1));
      expect((await baris()).single.cloudId, 'c1');
      expect(await antrean(), isEmpty);
    });

    test('remote kosong → Right(0)', () async {
      when(() => remote.getBills()).thenAnswer((_) async => const []);
      expect(await repo.syncBillsFromRemote(), const Right<Failure, int>(0));
    });

    test('remote melempar ServerException → Left(ServerFailure)', () async {
      when(() => remote.getBills()).thenThrow(const ServerException('boom'));
      expect(gagal(await repo.syncBillsFromRemote()), isA<ServerFailure>());
    });
  });

  test('watchActiveBills memancarkan Right(list)', () async {
    final b = await tagihan();
    expect((await repo.watchActiveBills().first).getOrElse(() => []), [b]);
  });

  test('tarikan gagal ditulis → isi tagihan tidak ikut tercatat', () async {
    await db.customStatement(
      "CREATE TRIGGER gagal BEFORE INSERT ON bills "
      "BEGIN SELECT RAISE(ABORT, 'penuh'); END",
    );
    when(
      () => remote.getBills(),
    ).thenAnswer((_) async => [_billModel(cloudId: 'b1', name: 'Rahasia')]);

    final r = await repo.syncBillsFromRemote();

    expect(r.fold((f) => f, (_) => null), isA<CacheFailure>());
    expect(tercatat, hasLength(1));
    expect('${tercatat.single}', isNot(contains('Rahasia')));
  });
}
