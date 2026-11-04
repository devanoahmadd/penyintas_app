import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/features/split/data/datasources/split_local_datasource.dart';
import 'package:penyintas_app/features/split/data/datasources/split_remote_datasource.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/data/repositories/split_ledger_writer.dart';
import 'package:penyintas_app/features/split/domain/entities/deleted_split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/entities/record_share_outcome.dart';
import 'package:penyintas_app/features/split/domain/entities/split_defaults.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_load.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_outcome.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_request.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';
import 'package:penyintas_app/features/split/domain/services/split_text_limits.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';

class SplitRepositoryImpl implements SplitRepository {
  SplitRepositoryImpl({
    required SplitLocalDatasource local,
    required SplitRemoteDatasource remote,
    required SplitLedgerWriter writer,
    required NetworkInfo network,
    required SessionGuard session,
  }) : _local = local,
       _remote = remote,
       _writer = writer,
       _network = network,
       _session = session;

  final SplitLocalDatasource _local;
  // Sementara: tiga field di bawah dipakai restore di Task 14, yang
  // menghapus ignore ini.
  // ignore: unused_field
  final SplitRemoteDatasource _remote;
  final SplitLedgerWriter _writer;
  // ignore: unused_field
  final NetworkInfo _network;
  // ignore: unused_field
  final SessionGuard _session;

  static void _log(Object e, StackTrace s) {
    try {
      FirebaseCrashlytics.instance.recordError(e, s);
    } catch (_) {}
  }

  /// Galat stream → satu `Left` (bukan error yang mematikan BLoC).
  static StreamTransformer<T, Either<Failure, T>> _keEither<T>() =>
      StreamTransformer.fromHandlers(
        handleData: (d, sink) => sink.add(Right(d)),
        handleError: (e, s, sink) {
          _log(e, s);
          sink.add(const Left(CacheFailure()));
        },
      );

  @override
  Stream<Either<Failure, List<SplitHeader>>> watchSplits() =>
      _local.watchHeaders().transform(_keEither());

  @override
  Stream<Either<Failure, SplitLoad>> watchSplit(String id) => _local
      .watchById(id)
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
      _log(e, s);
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
      _log(e, s);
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
      _log(e, s);
      return const Left(CacheFailure());
    }
  }
}
