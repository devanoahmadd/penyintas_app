/// Satu-satunya tempat urutan startup; `main()` hanya memanggil ini, sebelum
/// `runApp`.
///
/// Antrean akun yang terhapus tidak boleh sempat terkirim, jadi [startSync]
/// menunggu [finishPendingExit]. [startDeletionCheck] selesai sinkron supaya
/// router sudah tahu saat pertama kali memutuskan rute.
Future<void> startSession({
  required Future<void> Function() finishPendingExit,
  required void Function() startSync,
  required void Function() startTokenRelease,
  required void Function() startDeletionCheck,
}) async {
  await finishPendingExit();
  startSync();
  startTokenRelease();
  startDeletionCheck();
}
