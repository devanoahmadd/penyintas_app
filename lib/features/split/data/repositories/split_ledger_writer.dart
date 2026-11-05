import 'dart:async';
import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:drift/drift.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/constants/split_link.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/error/tanpa_isi.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/utils/app_clock.dart';
import 'package:penyintas_app/core/utils/date_helper.dart';
import 'package:penyintas_app/features/split/data/models/split_model.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/domain/entities/deleted_split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/entities/record_share_outcome.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_invalid_reason.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_result.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_outcome.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_request.dart';
import 'package:penyintas_app/features/split/domain/entities/split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/services/split_calculator.dart';
import 'package:penyintas_app/features/split/domain/services/split_day_key.dart';
import 'package:penyintas_app/features/split/domain/services/split_text_limits.dart';
import 'package:penyintas_app/features/split/domain/services/split_tx_date.dart';
import 'package:penyintas_app/features/transaction/data/models/transaction_model.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

/// P16 — seam KHUSUS TEST: satu-satunya cara jujur membuktikan atomisitas
/// (S-A4) dan race sesi (K4) tanpa mock Drift. Produksi selalu null.
class SplitLedgerDebugHooks {
  const SplitLedgerDebugHooks({this.beforeTransaction, this.afterSplitWrite});

  /// Dipanggil setelah token ditangkap, sebelum transaksi dimulai.
  final Future<void> Function()? beforeTransaction;

  /// Dipanggil di DALAM transaksi, setelah baris split ditulis.
  final Future<void> Function()? afterSplitWrite;
}

sealed class _Persiapan {}

final class _Siap extends _Persiapan {
  _Siap(this.title, this.draft, this.result, this.payload, this.paidByMe);
  final String title;
  final SplitDraft draft;
  final SplitResult result;
  final SplitPayload payload;
  final bool paidByMe;
}

final class _TakSah extends _Persiapan {
  _TakSah(this.alasan);
  final List<SplitInvalidReason> alasan;
}

final class _TeksTakSah extends _Persiapan {}

/// V20 — dilempar di DALAM transaksi sebelum tulisan apa pun.
class _TanggalDitolak implements Exception {
  const _TanggalDitolak();
}

/// §6.4 — outbox atomik. SATU komponen untuk semua tulisan split & transaksi
/// tertaut `split_{id}`: data + baris `SyncQueue` dalam satu transaksi Drift,
/// cek sesi di dalamnya, lalu `requestFlush` fire-and-forget. Jalur split
/// SELALU lewat antrean — tak pernah push langsung.
class SplitLedgerWriter {
  SplitLedgerWriter({
    required AppDatabase db,
    required SessionGuard session,
    required AppClock clock,
    required Future<void> Function() requestFlush,
    SplitLedgerDebugHooks? debugHooks,
    // Seam test (pola `SyncService.recordError`, P16); produksi = Crashlytics.
    void Function(Object error, StackTrace stack)? recordError,
  }) : _db = db,
       _session = session,
       _clock = clock,
       _requestFlush = requestFlush,
       _hooks = debugHooks,
       _log = recordError ?? _keCrashlytics;

  final AppDatabase _db;
  final SessionGuard _session;
  final AppClock _clock;
  final Future<void> Function() _requestFlush;
  final SplitLedgerDebugHooks? _hooks;
  final void Function(Object, StackTrace) _log;

  static void _keCrashlytics(Object e, StackTrace s) {
    try {
      FirebaseCrashlytics.instance.recordError(e, s);
    } catch (_) {}
  }

  String _splitPath(String uid, String id) => 'users/$uid/splits/$id';
  String _txPath(String uid, String txId) => 'users/$uid/transactions/$txId';

