import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:jitak/brand.dart';
import 'firebase_options.dart';
import 'login_screen.dart';
import 'home_screen.dart';
import 'driver_screen.dart';
import 'driver_pending_screen.dart';
import 'admin_config.dart';
import 'admin_home.dart';
import 'sound_service.dart';
import 'splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.web);
  runApp(const JitakApp());
}

class JitakApp extends StatelessWidget {
  const JitakApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'جيتك - Jeytak',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Brand.blue,
        colorScheme: ColorScheme.fromSwatch(primarySwatch: Brand.blue)
            .copyWith(secondary: Brand.orange),
        fontFamily: 'Cairo',
        appBarTheme: const AppBarTheme(
          backgroundColor: Brand.blue,
          foregroundColor: Colors.white,
          iconTheme: IconThemeData(color: Colors.white),
          actionsIconTheme: IconThemeData(color: Colors.white),
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      // اتجاه التطبيق من اليمين لليسار + فتح الصوت عند أول لمسة
      builder: (context, child) {
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => SoundService.unlock(),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
        );
      },
      home: const AuthGate(),
    );
  }
}

// يقرر أي شاشة تظهر حسب حالة تسجيل الدخول (مع شاشة بداية متحركة)
class AuthGate extends StatefulWidget {
  const AuthGate({Key? key}) : super(key: key);

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  // أقل مدة لعرض شاشة البداية كي تكتمل حركتها
  bool _minDone = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _minDone = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        final Widget child;
        if (snapshot.connectionState == ConnectionState.waiting || !_minDone) {
          child = const SplashScreen();
        } else if (snapshot.data == null) {
          child = const LoginScreen();
        } else {
          final user = snapshot.data!;
          child = RoleGate(key: ValueKey(user.uid), user: user);
        }
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          child: child,
        );
      },
    );
  }
}

// يوجّه المستخدم حسب دوره وحالة حسابه في قاعدة البيانات
class RoleGate extends StatelessWidget {
  final User user;

  const RoleGate({Key? key, required this.user}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // المدير يفتح واجهة الإدارة مباشرة
    if (AdminConfig.isAdmin(user.email)) {
      return const AdminHome();
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline,
                        size: 60, color: Colors.red),
                    const SizedBox(height: 12),
                    const Text(
                      'تعذر تحميل بيانات حسابك. تحقق من الاتصال وحاول مجدداً.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => FirebaseAuth.instance.signOut(),
                      child: const Text('تسجيل الخروج'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final Widget child;
        if (!snapshot.hasData) {
          child = const SplashScreen();
        } else {
          final data = snapshot.data!.data();
          final role = data?['role'];
          final status = data?['status'];

          if (role == 'driver') {
            child = status == 'approved'
                ? const DriverScreen()
                : DriverPendingScreen(status: (status ?? 'pending').toString());
          } else {
            // عميل (أو حساب قديم بلا سجل)
            child = const HomeScreen();
          }
        }

        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          child: child,
        );
      },
    );
  }
}
// نهاية الملف
