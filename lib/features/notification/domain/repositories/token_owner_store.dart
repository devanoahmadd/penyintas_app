/// Uid pemilik token perangkat, di luar Drift supaya selamat dari sapuan
/// logout. MELEMPAR bila penyimpanan gagal: pemanggil yang memilih arah aman.
abstract class TokenOwnerStore {
  Future<String?> read();
  Future<void> write(String uid);
  Future<void> clear();
}
