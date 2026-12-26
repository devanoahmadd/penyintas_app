import 'package:cloud_firestore/cloud_firestore.dart';

/// Drift satu-satunya penyimpanan lokal, dan `SyncQueue` satu-satunya antrean
/// kirim. Cache Firestore akan jadi penyimpanan kedua yang bisa berselisih
/// dengannya, dan tidak ikut tersapu saat logout.
///
/// Panggil sebelum Firestore dipakai, sesudah host lokal (bila ada) disetel.
void matikanCacheFirestore(FirebaseFirestore firestore) =>
    firestore.settings = const Settings(persistenceEnabled: false);
