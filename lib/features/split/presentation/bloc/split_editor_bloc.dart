import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/utils/analytics_service.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/core/utils/app_clock.dart';
import 'package:penyintas_app/core/utils/date_helper.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_load.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_result.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_outcome.dart';
import 'package:penyintas_app/features/split/domain/services/split_calculator.dart';
import 'package:penyintas_app/features/split/domain/services/split_item_bucket.dart';
import 'package:penyintas_app/features/split/domain/services/split_text_limits.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';
import 'package:penyintas_app/features/split/domain/usecases/commit_save_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/get_split_defaults.dart';
import 'package:penyintas_app/features/split/domain/usecases/preview_save_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/split_save_params.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_split.dart';
import 'package:uuid/uuid.dart';

part 'split_editor_event.dart';
part 'split_editor_state.dart';

/// Editor layout B1 (§4.3). N1 — `registerFactory`. Semua helper
/// MENGEMBALIKAN state; `emit` hanya di handler terdaftar.
class SplitEditorBloc extends Bloc<SplitEditorEvent, SplitEditorState> {
  SplitEditorBloc({
    required GetSplitDefaults getDefaults,
    required WatchSplit watchSplit,
    required PreferencesRepository preferences,
    required AppClock clock,
    required PreviewSaveSplit previewSave,
    required CommitSaveSplit commitSave,
    AnalyticsService? analytics,
  }) : _analytics = analytics,
       _getDefaults = getDefaults,
       _watchSplit = watchSplit,
       _prefs = preferences,
       _clock = clock,
       _previewSave = previewSave,
       _commitSave = commitSave,
       super(SplitEditorState.awal()) {
    on<SplitEditorOpened>(_onOpened);
    // V10 — setiap handler ubah-draft diam bila form BEKU (saving /
    // confirmDeleteRecord / loading / notFound). emit tetap di handler.
    on<SplitModeChanged>((e, emit) {
      if (!_beku) emit(_ubahMode(e.mode));
    });
    on<SplitPersonAdded>((e, emit) {
      if (!_beku) emit(_tambahOrang(e.name));
    });
    on<SplitPersonRemoved>((e, emit) {
      if (!_beku) emit(_hapusOrang(e.participantId));
    });
    on<SplitMeSharingToggled>((e, emit) {
      if (!_beku) emit(_sakelarAku());
    });
    on<SplitPayerChanged>((e, emit) {
      if (!_beku && state.participants.any((p) => p.id == e.participantId)) {
        emit(_hitung(state.copyWith(payerId: e.participantId, dirty: true)));
      }
    });
    on<SplitEqualTotalChanged>((e, emit) {
      if (!_beku) {
        emit(_hitung(state.copyWith(equalTotal: e.total, dirty: true)));
      }
    });
    on<SplitItemAdded>((e, emit) {
      if (!_beku) emit(_tambahItem(e.name, e.amount));
    });
    on<SplitItemUpdated>((e, emit) {
      if (!_beku) emit(_ubahItem(e.itemId, e.name, e.amount));
    });
    on<SplitItemRemoved>((e, emit) {
      if (!_beku) emit(_hapusItem(e.itemId));
    });
    on<SplitItemAssigneeToggled>((e, emit) {
      if (!_beku) emit(_tugaskan(e.itemId, e.participantId));
    });
    on<SplitTaxChanged>((e, emit) {
      if (!_beku) {
        emit(
          _lepasOverrideBerlebih(
            _hitung(
              state.copyWith(taxBp: e.bp, taxInputInvalid: false, dirty: true),
            ),
          ),
        );
      }
    });
    on<SplitTaxInputRejected>((e, emit) {
      if (!_beku) emit(state.copyWith(taxInputInvalid: true, dirty: true));
    });
    on<SplitServiceChanged>((e, emit) {
      if (!_beku) {
        emit(
          _lepasOverrideBerlebih(
            _hitung(
              state.copyWith(
                serviceBp: e.bp,
                serviceInputInvalid: false,
                dirty: true,
              ),
            ),
          ),
        );
      }
    });
    on<SplitServiceInputRejected>((e, emit) {
      if (!_beku) emit(state.copyWith(serviceInputInvalid: true, dirty: true));
    });
    on<SplitDiscountChanged>((e, emit) {
      // Diskon negatif dijepit ke 0: writer & rules menolaknya, sedangkan
      // kalkulator tak menolak saat override aktif.
      if (!_beku) {
        emit(
          _hitung(
            state.copyWith(discount: e.amount < 0 ? 0 : e.amount, dirty: true),
          ),
        );
      }
    });
    on<SplitTotalOverrideChanged>((e, emit) {
      if (_beku) return;
      // Simpan tanpa mengubah angka ≠ menyematkan total: tetap otomatis.
      // Kecuali persen tak terbaca: hitungannya bukan yang di layar, dan total
      // inilah yang membuka kunci simpan.
      final samaHitungan =
          !state.percentInputInvalid &&
          e.total == state.result.helperTotal &&
          SplitCalculator.helperBpValid(state.draft);
      emit(
        _hitung(
          state.copyWith(
            totalOverride: samaHitungan ? null : e.total,
            dirty: true,
          ),
        ),
      );
    });
    on<SplitTitleChanged>((e, emit) {
      if (!_beku) emit(state.copyWith(title: e.title, dirty: true));
    });
    on<SplitDateChanged>((e, emit) {
      if (!_beku) emit(state.copyWith(dayKey: e.dayKey, dirty: true));
    });
    on<SplitSaveRequested>(_onSaveRequested);
    on<SplitDeleteRecordConfirmed>(_onDeleteRecordConfirmed);
    on<SplitDeleteRecordCancelled>((e, emit) {
      if (state.status == SplitEditorStatus.confirmDeleteRecord) {
        emit(
          state.copyWith(
            status: SplitEditorStatus.editing,
            confirmAmount: null,
          ),
        );
      }
    });
  }

