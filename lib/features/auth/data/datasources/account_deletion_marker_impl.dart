import 'dart:convert';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/features/auth/domain/repositories/account_deletion_marker.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AccountDeletionMarkerImpl implements AccountDeletionMarker {
  AccountDeletionMarkerImpl(this._prefs, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// Satu kunci berisi JSON, supaya uid, tahap, dan waktunya tertulis utuh.
  static const _kunci = 'account_deletion_pending';

  final SharedPreferencesAsync _prefs;
  final DateTime Function() _clock;

  AccountDeletion? _current;

  /// Ekor antrean penulisan: urutan di disk sama dengan urutan panggilan.
  Future<void> _antrean = Future.value();

  static void _log(Object e, StackTrace s) {
    try {
      FirebaseCrashlytics.instance.recordError(e, s);
    } catch (_) {}
  }

  @override
  AccountDeletion? get current => _current;

  @override
  bool isHeld(String uid) => _current?.uid == uid;

  @override
  Future<void> load() async {
    // Dua kali: penanda yang terlewat membuat bootstrap berjalan di atas akun
    // yang mungkin sudah terhapus sebagian.
    for (var i = 0; i < 2; i++) {
      try {
        final isi = await _prefs.getString(_kunci);
        _current = isi == null ? null : _urai(isi);
        return;
      } catch (e, s) {
        _current = null;
        _log(e, s);
      }
    }
  }

  @override
  Future<bool> mark(String uid, DeletionStage stage) async {
    final sebelum = _current;
    final baru = AccountDeletion(
      uid: uid,
      stage: stage,
      // Permintaan baru bisa masih dikerjakan server, jadi hitungannya mulai
      // lagi. Kepastian tidak mengubah kapan ia diminta.
      requestedAt: stage == DeletionStage.confirmed && sebelum?.uid == uid
          ? sebelum!.requestedAt
          : _clock(),
    );
    _current = baru;
    if (await _simpan(baru)) return true;
    // Server belum dipanggil. Sebaliknya, `confirmed` sudah menjadi kenyataan
    // walau disk gagal.
    if (stage == DeletionStage.requested && _current == baru) {
      _current = sebelum;
      await _simpan(sebelum);
    }
    return false;
  }

  @override
  Future<void> clear() async {
    _current = null;
    await _simpan(null);
  }

  Future<bool> _simpan(AccountDeletion? isi) {
    final hasil = _antrean.then((_) async {
      for (var i = 0; i < 2; i++) {
        try {
          isi == null
              ? await _prefs.remove(_kunci)
              : await _prefs.setString(_kunci, _rangkai(isi));
          return true;
        } catch (e, s) {
          _log(e, s);
        }
      }
      return false;
    });
    _antrean = hasil;
    return hasil;
  }

  static String _rangkai(AccountDeletion d) => jsonEncode({
    'uid': d.uid,
    'stage': d.stage.name,
    'requestedAt': d.requestedAt.millisecondsSinceEpoch,
  });

  /// Melempar bila isinya rusak; [load] yang menangkapnya.
  static AccountDeletion _urai(String isi) {
    final m = jsonDecode(isi) as Map<String, dynamic>;
    return AccountDeletion(
      uid: m['uid'] as String,
      stage: DeletionStage.values.byName(m['stage'] as String),
      requestedAt: DateTime.fromMillisecondsSinceEpoch(m['requestedAt'] as int),
    );
  }
}
