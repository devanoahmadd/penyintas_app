import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/error/tanpa_isi.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/session/session_token.dart';
import 'package:penyintas_app/features/split/data/datasources/split_local_datasource.dart';
import 'package:penyintas_app/features/split/data/datasources/split_remote_datasource.dart';
import 'package:penyintas_app/features/split/data/models/split_model.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/data/repositories/split_ledger_writer.dart';
import 'package:penyintas_app/features/split/domain/entities/deleted_split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/entities/record_share_outcome.dart';
import 'package:penyintas_app/features/split/domain/entities/split_defaults.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_load.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_monthly_summary.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_outcome.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_request.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';
import 'package:penyintas_app/features/split/domain/services/split_text_limits.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

class SplitRepositoryImpl implements SplitRepository {
  SplitRepositoryImpl({
    required SplitLocalDatasource local,
    required SplitRemoteDatasource remote,
    required SplitLedgerWriter writer,
    required NetworkInfo network,
    required SessionGuard session,
    void Function(Object error, StackTrace stack)? recordError,
  }) : _local = local,
       _remote = remote,
       _writer = writer,
       _network = network,
       _session = session,
       _recordError = recordError ?? _log;

  final SplitLocalDatasource _local;
  final SplitRemoteDatasource _remote;
  final SplitLedgerWriter _writer;
  final NetworkInfo _network;
  final SessionGuard _session;

  /// Seam test (pola `SyncService.recordError`, P16): produksi = Crashlytics;
  /// cara mengunci §7.2/K5e "TANPA isi payload/nama". Galat tangkapan selalu
  /// lewat [tanpaIsi] dulu.
  final void Function(Object, StackTrace) _recordError;

  /// Rules §7.1: `sourceSplitId.size() <= 64`. Split ber-id lebih panjang yang
  /// lolos restore lalu dicatat akan jadi item antrean `permission-denied`
  /// tanpa TTL dan macet.
  static const _kPanjangIdMaks = 64;

  static void _log(Object e, StackTrace s) {
    try {
      FirebaseCrashlytics.instance.recordError(e, s);
    } catch (_) {}
  }

  /// Galat stream → satu `Left` (bukan error yang mematikan BLoC).
  StreamTransformer<T, Either<Failure, T>> _keEither<T>() =>
      StreamTransformer.fromHandlers(
        handleData: (d, sink) => sink.add(Right(d)),
        handleError: (e, s, sink) {
          _recordError(tanpaIsi(e), s);
          sink.add(const Left(CacheFailure()));
        },
      );

  @override
  Stream<Either<Failure, List<SplitHeader>>> watchSplits() =>
      _local.watchHeaders().transform(_keEither());

  @override
  Stream<Either<Failure, List<SplitMonthlySummary>>> watchMonthlySummaries() =>
      _local.watchMonthlySummaries().transform(_keEither());

  @override
  Stream<Either<Failure, TransactionEntity?>> watchLinkedTransaction(
    String splitId,
  ) => _local
      .watchLinkedTransaction(splitId)
      .map((m) => m?.toEntity())
      .transform(_keEither());

  @override
  Stream<Either<Failure, SplitLoad>> watchSplit(String id) {
    var pernahAda = false;
    return _local
        .watchById(id)
        // #303 — sapuan logout juga "menghilangkan" baris, sesudah sesi
        // disegel. Emisi pertama selalu diteruskan agar `.first` tak gantung.
        .where((pasangan) {
          if (pasangan != null) return pernahAda = true;
          return !pernahAda || _session.capture() != null;
        })
        .map<SplitLoad>((pasangan) {
          if (pasangan == null) return const SplitMissing();
          final (m, tercatat) = pasangan;
          final header = m.toHeader(isRecorded: tercatat);
          if (m.payloadState != SplitPayloadState.ok) {
            return SplitUnopenable(header);
          }
          final hasil = m.decodePayload();
          return hasil is SplitDecodeOk
              ? SplitLoaded(SplitRecord(header: header, payload: hasil.payload))
              // I1 - kolom `ok` tapi decode kini gagal: header memakai status
              // hasil decode (kontrak SplitUnopenable: corrupt | newerVersion).
              : SplitUnopenable(
                  m.toHeader(isRecorded: tercatat, payloadState: hasil.state),
                );
        })
        .transform(_keEither());
  }