  /// V10 — hanya status `editing` yang menerima perubahan draft.
  bool get _beku => state.status != SplitEditorStatus.editing;

  final GetSplitDefaults _getDefaults;
  final WatchSplit _watchSplit;
  final PreferencesRepository _prefs;
  final AppClock _clock;
  final PreviewSaveSplit _previewSave;
  final CommitSaveSplit _commitSave;
  final AnalyticsService? _analytics;
  static const _uuid = Uuid();

  Future<void> _onOpened(
    SplitEditorOpened e,
    Emitter<SplitEditorState> emit,
  ) async {
    final today = localDayKey(_clock.now()); // C3 — tanggal lokal device
    String? meName;
    try {
      meName = normalizeMeName((await _prefs.read()).displayName);
    } catch (_) {
      meName = null;
    }
    final id = e.splitId;
    if (id == null) {
      final d = (await _getDefaults(
        const NoParams(),
      )).fold((_) => null, (v) => v);
      emit(
        _hitung(
          SplitEditorState.awal().copyWith(
            status: SplitEditorStatus.editing,
            splitId: _uuid.v4(), // S-D1 — SEKALI, saat editor dibuka
            mode: d?.mode ?? SplitMode.equal,
            dayKey: today,
            todayKey: today,
            meName: meName,
          ),
        ),
      );
      return;
    }
    final muat = await _watchSplit(id).first;
    final loaded = muat.fold((_) => null, (l) => l is SplitLoaded ? l : null);
    if (loaded == null) {
      // E13. `failure` terisi = GAGAL DIBACA (datanya mungkin masih ada),
      // supaya halaman tak mengatakan "sudah dihapus".
      emit(
        state.copyWith(
          status: SplitEditorStatus.notFound,
          failure: muat.fold((f) => f, (_) => null),
        ),
      );
      return;
    }
    final h = loaded.record.header;
    final d = loaded.record.payload.draft;
    emit(
      _hitung(
        SplitEditorState.awal().copyWith(
          status: SplitEditorStatus.editing,
          splitId: h.id,
          isEdit: true,
          mode: d.mode, // L6 — mode split ITU SENDIRI, bukan default
          participants: d.participants,
          payerId: d.payerId,
          equalTotal: d.equalTotal,
          items: d.items,
          taxBp: d.taxBp,
          serviceBp: d.serviceBp,
          discount: d.discount,
          totalOverride: d.totalOverride,
          title: h.title,
          dayKey: h.dayKey,
          todayKey: today,
          originalDayKey: h.dayKey,
          isRecorded: h.isRecorded,
          meName: meName,
        ),
      ),
    );
  }

  SplitSaveParams _params({required bool hapusCatatan}) => SplitSaveParams(
    id: state.splitId,
    title: state.title,
    dayKey: state.dayKey,
    draft: state.draft,
    deleteRecordIfZero: hapusCatatan,
  );

