import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:jitak/brand.dart';

// شاشة البداية المتحركة (تظهر أثناء تحميل الحساب والشاشة الرئيسية)
class SplashScreen extends StatefulWidget {
  const SplashScreen({Key? key}) : super(key: key);

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  )..repeat();

  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..forward();

  late final Animation<double> _scale =
      CurvedAnimation(parent: _pop, curve: Curves.easeOutBack);

  @override
  void dispose() {
    _loop.dispose();
    _pop.dispose();
    super.dispose();
  }

  Widget _icon() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(36),
        boxShadow: const [
          BoxShadow(
            color: Color(0x61000000),
            blurRadius: 32,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(36),
        child: Image.asset(
          'assets/branding/icon.png',
          width: 160,
          height: 160,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => Container(
            width: 160,
            height: 160,
            color: Brand.blue,
            child: const Icon(Icons.local_taxi, size: 80, color: Colors.white),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Brand.navy,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(gradient: Brand.splashGradient),
        child: Center(
          child: SizedBox(
            width: 160,
            height: 160,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: _RingsPainter(_loop)),
                ),
                ScaleTransition(
                  scale: _scale,
                  child: FadeTransition(opacity: _pop, child: _icon()),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 200,
                  child: _Dots(t: _loop),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// حلقات تتسع حول الأيقونة (كإشارة موقع)
class _RingsPainter extends CustomPainter {
  final Animation<double> t;

  _RingsPainter(this.t) : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    for (final phase in const [0.0, 0.5]) {
      final p = (t.value + phase) % 1.0;
      final radius = 76 + (192 - 76) * p;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white.withOpacity(0.6 * (1 - p));
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RingsPainter oldDelegate) => oldDelegate.t != t;
}

// ثلاث نقاط تقفز بالتتابع
class _Dots extends StatelessWidget {
  final Animation<double> t;

  const _Dots({Key? key, required this.t}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: t,
      builder: (context, _) {
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(3, (i) {
            final v = (math.sin(t.value * 2 * math.pi * 2 - i * 0.9) + 1) / 2;
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 5),
              child: Transform.translate(
                offset: Offset(0, -6 * v),
                child: Opacity(
                  opacity: 0.3 + 0.7 * v,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}
// نهاية الملف
