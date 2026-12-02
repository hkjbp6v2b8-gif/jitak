import 'package:flutter/material.dart';

// ألوان جيتك (مأخوذة من الشعار)
class Brand {
  static const int _primary = 0xFF1546CC;

  // الأزرق الأساسي بدرجاته
  static const MaterialColor blue = MaterialColor(_primary, <int, Color>{
    50: Color(0xFFECF0FB),
    100: Color(0xFFD5DEF6),
    200: Color(0xFFADBEED),
    300: Color(0xFF7E99E3),
    400: Color(0xFF486FD7),
    500: Color(_primary),
    600: Color(0xFF133FB8),
    700: Color(0xFF10379F),
    800: Color(0xFF0E2E85),
    900: Color(0xFF0A2366),
  });

  static const Color accentSoft = Color(0xFFB5F2EA); // فيروزي فاتح
  static const Color turquoise = Color(0xFF0AE2CA); // فيروزي الشعار
  static const Color orange = Color(0xFFFA9114); // نقطة الشعار
  static const Color navy = Color(0xFF0F2264); // الأزرق الداكن

  // خريطة فاتحة وهادئة (للتجربة فقط، راجع شروط الاستخدام التجاري قبل الإطلاق)
  static const String tileUrl =
      'https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}.png';

  // خلفية شاشة البداية
  static const LinearGradient splashGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1644E0), Color(0xFF1546CC), Color(0xFF0F2264)],
    stops: [0.0, 0.45, 1.0],
  );

  // بطاقة الرصيد
  static const LinearGradient balanceGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF243B95), Color(0xFF3563E6), Color(0xFF3F86DC)],
  );

  // بطاقة المستحق (دَين)
  static const LinearGradient debtGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFB23A1E), Color(0xFFE2542B), Color(0xFFF2803D)],
  );
}
// نهاية الملف