  @override
  Future<Either<Failure, SplitSaveOutcome>> previewSave(
    SplitSaveRequest request,
  ) => _writer.previewSave(request);

  @override
  Future<Either<Failure, SplitSaveOutcome>> commitSave(
    SplitSaveRequest request,
  ) => _writer.commitSave(request);

  @override
  Future<Either<Failure, RecordShareOutcome>> recordMyShare({
    required String splitId,
    required String category,
  }) => _writer.recordMyShare(splitId: splitId, category: category);

  @override
  Future<Either<Failure, DeletedSplitSnapshot>> deleteSplit({
    required String splitId,
    required bool alsoDeleteTx,
  }) => _writer.delete(splitId: splitId, alsoDeleteTx: alsoDeleteTx);

  @override
  Future<Either<Failure, Unit>> undoDeleteSplit(
    DeletedSplitSnapshot snapshot,
  ) => _writer.undoDelete(snapshot);

  @override
  Future<Either<Failure, SplitDefaults>> getDefaults() async {
    try {
      final mode = await _local.latestMode() ?? SplitMode.equal;
      var kategori = await _local.latestRecordedCategory();
      if (kategori != null && !await _local.isExpenseCategory(kategori)) {
        kategori = null;
      }
      if (kategori == null && await _local.isExpenseCategory('food')) {
        kategori = 'food';
      }
      kategori ??= await _local.firstExpenseCategory();
      return Right(SplitDefaults(mode: mode, category: kategori));
    } catch (e, s) {
      _recordError(tanpaIsi(e), s);
      return const Left(CacheFailure());
    }
  }

  @override
  Future<Either<Failure, List<String>>> getNameSuggestions({
    required Set<String> excludeNameKeys,
  }) async {
    try {
      final terlihat = {...excludeNameKeys};
      final hasil = <String>[];
      for (final m in await _local.recentByUpdatedAt(
        kSplitNameSuggestionScan,
      )) {
        final d = m.decodePayload();
        if (d is! SplitDecodeOk) continue; // E16 — dilewati diam-diam
        for (final p in d.payload.draft.participants) {
          if (p.isMe) continue;
          if (terlihat.add(nameKey(p.name))) {
            hasil.add(p.name);
            if (hasil.length == kSplitNameSuggestionMax) return Right(hasil);
          }
        }
      }
      return Right(hasil);
    } catch (e, s) {
      _recordError(tanpaIsi(e), s);
      return const Left(CacheFailure());
    }
  }

  @override
  Future<Either<Failure, int>> reevaluatePayloadStates() async {
    try {
      var berubah = 0;
      for (final m in await _local.rowsNeedingReevaluation()) {
        final st = m.decodePayload().state;
        if (st != m.payloadState) {
          await _local.setPayloadState(m.id, st);
          berubah++;
        }
      }
      return Right(berubah);
    } catch (e, s) {
      _recordError(tanpaIsi(e), s);
      return const Left(CacheFailure());
    }
  }

  Future<Either<Failure, int>>? _restoreBerjalan;
  SessionToken? _tokenBerjalan;

  /// #315 — sesi yang tarikannya TUNTAS. Sengaja bukan `split_restore_mark`:
  /// akun tanpa split tak pernah menulis mark.
  SessionToken? _tokenSukses;

  @override
  Future<Either<Failure, bool>> ensureSplitsRestored() async {
    bool sukses() {
      final token = _session.capture();
      return token != null && _tokenSukses == token;
    }

    try {
      if (sukses()) return const Right(true);
      await syncSplitsFromRemote();
      return Right(sukses());
    } catch (e, s) {
      _recordError(tanpaIsi(e), s);
      return const Left(ServerFailure());
    }
  }