  /// C9 — `SessionChangedFailure` DIAM (pengguna sedang keluar); lainnya terlihat.
  SplitEditorState _gagal(Failure f) => state.copyWith(
    status: SplitEditorStatus.editing,
    failure: f is SessionChangedFailure ? null : f,
  );

  SplitEditorState _dariHasil(SplitSaveOutcome o) => switch (o) {
    SplitSaveOk() => state.copyWith(
      status: SplitEditorStatus.saved,
      dirty: false,
      confirmAmount: null,
    ),
    SplitSaveNeedsConfirm(:final recordedAmount) => state.copyWith(
      status: SplitEditorStatus.confirmDeleteRecord,
      confirmAmount: recordedAmount,
    ),
    // Editor & writer berbeda penilaian (mis. displayName berubah): jangan diam.
    SplitSaveInvalid() => state.copyWith(
      status: SplitEditorStatus.editing,
      failure: const ValidationFailure(),
    ),
  };

  Future<void> _onSaveRequested(
    SplitSaveRequested e,
    Emitter<SplitEditorState> emit,
  ) async {
    // Termasuk status `saving` — tap ganda diabaikan.
    if (!state.canSave) return;
    emit(state.copyWith(status: SplitEditorStatus.saving, failure: null));
    final params = _params(hapusCatatan: false);
    final telemetri = _snapshotTelemetri(); // induk #5 — sebelum await
    final pratinjau = await _previewSave(params);
    final lanjut = pratinjau.fold<SplitEditorState?>(
      _gagal,
      (o) => o is SplitSaveOk ? null : _dariHasil(o),
    );
    if (lanjut != null) {
      emit(lanjut);
      return;
    }
    final hasil = await _commitSave(params);
    emit(
      hasil.fold(_gagal, (o) {
        if (o is SplitSaveOk) _catatTersimpan(telemetri);
        return _dariHasil(o);
      }),
    );
  }

  Future<void> _onDeleteRecordConfirmed(
    SplitDeleteRecordConfirmed e,
    Emitter<SplitEditorState> emit,
  ) async {
    if (state.status != SplitEditorStatus.confirmDeleteRecord) return;
    emit(state.copyWith(status: SplitEditorStatus.saving));
    final telemetri = _snapshotTelemetri(); // induk #5 — sebelum await
    final hasil = await _commitSave(_params(hapusCatatan: true));
    emit(
      hasil.fold(_gagal, (o) {
        if (o is SplitSaveOk) _catatTersimpan(telemetri);
        return _dariHasil(o);
      }),
    );
  }

  /// Data telemetri simpan — diambil dari draft sebelum commit (induk #5).
  ({String mode, int peserta, String bucket, bool edit}) _snapshotTelemetri() {
    final d = state.draft;
    return (
      mode: d.mode.wire,
      peserta: d.participants.length,
      bucket: splitItemCountBucket(
        d.mode == SplitMode.itemized ? d.items.length : 0,
      ),
      edit: state.isEdit,
    );
  }

  void _catatTersimpan(
    ({String mode, int peserta, String bucket, bool edit}) t,
  ) {
    final an = _analytics;
    if (an == null) return;
    catatTelemetri(
      () => an.logSplitSaved(
        mode: t.mode,
        participantCount: t.peserta,
        itemCountBucket: t.bucket,
        isEdit: t.edit,
      ),
    );
  }

  SplitEditorState _hitung(SplitEditorState s) => s.copyWith(
    result: SplitCalculator.compute(
      s.draft,
      selfNameKeys: SplitCalculator.selfNameKeysFor(s.meName),
    ),
  );

  /// Persen baru saja terbaca lagi dan override == hitungan: kembali otomatis
  /// (aturan M2), supaya total tak tersemat diam-diam. [s] sudah dihitung.
  SplitEditorState _lepasOverrideBerlebih(SplitEditorState s) =>
      state.percentInputInvalid &&
          !s.percentInputInvalid &&
          s.totalOverride != null &&
          !s.overrideActive
      ? _hitung(s.copyWith(totalOverride: null))
      : s;

  static String _idBerikut(String awalan, Iterable<String> ada) {
    var maks = -1;
    for (final id in ada) {
      if (!id.startsWith(awalan)) continue;
      final n = int.tryParse(id.substring(awalan.length));
      if (n != null && n > maks) maks = n;
    }
    return '$awalan${maks + 1}';
  }

