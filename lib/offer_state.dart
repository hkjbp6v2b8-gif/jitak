import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';

// عروض السائق على الطلبات: إرسال العرض، ثم تحديث موقعه تلقائياً حتى يختار العميل
class OfferState {
  // الطلبات التي عرضنا عليها، ووقت العرض
  static final Map<String, DateTime> _sent = {};
  static Timer? _timer;

  static const int _refreshSeconds = 8; // تجديد الموقع
  static const int _keepSeconds = 100; // أطول من نافذة اختيار العميل (95 ثانية)

  static bool hasSent(String rideId) => _sent.containsKey(rideId);

  static Future<Position?> _position() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getCurrentPosition()
          .timeout(const Duration(seconds: 12));
    } catch (_) {
      return null;
    }
  }

  // يرسل عرضاً للعميل. يرجع null عند النجاح، أو نص الخطأ
  static Future<String?> send(String rideId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return 'سجّل الدخول أولاً.';

    try {
      final db = FirebaseFirestore.instance;
      final snap = await db.collection('users').doc(user.uid).get();
      final u = snap.data() ?? {};

      final pos = await _position();
      if (pos == null) {
        return 'تعذر تحديد موقعك. فعّل الموقع وحاول مجدداً.';
      }

      await db
          .collection('rides')
          .doc(rideId)
          .collection('offers')
          .doc(user.uid)
          .set({
        'driverId': user.uid,
        'driverName': (u['name'] ?? '').toString(),
        'car': (u['carModel'] ?? '').toString(),
        'plate': (u['plateNumber'] ?? '').toString(),
        'location': GeoPoint(pos.latitude, pos.longitude),
        'locationUpdatedAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
      });

      _sent[rideId] = DateTime.now();
      _ensureTimer();
      return null;
    } catch (_) {
      return 'تعذر إرسال عرضك: ربما انتهت مهلة الطلب أو اختار العميل كابتناً آخر.';
    }
  }

  static void _ensureTimer() {
    _timer ??= Timer.periodic(
      const Duration(seconds: _refreshSeconds),
      (_) => _tick(),
    );
  }

  static Future<void> _tick() async {
    final user = FirebaseAuth.instance.currentUser;
    final now = DateTime.now();

    _sent.removeWhere(
      (_, at) => now.difference(at).inSeconds > _keepSeconds,
    );

    if (_sent.isEmpty || user == null) {
      _sent.clear();
      _timer?.cancel();
      _timer = null;
      return;
    }

    final pos = await _position();
    if (pos == null) return;

    for (final rideId in _sent.keys.toList()) {
      try {
        await FirebaseFirestore.instance
            .collection('rides')
            .doc(rideId)
            .collection('offers')
            .doc(user.uid)
            .update({
          'location': GeoPoint(pos.latitude, pos.longitude),
          'locationUpdatedAt': FieldValue.serverTimestamp(),
        });
      } catch (_) {
        // الطلب لم يعد مفتوحاً (اختار العميل أو انتهى): نتوقف عن التحديث
        _sent.remove(rideId);
      }
    }
  }
}
// نهاية الملف