  /// §6.5 langkah 1 — satu restore pada satu waktu PER SESI (lapis kedua di
  /// samping memo `BootstrapCoordinator.ensure()`). `timeout` koordinator tak
  /// membatalkan kerja, jadi run akun lama bisa masih hidup saat akun baru
  /// login; menumpanginya berarti akun baru tak pernah di-restore sampai cold
  /// start berikutnya, karena `ensure()` sudah di-memo. Run lama tak berbahaya:
  /// ia sendiri ditolak `ensureCurrent` di transaksi halaman berikutnya.
  @override
  Future<Either<Failure, int>> syncSplitsFromRemote() {
    final SessionToken? token;
    try {
      token = _session.capture();
    } catch (e, s) {
      // Lemparan sinkron akan memutus literal daftar `Future.wait` koordinator.
      _recordError(tanpaIsi(e), s);
      return Future.value(const Left(ServerFailure()));
    }
    if (token == null) return Future.value(const Right(0));
    final berjalan = _restoreBerjalan;
    if (berjalan != null && _tokenBerjalan == token) return berjalan;
    late final Future<Either<Failure, int>> run;
    run = _restore(token).whenComplete(() {
      // Run lama yang selesai belakangan tak boleh mengosongkan slot run baru.
      if (identical(_restoreBerjalan, run)) _restoreBerjalan = null;
    });
    _tokenBerjalan = token;
    return _restoreBerjalan = run;
  }

  Future<Either<Failure, int>> _restore(SessionToken token) async {
    try {
      if (!await _network.isConnected) return const Right(0);
      final mark = await _local.readRestoreMark();
      // V5 — tarik penuh hanya sekali per (instalasi, akun); selanjutnya
      // bertahap: biaya baca & data seluler sebanding perubahan, bukan riwayat.
      final n = mark == null
          ? await _tarikPenuh(token)
          : await _tarikBertahap(token, mark);
      // Halaman kosong tak lewat `ensureCurrent`: run sesi lama yang selesai
      // belakangan tak boleh menimpa penanda sesi baru.
      if (_session.isCurrent(token)) _tokenSukses = token;
      return Right(n);
    } on SessionChangedException {
      return const Left(SessionChangedFailure());
    } catch (e, s) {
      _recordError(tanpaIsi(e), s);
      return const Left(ServerFailure());
    }
  }

  /// K5e — dokumen yang tak bisa jadi model (null ATAU melempar) = null.
  /// `fromFirestore` melempar untuk payload NaN/Infinity, tipe Firestore tak
  /// terduga, dan waktu di luar rentang `DateTime`; tanpa pembungkus ini satu
  /// dokumen rusak menggagalkan halamannya dan restore macet di titik yang
  /// sama setiap kali jalan. Pesan pengecualian TIDAK dicatat (bisa memuat
  /// nilai mentah dokumen): hanya id + tipe galat.
  SplitModel? _keModel(SplitRemoteDoc doc) {
    if (doc.id.length > _kPanjangIdMaks) {
      // Id-nya sendiri tak dicatat: panjangnya tak wajar, isinya tak dikenal.
      _recordError(
        StateError(
          'restore split: id lebih dari $_kPanjangIdMaks karakter, dilewati '
          '(panjang ${doc.id.length})',
        ),
        StackTrace.current,
      );
      return null;
    }
    try {
      final model = SplitModel.fromFirestore(doc.id, doc.data);
      if (model == null) {
        // K5e/V20 — TANPA isi payload/nama (§7.2): hanya id.
        _recordError(
          StateError('restore split: kolom bertipe salah, dilewati: ${doc.id}'),
          StackTrace.current,
        );
      }
      return model;
    } catch (e, s) {
      _recordError(
        StateError(
          'restore split: dokumen melempar ${e.runtimeType}, dilewati: '
          '${doc.id}',
        ),
        s,
      );
      return null;
    }
  }

