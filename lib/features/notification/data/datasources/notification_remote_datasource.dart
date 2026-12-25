import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

abstract class NotificationRemoteDatasource {
  Future<String?> getFcmToken();
  Stream<String> get onTokenRefresh;

  /// [stillValid] diperiksa sebelum tiap penulisan: bacaan Firestore bisa
  /// selesai sesudah logout atau hapus akun dimulai.
  Future<void> registerToken(
    String uid,
    String token, {
    required bool Function() stillValid,
  });
  Future<void> unregisterToken(String uid, String token);
  Future<void> deleteToken();
  Future<bool> getPushEnabled(String uid);
  Future<void> setPushEnabled(String uid, bool enabled);
}

class NotificationRemoteDatasourceImpl implements NotificationRemoteDatasource {
  const NotificationRemoteDatasourceImpl({
    required FirebaseMessaging messaging,
    required FirebaseFirestore firestore,
  }) : _messaging = messaging,
       _firestore = firestore;

  final FirebaseMessaging _messaging;
  final FirebaseFirestore _firestore;

  @override
  Future<String?> getFcmToken() => _messaging.getToken();

  @override
  Stream<String> get onTokenRefresh => _messaging.onTokenRefresh;

  @override
  Future<void> registerToken(
    String uid,
    String token, {
    required bool Function() stillValid,
  }) async {
    final platform = defaultTargetPlatform == TargetPlatform.iOS
        ? 'ios'
        : 'android';
    final tokenRef = _firestore
        .collection('users')
        .doc(uid)
        .collection('fcmTokens')
        .doc(token);
    final snap = await tokenRef.get();
    final data = <String, dynamic>{
      'token': token,
      'platform': platform,
      'lastSeenAt': FieldValue.serverTimestamp(),
    };
    // createdAt create-only — hanya saat dokumen belum ada (M3).
    if (!snap.exists) data['createdAt'] = FieldValue.serverTimestamp();
    if (!stillValid()) return;
    await tokenRef.set(data, SetOptions(merge: true));
    if (!stillValid()) return;

    // Dual-write legacy (§G) — agar CF lama yang belum deploy tetap menemukan token.
    await _firestore.collection('users').doc(uid).set({
      'fcmToken': token,
      'fcmUpdatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Future<void> unregisterToken(String uid, String token) => _firestore
      .collection('users')
      .doc(uid)
      .collection('fcmTokens')
      .doc(token)
      .delete();

  @override
  Future<void> deleteToken() => _messaging.deleteToken();

  @override
  Future<bool> getPushEnabled(String uid) async {
    final snap = await _firestore
        .collection('users')
        .doc(uid)
        .collection('settings')
        .doc('notifications')
        .get();
    final v = snap.data()?['pushEnabled'];
    return v is bool ? v : true; // default aktif (opt-out)
  }

  @override
  Future<void> setPushEnabled(String uid, bool enabled) => _firestore
      .collection('users')
      .doc(uid)
      .collection('settings')
      .doc('notifications')
      .set({
        'pushEnabled': enabled,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
}