  Future<Split?> _splitRow(String id) =>
      (_db.select(_db.splits)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<Transaction?> _txRow(String splitId) => (_db.select(
    _db.transactions,
  )..where((t) => t.txId.equals(splitTxIdOf(splitId)))).getSingleOrNull();

  Future<void> _antre({
    required String itemId,
    required String path,
    required Map<String, dynamic> data,
    required SyncOperation op,
  }) => _db
      .into(_db.syncQueue)
      .insert(
        SyncQueueCompanion.insert(
          itemId: itemId,
          collectionPath: path,
          data: jsonEncode(data),
          operation: op,
          createdAt: _clock.now(),
        ),
      );

  /// Langkah 4 §6.4 — pemanggil tulis TIDAK menunggu flush. `Future.sync`
  /// mengubah lemparan SINKRON jadi Future gagal yang ikut ditelan; tanpa
  /// itu lemparan merambat ke `catch` commitSave → `Left` padahal data
  /// sudah ter-commit.
  void _flushNanti() {
    unawaited(
      Future.sync(
        _requestFlush,
      ).catchError((Object e, StackTrace s) => _log(tanpaIsi(e), s)),
    );
  }

  /// Normalisasi + validasi + snapshot, TANPA I/O.
  _Persiapan _siapkan(SplitSaveRequest req) {
    final title = cleanText(req.title); // V7
    if (!fitsTitle(title)) return _TeksTakSah();
    if (!isValidSplitDayKey(req.dayKey)) return _TeksTakSah(); // V20
    final meName = normalizeMeName(req.displayName);
    final draft = SplitCalculator.normalize(req.draft);
    final result = SplitCalculator.compute(
      draft,
      selfNameKeys: SplitCalculator.selfNameKeysFor(meName),
    );
    if (!result.isValid) return _TakSah(result.invalidReasons);
    final payload = SplitPayload(
      draft: draft,
      result: SplitSnapshot(
        cv: SplitCalculator.calculatorVersion,
        grandTotal: result.grandTotal,
        shares: result.shares,
        meName: meName,
      ),
    );
    final paidByMe = draft.participants
        .firstWhere((p) => p.id == draft.payerId)
        .isMe;
    // Klien ⊆ codec: apa pun yang akan ditulis WAJIB lolos pembaca sendiri
    // (nama teman kepanjangan, item tanpa nama, dsb. ditolak di sini).
    final cek = SplitPayloadCodec.decode(
      SplitPayloadCodec.encode(payload),
      columns: SplitColumns(
        mode: draft.mode.wire,
        paidByMe: paidByMe,
        total: result.grandTotal,
        myShare: result.myShare,
      ),
    );
    if (cek is SplitDecodeCorrupt) {
      _log(
        StateError('payload ditolak codec: ${cek.reason}'),
        StackTrace.current,
      );
      return _TeksTakSah();
    }
    return _Siap(title, draft, result, payload, paidByMe);
  }

  /// V20 — `dayKey` boleh di depan hari ini HANYA bila sama dengan baris
  /// lama (split restore dari zona lebih timur / jam dimundurkan); memindah
  /// ke masa depan ditolak — split mencatat kejadian yang sudah terjadi.
  bool _tanggalBoleh(int dayKey, Split? lama, DateTime now) =>
      dayKey <= localDayKey(now) || lama?.dayKey == dayKey;

  /// E8 tahap 1 — murni baca, NOL tulisan.
  Future<Either<Failure, SplitSaveOutcome>> previewSave(
    SplitSaveRequest req,
  ) async {
    try {
      final siap = _siapkan(req);
      if (siap is _TakSah) return Right(SplitSaveInvalid(siap.alasan));
      if (siap is! _Siap) return const Left(ValidationFailure());
      if (!_tanggalBoleh(req.dayKey, await _splitRow(req.id), _clock.now())) {
        return const Left(ValidationFailure());
      }
      final tx = await _txRow(req.id);
      if (tx != null && siap.result.myShare == 0) {
        return Right(SplitSaveNeedsConfirm(tx.amount));
      }
      return const Right(SplitSaveOk());
    } catch (e, s) {
      _log(tanpaIsi(e), s);
      return const Left(CacheFailure());
    }
  }

  /// E8 tahap 2 + §6.4 — satu unit kerja atomik.
  Future<Either<Failure, SplitSaveOutcome>> commitSave(
    SplitSaveRequest req,
  ) async {
    try {
      final token = _session.capture();
      if (token == null) return const Left(NotSignedInFailure());
      // Di DALAM `try`: draft cacat (payerId asing, tanpa Aku) membuat
      // `_siapkan`/kalkulator melempar `StateError` — kontraknya tetap
      // `Either` (CacheFailure, sama dengan previewSave), nol tulisan.
      final siap = _siapkan(req);
      if (siap is _TakSah) return Right(SplitSaveInvalid(siap.alasan));
      if (siap is! _Siap) return const Left(ValidationFailure());
      await _hooks?.beforeTransaction?.call();
      final hasil = await _db.transaction<SplitSaveOutcome>(() async {
        final now = _clock.now();
        final lama = await _splitRow(req.id);
        if (!_tanggalBoleh(req.dayKey, lama, now)) {
          throw const _TanggalDitolak(); // V20
        }
        final txLama = await _txRow(req.id);
        final myShare = siap.result.myShare;
        if (txLama != null && myShare == 0 && !req.deleteRecordIfZero) {
          return SplitSaveNeedsConfirm(txLama.amount); // tanpa tulisan
        }
        final model = SplitModel(
          id: req.id,
          title: siap.title,
          dayKey: req.dayKey,
          mode: siap.draft.mode,
          total: siap.result.grandTotal,
          myShare: myShare,
          paidByMe: siap.paidByMe,
          payloadJson: jsonEncode(SplitPayloadCodec.encode(siap.payload)),
          payloadState: SplitPayloadState.ok,
          createdAt: lama?.createdAt ?? now,
          updatedAt: now,
        );
        await _db.into(_db.splits).insertOnConflictUpdate(model.toCompanion());
        await _hooks?.afterSplitWrite?.call();
        // C1 — SELALU `create` (= set penuh tanpa merge) dari baris BACA ULANG.
        final baris = (await _splitRow(req.id))!;
        await _antre(
          itemId: req.id,
          path: _splitPath(token.uid, req.id),
          data: SplitModel.fromRow(baris).toFirestore(),
          op: SyncOperation.create,
        );
        if (txLama != null) {
          if (myShare == 0) {
            await (_db.delete(
              _db.transactions,
            )..where((t) => t.txId.equals(txLama.txId))).go();
            await _antre(
              itemId: txLama.txId,
              path: _txPath(token.uid, txLama.txId),
              data: const {},
              op: SyncOperation.delete,
            );
          } else {
            await _perbaruiTxTertaut(
              txLama,
              myShare: myShare,
              dayKey: req.dayKey,
              judulLama: lama?.title ?? '',
              judulBaru: siap.title,
              now: now,
            );
            final txBaru = (await _txRow(req.id))!;
            await _antre(
              itemId: txBaru.txId,
              path: _txPath(token.uid, txBaru.txId),
              data: TransactionModel.fromDrift(txBaru).toFirestore(),
              op: SyncOperation.update,
            );
          }
        }
        _session.ensureCurrent(token); // K4 — DI DALAM transaksi, terakhir
        return const SplitSaveOk();
      });
      if (hasil is SplitSaveOk) _flushNanti();
      return Right(hasil);
    } on SessionChangedException {
      return const Left(SessionChangedFailure());
    } on _TanggalDitolak {
      return const Left(ValidationFailure());
    } catch (e, s) {
      _log(tanpaIsi(e), s);
      return const Left(CacheFailure());
    }
  }

  /// K3b — update PARSIAL: hanya `amount`, `date` (bila hari pindah),
  /// `updatedAt`, `isSynced` (P1), dan `note` menurut L5. Kategori, catatan
  /// hasil edit pengguna, `createdAt`, `isFixed`, `goalId`, `sourceSplitId`
  /// tak mungkin tertimpa. `insertOnConflictUpdate` DILARANG di jalur ini.
  Future<void> _perbaruiTxTertaut(
    Transaction tx, {
    required int myShare,
    required int dayKey,
    required String judulLama,
    required String judulBaru,
    required DateTime now,
  }) {
    final tanggal = localDayKey(tx.date) == dayKey
        ? tx.date
        : splitTxDate(dayKey: dayKey, wallTime: tx.date, now: now);
    // L5 — "ikut selama belum diubah": catatan mengikuti judul HANYA bila
    // masih sama dengan judul lama (keduanya kosong/null juga dihitung sama).
    final noteIkut = (tx.note ?? '') == judulLama;
    return (_db.update(
      _db.transactions,
    )..where((t) => t.txId.equals(tx.txId))).write(
      TransactionsCompanion(
        amount: Value(myShare),
        date: Value(tanggal),
        updatedAt: Value(now),
        isSynced: const Value(false),
        note: noteIkut
            ? Value(judulBaru.isEmpty ? null : judulBaru)
            : const Value.absent(),
      ),
    );
  }

  // ── §6.5 K5d-c — himpunan id yang dihapus di sesi ini ──────────────────
  // Satu-satunya state di singleton ini; dikosongkan OTOMATIS saat epoch
  // berubah (logout), jadi tak pernah membawa id akun lama ke akun baru.
  final _terhapus = <String>{};
  int _epochTerhapus = 0;

  Set<String> get _himpunanTerhapus {
    if (_epochTerhapus != _db.sessionEpoch) {
      _terhapus.clear();
      _epochTerhapus = _db.sessionEpoch;
    }
    return _terhapus;
  }

  /// Dipakai restore (§6.5 langkah 4c).
  bool wasDeletedThisSession(String id) => _himpunanTerhapus.contains(id);

  /// N4 — "Catat bagianku".
  Future<Either<Failure, RecordShareOutcome>> recordMyShare({
    required String splitId,
    required String category,
  }) async {
    try {
      final token = _session.capture();
      if (token == null) return const Left(NotSignedInFailure());
      await _hooks?.beforeTransaction?.call();
      final hasil = await _db.transaction<RecordShareOutcome>(() async {
        final baris = await _splitRow(splitId);
        if (baris == null ||
            baris.myShare == 0 ||
            baris.payloadState != SplitPayloadState.ok.code) {
          return RecordShareOutcome.nothingToRecord; // penolakan defensif
        }
        if (await _txRow(splitId) != null) {
          return RecordShareOutcome.alreadyRecorded;
        }
        final now = _clock.now();
        final judul = baris.title.trim();
        final model = TransactionModel(
          id: splitTxIdOf(splitId),
          amount: baris.myShare,
          category: category,
          type: TransactionType.expense,
          // L5 — judul PENGGUNA; judul default tak di-bake (terikat locale).
          note: judul.isEmpty ? null : judul,
          date: splitTxDate(dayKey: baris.dayKey, wallTime: now, now: now),
          // N4 — eksplisit: menentukan transaksi split dihitung predikat A4.
          isFixed: false,
          isSynced: false,
          createdAt: now,
          updatedAt: now,
          goalId: null,
          sourceSplitId: splitId,
        );
        await _db.into(_db.transactions).insert(model.toDriftCompanion());
        final tx = (await _txRow(splitId))!;
        // C1 — `create` = set penuh: dokumen split_{id} lama di cloud (mis.
        // setelah instal ulang) diganti utuh, tak tercampur kategori lama.
        await _antre(
          itemId: tx.txId,
          path: _txPath(token.uid, tx.txId),
          data: TransactionModel.fromDrift(tx).toFirestore(),
          op: SyncOperation.create,
        );
        _session.ensureCurrent(token); // K4 — DI DALAM transaksi, terakhir
        return RecordShareOutcome.recorded;
      });
      if (hasil == RecordShareOutcome.recorded) _flushNanti();
      return Right(hasil);
    } on SessionChangedException {
      return const Left(SessionChangedFailure());
    } catch (e, s) {
      _log(tanpaIsi(e), s);
      return const Left(CacheFailure());
    }
  }

  /// S-D7 / E17 — mengembalikan snapshot untuk Urungkan.
  Future<Either<Failure, DeletedSplitSnapshot>> delete({
    required String splitId,
    required bool alsoDeleteTx,
  }) async {
    try {
      final token = _session.capture();
      if (token == null) return const Left(NotSignedInFailure());
      await _hooks?.beforeTransaction?.call();
      final snapshot = await _db.transaction<DeletedSplitSnapshot?>(() async {
        final baris = await _splitRow(splitId);
        if (baris == null) return null;
        final tx = alsoDeleteTx ? await _txRow(splitId) : null;
        await (_db.delete(_db.splits)..where((t) => t.id.equals(splitId))).go();
        await _antre(
          itemId: splitId,
          path: _splitPath(token.uid, splitId),
          data: const {},
          op: SyncOperation.delete,
        );
        if (tx != null) {
          await (_db.delete(
            _db.transactions,
          )..where((t) => t.txId.equals(tx.txId))).go();
          await _antre(
            itemId: tx.txId,
            path: _txPath(token.uid, tx.txId),
            data: const {},
            op: SyncOperation.delete,
          );
        }
        // Di DALAM transaksi: restore yang berjalan setelah commit ini pasti
        // melihat id-nya (transaksi Drift berseri).
        _himpunanTerhapus.add(splitId);
        _session.ensureCurrent(token); // K4 — DI DALAM transaksi, terakhir
        return DeletedSplitSnapshot(
          split: SplitModel.fromRow(baris).toRowData(),
          transaction: tx == null
              ? null
              : TransactionModel.fromDrift(tx).toEntity(),
          token: token,
        );
      });
      if (snapshot == null) return const Left(CacheFailure());
      _flushNanti();
      return Right(snapshot);
    } on SessionChangedException {
      _himpunanTerhapus.remove(splitId);
      return const Left(SessionChangedFailure());
    } catch (e, s) {
      _himpunanTerhapus.remove(splitId);
      _log(tanpaIsi(e), s);
      return const Left(CacheFailure());
    }
  }

  /// V2 — perintah `delete` yang BELUM terkirim untuk [path] dibatalkan.
  Future<void> _batalkanDeleteTertunda(String path) =>
      (_db.delete(_db.syncQueue)..where(
            (q) =>
                q.collectionPath.equals(path) &
                q.operation.equalsValue(SyncOperation.delete),
          ))
          .go();

  /// S-D7 + V2 — commit ulang snapshot lewat unit kerja yang sama; semantik
  /// "batalkan perintah yang belum terkirim" + tetap antre `create`.
  Future<Either<Failure, Unit>> undoDelete(DeletedSplitSnapshot snap) async {
    final id = snap.split.id;
    try {
      // Penjaga snapshot basi (pola d17dcb8): uid SAJA tak cukup — logout lalu
      // login akun yang sama menyamakan uid (E29).
      if (!_session.isCurrent(snap.token)) {
        return const Left(SessionChangedFailure());
      }
      // V2 — payload v2 / mata uang asing ditolak rules (v == 1, IDR); karena
      // K2c item itu akan macet selamanya sementara delete-nya sudah menghapus
      // salinan cloud. UI tak menawarkan Urungkan; ini pertahanan berlapis.
      if (snap.split.payloadState != SplitPayloadState.ok) {
        return const Left(ValidationFailure());
      }
      await _hooks?.beforeTransaction?.call();
      await _db.transaction(() async {
        // V2 — optimisasi: delete yang belum terkirim tak akan pernah terkirim
        // (tanpa churn cloud, tanpa onDocumentCreated ganda untuk transaksi).
        // `create` di bawah TETAP diantrekan: putaran sync yang sedang berjalan
        // bisa memegang salinan delete di memori — create sesudahnya (urut id,
        // path sama, K2a) menjamin hasil akhir = ada.
        await _batalkanDeleteTertunda(_splitPath(snap.token.uid, id));
        await _db
            .into(_db.splits)
            .insertOnConflictUpdate(
              SplitModel.fromRowData(snap.split).toCompanion(),
            );
        final baris = (await _splitRow(id))!;
        await _antre(
          itemId: id,
          path: _splitPath(snap.token.uid, id),
          data: SplitModel.fromRow(baris).toFirestore(),
          op: SyncOperation.create,
        );
        final tx = snap.transaction;
        if (tx != null && await _txRow(id) == null) {
          await _batalkanDeleteTertunda(_txPath(snap.token.uid, tx.id));
          await _db
              .into(_db.transactions)
              .insert(
                TransactionModel.fromEntity(
                  tx,
                ).copyWith(isSynced: false).toDriftCompanion(),
              );
          final txBaris = (await _txRow(id))!;
          await _antre(
            itemId: txBaris.txId,
            path: _txPath(snap.token.uid, txBaris.txId),
            data: TransactionModel.fromDrift(txBaris).toFirestore(),
            op: SyncOperation.create,
          );
        }
        _session.ensureCurrent(snap.token); // K4 — DI DALAM transaksi, terakhir
      });
      _himpunanTerhapus.remove(id);
      _flushNanti();
      return const Right(unit);
    } on SessionChangedException {
      return const Left(SessionChangedFailure());
    } catch (e, s) {
      _log(tanpaIsi(e), s);
      return const Left(CacheFailure());
    }
  }
}