  SplitEditorState _ubahMode(SplitMode m) {
    if (m == state.mode) return state;
    // SplitFeesBlock dibuang & diisi ulang dari bp sah → flag galat ikut reset.
    var s = _lepasOverrideBerlebih(
      state.copyWith(taxInputInvalid: false, serviceInputInvalid: false),
    ).copyWith(mode: m, dirty: true);
    // S-B3 — Per item → Rata dengan total Rata kosong: isi otomatis.
    if (m == SplitMode.equal &&
        state.equalTotal == null &&
        state.result.grandTotal > 0) {
      s = s.copyWith(equalTotal: state.result.grandTotal);
    }
    return _hitung(s);
  }

  SplitEditorState _tambahOrang(String nama) {
    final n = cleanText(nama); // V7
    if (n.isEmpty ||
        !fitsParticipantName(n) ||
        state.participants.length >= kSplitMaxPeople) {
      return state;
    }
    final id = _idBerikut('p', state.participants.map((p) => p.id));
    return _hitung(
      state.copyWith(
        participants: [
          ...state.participants,
          SplitParticipant(id: id, name: n, isMe: false, sharing: true),
        ],
        dirty: true,
      ),
    );
  }

  SplitEditorState _hapusOrang(String id) {
    final p = state.participants.where((x) => x.id == id).firstOrNull;
    if (p == null || p.isMe) return state; // Aku SELALU ada (R5)
    return _hitung(
      state.copyWith(
        participants: [
          for (final x in state.participants)
            if (x.id != id) x,
        ],
        items: [
          for (final it in state.items)
            it.copyWith(
              assignees: [
                for (final a in it.assignees)
                  if (a != id) a,
              ],
            ),
        ],
        payerId: state.payerId == id ? state.me.id : state.payerId, // E2
        dirty: true,
      ),
    );
  }

  SplitEditorState _sakelarAku() {
    final me = state.me;
    final orang = [
      for (final p in state.participants)
        p.isMe ? p.copyWith(sharing: !me.sharing) : p,
    ];
    if (me.sharing) {
      final ingat = {
        for (final it in state.items)
          if (it.assignees.contains(me.id)) it.id,
      };
      return _hitung(
        state.copyWith(
          participants: orang,
          items: [
            for (final it in state.items)
              it.copyWith(
                assignees: [
                  for (final a in it.assignees)
                    if (a != me.id) a,
                ],
              ),
          ],
          meItemMemory: ingat,
          dirty: true,
        ),
      );
    }
    // L6 — pulihkan untuk item yang MASIH ada; yang sudah dihapus diabaikan.
    return _hitung(
      state.copyWith(
        participants: orang,
        items: [
          for (final it in state.items)
            state.meItemMemory.contains(it.id) && !it.assignees.contains(me.id)
                ? it.copyWith(assignees: [...it.assignees, me.id])
                : it,
        ],
        meItemMemory: const {},
        dirty: true,
      ),
    );
  }

  SplitEditorState _tambahItem(String nama, int nominal) {
    final n = cleanText(nama); // V7
    if (n.isEmpty || !fitsItemName(n) || state.items.length >= kSplitMaxItems) {
      return state;
    }
    final id = _idBerikut('i', state.items.map((i) => i.id));
    return _hitung(
      state.copyWith(
        items: [
          ...state.items,
          SplitItem(id: id, name: n, amount: nominal, assignees: const []),
        ],
        dirty: true,
      ),
    );
  }

  SplitEditorState _ubahItem(String id, String nama, int nominal) {
    final n = cleanText(nama); // V7
    if (n.isEmpty || !fitsItemName(n)) return state;
    return _hitung(
      state.copyWith(
        items: [
          for (final it in state.items)
            it.id == id ? it.copyWith(name: n, amount: nominal) : it,
        ],
        dirty: true,
      ),
    );
  }

  SplitEditorState _hapusItem(String id) => _hitung(
    state.copyWith(
      items: [
        for (final it in state.items)
          if (it.id != id) it,
      ],
      meItemMemory: {...state.meItemMemory}..remove(id),
      dirty: true,
    ),
  );

  SplitEditorState _tugaskan(String itemId, String pid) {
    final p = state.participants.where((x) => x.id == pid).firstOrNull;
    if (p == null || !p.sharing) return state; // hanya penanggung
    return _hitung(
      state.copyWith(
        items: [
          for (final it in state.items)
            it.id != itemId
                ? it
                : it.copyWith(
                    assignees: it.assignees.contains(pid)
                        ? [
                            for (final a in it.assignees)
                              if (a != pid) a,
                          ]
                        : [...it.assignees, pid],
                  ),
        ],
        dirty: true,
      ),
    );
  }
}