  /// K5c — satu transaksi Drift per halaman: putus di tengah = halaman yang
  /// sudah masuk tetap, sisanya diambil run berikut. [markBaru] (bila ada)
  /// ditulis di transaksi YANG SAMA dengan sisipannya (V5).
  Future<int> _sisipHalaman(
    SessionToken token,
    List<SplitRemoteDoc> halaman, {
    int? markBaru,
  }) => _local.inTransaction(() async {
    var n = 0;
    for (final doc in halaman) {
      final model = _keModel(doc);
      if (model == null) continue;
      // 4b — operasi tertunda APA PUN untuk dokumen ini (terutama delete).
      if (await _local.hasPendingSyncFor(
        'users/${token.uid}/splits/${doc.id}',
      )) {
        continue;
      }
      // 4c — dihapus di sesi ini lalu antreannya sudah terkirim.
      if (_writer.wasDeletedThisSession(doc.id)) continue;
      // 4d — yang sudah ada lokal TAK PERNAH ditimpa.
      if (await _local.insertIfAbsent(model)) n++;
    }
    if (markBaru != null) await _local.writeRestoreMark(markBaru);
    // 4a — DI DALAM transaksi, terakhir sebelum commit (K4).
    _session.ensureCurrent(token);
    return n;
  });

  static int? _maks(int? awal, Iterable<SplitRemoteDoc> docs) {
    var m = awal;
    for (final d in docs) {
      final t = d.serverUpdatedAtMs;
      if (t != null && (m == null || t > m)) m = t;
    }
    return m;
  }

  /// V5 — mark kosong: urut documentId (K5c). Selesai HANYA pada halaman KOSONG:
  /// delete yang sedang in-flight bisa membuat halaman berisi kurang dari 100
  /// walau dokumen masih ada (kompensasi latensi SDK), jadi halaman pendek
  /// bukan tanda tuntas. Biayanya satu read, sekali per akun.
  ///
  /// Mark ditulis HANYA di transaksi halaman kosong itu: urutan id tak urut
  /// waktu, jadi mark di tengah jalan bisa melewatkan dokumen lama yang belum
  /// dipindai.
  ///
  /// Nilainya = maks `serverUpdatedAt` HALAMAN PERTAMA, bukan seluruh halaman.
  /// Dokumen yang ditulis perangkat lain sesudah halaman pertama terbaca
  /// ber-ts lebih besar darinya, jadi tetap terambil `>= mark` walau id-nya di
  /// belakang kursor; maks seluruh halaman bisa melompatinya. Halaman pertama
  /// tanpa ts → null (tarik penuh lagi), JANGAN jatuh ke maks halaman
  /// berikutnya: celahnya terbuka lagi.
  Future<int> _tarikPenuh(SessionToken token) async {
    var tersisip = 0;
    String? kursor;
    int? markTuntas;
    while (true) {
      final halaman = await _remote.fetchPage(token.uid, startAfterId: kursor);
      if (kursor == null) markTuntas = _maks(null, halaman);
      final terakhir = halaman.isEmpty;
      tersisip += await _sisipHalaman(
        token,
        halaman,
        markBaru: terakhir ? markTuntas : null,
      );
      if (terakhir) break;
      kursor = halaman.last.id;
    }
    return tersisip;
  }

  /// V5 — mark ada: hanya `serverUpdatedAt >= mark`, urut waktu → mark boleh
  /// maju PER HALAMAN. Kursor = dokumen terakhir (Timestamp persis): WAJIB
  /// `halaman.last` yang membawa `snapshot`, bukan salinan buatan tangan.
  Future<int> _tarikBertahap(SessionToken token, int mark) async {
    var tersisip = 0;
    SplitRemoteDoc? kursor;
    var m = mark;
    while (true) {
      final halaman = await _remote.fetchChangedSince(
        token.uid,
        sinceMs: mark,
        after: kursor,
      );
      if (halaman.isEmpty) break;
      m = _maks(m, halaman)!;
      tersisip += await _sisipHalaman(token, halaman, markBaru: m);
      if (halaman.length < kSplitRestorePageSize) break;
      // Tulisan tertunda: `serverTimestamp` pending diurut paling belakang dan
      // kursor dari snapshot-nya bernilai null, yang berada SEBELUM semua ts,
      // sehingga halaman yang sama terbaca ulang tanpa henti. Mark tak ikut
      // maju (`_maks` mengabaikan null); sisanya diambil start berikutnya.
      if (halaman.last.serverUpdatedAt == null) break;
      kursor = halaman.last;
    }
    return tersisip;
  }
}
