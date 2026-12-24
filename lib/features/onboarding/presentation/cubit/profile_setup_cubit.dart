import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:penyintas_app/core/constants/profile_constants.dart';
import 'package:penyintas_app/core/utils/timezone_resolver.dart';
import 'package:penyintas_app/features/preferences/domain/entities/preferences_entity.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';

part 'profile_setup_state.dart';

/// Draft profil in-memory (bukan tabel Drift, §4.2 YAGNI). save() → repo.
class ProfileSetupCubit extends Cubit<ProfileSetupState> {
  ProfileSetupCubit({
    required PreferencesRepository repo,
    required TimezoneResolver tz,
    String? initialName,
    bool autoPrefill =
        true, // Temuan 5: seam determinisme test (produksi = true)
  }) : _repo = repo,
       _tz = tz,
       super(ProfileSetupState(displayName: initialName)) {
    if (autoPrefill) prefill();
  }

  final PreferencesRepository _repo;
  final TimezoneResolver _tz;

  /// Isi form dari preferences lokal: bahasa yang dipilih sebelum login (B-5),
  /// dan profil cloud yang belum lengkap (#319). Form yang kosong akan menimpa
  /// isian cloud saat disimpan. Yang sudah disentuh pengguna tidak ditimpa.
  /// Gagal baca → tetap default.
  ///
  /// Publik dan bisa dimatikan lewat `autoPrefill` supaya test yang memeriksa
  /// urutan emisi tetap deterministik (Temuan 5).
  Future<void> prefill() async {
    // Dipotret sebelum await: pembanding "sudah disentuh pengguna atau belum".
    final awal = state;
    try {
      final p = await _repo.read();
      if (isClosed) return;
      final s = state;
      final lokasiUtuh = _lokasi(s) == _lokasi(awal);
      emit(
        s.copyWith(
          language: s.language == awal.language ? p.language : null,
          displayName: s.displayName == awal.displayName ? p.displayName : null,
          status: s.status == awal.status ? p.status : null,
          // Satu kesatuan: zona dari cloud dengan kota pilihan pengguna adalah
          // pasangan yang salah.
          currentCountry: lokasiUtuh ? p.currentCountry : null,
          currentCity: lokasiUtuh ? p.currentCity : null,
          timezone: lokasiUtuh ? p.timezone : null,
          isPerantau: lokasiUtuh ? p.isPerantau : null,
          homeCountry: lokasiUtuh ? p.homeCountry : null,
          homeCity: lokasiUtuh ? p.homeCity : null,
        ),
      );
    } catch (_) {
      /* biarkan default */
    }
  }

  static (String, String?, String, bool, String, String?) _lokasi(
    ProfileSetupState s,
  ) => (
    s.currentCountry,
    s.currentCity,
    s.timezone,
    s.isPerantau,
    s.homeCountry,
    s.homeCity,
  );

  void setLanguage(String v) => emit(state.copyWith(language: v));
  // B-4 trust-boundary: clamp ≤ [kDisplayNameMax] menyamai rules (A7 M2). Tanpa ini,
  // nama overlong lolos ke local (user lihat "berhasil") tapi mirror DITOLAK
  // permission-denied SELAMANYA (+ memicu assert di remote-ds saat debug). Samakan
  // batas di sumbernya. Pakai `length`/`substring` (bukan `characters`) agar seragam
  // dengan ProfileEditCubit: rules menghitung `size()`.
  void setName(String v) => emit(
    state.copyWith(
      displayName: v.length > kDisplayNameMax
          ? v.substring(0, kDisplayNameMax)
          : v,
    ),
  );
  void setStatus(String v) => emit(state.copyWith(status: v));
  void goToLocation() => emit(state.copyWith(subStep: 1));
  void backToIdentity() => emit(state.copyWith(subStep: 0));

  void setCurrentCountry(String c) =>
      emit(state.copyWith(currentCountry: c, clearCurrentCity: true));

  void setCurrentCity(String city) {
    final iana =
        _tz.cityToTz(city, state.currentCountry)?.iana ?? state.timezone;
    emit(state.copyWith(currentCity: city, timezone: iana));
  }

  void setTimezone(String iana) => emit(state.copyWith(timezone: iana));

  void togglePerantau(bool v) {
    if (v) {
      emit(state.copyWith(isPerantau: true));
    } else {
      // OFF → home = current (invariant A10)
      emit(
        state.copyWith(
          isPerantau: false,
          homeCountry: state.currentCountry,
          clearHomeCity: true,
        ),
      );
    }
  }

  void setHomeCountry(String c) => emit(state.copyWith(homeCountry: c));
  void setHomeCity(String city) => emit(state.copyWith(homeCity: city));

  Future<void> save() async {
    if (state.saving) return; // B-8: cegah double-tap "Selesai" → dua mirror
    emit(state.copyWith(saving: true, error: null));
    final entity = PreferencesEntity(
      timezone: state.timezone,
      baseCurrency: 'IDR', // Spec 1 IDR-seragam (D4)
      homeCurrency: 'IDR',
      language: state.language,
      displayName: state.displayName,
      status: state.status,
      currentCountry: state.currentCountry,
      currentCity: state.currentCity,
      homeCountry: state.isPerantau ? state.homeCountry : state.currentCountry,
      homeCity: state.isPerantau ? state.homeCity : null,
      isPerantau: state.isPerantau,
      profileCompleted: true,
    );
    final res = await _repo.save(entity);
    res.fold(
      (f) => emit(state.copyWith(saving: false, error: f.message)),
      (_) => emit(state.copyWith(saving: false, saved: true)),
    );
  }
}
