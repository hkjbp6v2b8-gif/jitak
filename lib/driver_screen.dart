import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';
import 'package:jitak/brand.dart';
import 'driver_profile_screen.dart';
import 'driver_wallet_screen.dart';
import 'ride_details_screen.dart';
import 'pricing.dart';
import 'driver_location_sender.dart';
import 'wallet_builder.dart';
import 'driver_map.dart';
import 'driver_rating_screen.dart';
import 'driver_trip_controls.dart';
import 'driver_history_screen.dart';
import 'notifications_screen.dart';
import 'contact_us_screen.dart';
import 'request_config.dart';
import 'sound_service.dart';
import 'offer_state.dart';
import 'bell_button.dart';

typedef _Docs = List<QueryDocumentSnapshot<Map<String, dynamic>>>;
typedef _Snap = AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>>;

// طلب مفتوح ضمن نطاق السائق، مع بُعده عنه
class _NearbyRequest {
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  final double km;

  const _NearbyRequest(this.doc, this.km);
}

class DriverScreen extends StatefulWidget {
  const DriverScreen({Key? key}) : super(key: key);

  @override
  State<DriverScreen> createState() => _DriverScreenState();
}

class _DriverScreenState extends State<DriverScreen> {
  static const double _sheetStart = 0.5;

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final ValueNotifier<double> _extent = ValueNotifier<double>(_sheetStart);
  final ValueNotifier<int> _recenter = ValueNotifier<int>(0);

  bool _isOnline = true;
  LatLng? _me; // موقع السائق الحالي
  Timer? _ticker;
  bool _hasOpen = false;

  // الطلبات التي نبّهنا السائق إليها (لتنبيه الجديد فقط)
  final Set<String> _knownRequests = {};

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _activeStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _requestsStream;

  CollectionReference<Map<String, dynamic>> get _rides =>
      FirebaseFirestore.instance.collection('rides');

  String get _uid => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    _activeStream = _rides
        .where('driverId', isEqualTo: _uid)
        .where('status', isEqualTo: 'accepted')
        .snapshots();
    _requestsStream =
        _rides.where('status', isEqualTo: 'requested').snapshots();

    // نحدّث الشاشة كل ثانيتين لإخفاء الطلبات التي انتهت مهلتها
    _ticker = Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted && _hasOpen) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _extent.dispose();
    _recenter.dispose();
    super.dispose();
  }

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  LatLng? _point(dynamic v) =>
      v is GeoPoint ? LatLng(v.latitude, v.longitude) : null;

  // موقع السائق من الخريطة (نحدّث عند التحرك أكثر من 30 متراً)
  void _onLocation(LatLng p) {
    final last = _me;
    if (last == null || const Distance().as(LengthUnit.Meter, last, p) > 30) {
      setState(() => _me = p);
    }
  }

  // الطلبات المفتوحة: ضمن نصف القطر، ولم تنتهِ مهلتها، مرتبة بالأقرب
  List<_NearbyRequest> _nearby(_Docs docs) {
    final me = _me;
    if (me == null) return [];

    final now = DateTime.now();
    final result = <_NearbyRequest>[];

    for (final doc in docs) {
      final data = doc.data();
      final pickup = _point(data['pickup']);
      if (pickup == null) continue;

      final created = data['createdAt'];
      if (created is Timestamp) {
        final age = now.difference(created.toDate()).inSeconds;
        if (age > RequestConfig.timeoutSeconds + 2) continue;
      }

      final km = const Distance().as(LengthUnit.Kilometer, me, pickup);
      if (km > RequestConfig.radiusKm) continue;

      result.add(_NearbyRequest(doc, km));
    }

    result.sort((a, b) => a.km.compareTo(b.km));
    return result;
  }

  // إنهاء الرحلة ثم فتح شاشة تقييم العميل
  Future<void> _complete(String rideId, Map<String, dynamic> ride) async {
    try {
      await _rides.doc(rideId).update({
        'status': 'completed',
        'completedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      _msg('تعذر إنهاء الرحلة، حاول مجدداً.');
      return;
    }
    if (!mounted) return;

    final fare = (ride['fare'] as num?)?.toDouble() ?? 0.0;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DriverRatingScreen(
          rideId: rideId,
          customerName: (ride['customerName'] ?? '').toString(),
          fare: fare,
          paymentMethod: (ride['paymentMethod'] ?? '').toString(),
        ),
      ),
    );
  }

  // فتح تفاصيل الطلب، وعند العودة نحدّث الشاشة (قد يكون العرض أُرسل)
  Future<void> _openDetails(String rideId, Map<String, dynamic> ride) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => RideDetailsScreen(rideId: rideId, ride: ride),
      ),
    );
    if (mounted) setState(() {});
  }

  void _openWallet() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const DriverWalletScreen()),
    );
  }

  // فتح شاشة من القائمة الجانبية (نغلق القائمة أولاً)
  void _go(Widget screen) {
    Navigator.pop(context);
    Navigator.push(context, MaterialPageRoute(builder: (context) => screen));
  }

  // ---------------- القائمة الجانبية ----------------

  Widget _drawerItem(IconData icon, String label, VoidCallback onTap,
      {Color? color}) {
    return ListTile(
      leading: Icon(icon, color: color ?? Brand.blue),
      title: Text(label,
          style: TextStyle(fontWeight: FontWeight.w600, color: color)),
      onTap: onTap,
    );
  }

  Widget _drawer() {
    final user = FirebaseAuth.instance.currentUser;
    final name =
        (user?.displayName ?? '').isEmpty ? 'الكابتن' : user!.displayName!;
    final email = user?.email ?? '';

    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            margin: EdgeInsets.zero,
            decoration: const BoxDecoration(gradient: Brand.splashGradient),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                const CircleAvatar(
                  radius: 28,
                  backgroundColor: Colors.white,
                  child: Icon(Icons.person, color: Brand.blue, size: 34),
                ),
                const SizedBox(height: 10),
                Text(name,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold)),
                Text(email,
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          ),
          _drawerItem(Icons.history, 'سجل رحلاتي',
              () => _go(const DriverHistoryScreen())),
          _drawerItem(Icons.notifications, 'الإشعارات',
              () => _go(const NotificationsScreen(audience: 'drivers'))),
          _drawerItem(Icons.account_balance_wallet, 'المحفظة والأرباح',
              () => _go(const DriverWalletScreen())),
          _drawerItem(Icons.person, 'الملف الشخصي',
              () => _go(const DriverProfileScreen())),
          _drawerItem(Icons.support_agent, 'تواصل معنا',
              () => _go(const ContactUsScreen())),
          _drawerItem(Icons.volume_up, 'تجربة صوت التنبيه', () {
            SoundService.test();
          }),
          const Divider(),
          _drawerItem(
            Icons.logout,
            'تسجيل الخروج',
            () async {
              await FirebaseAuth.instance.signOut();
              if (mounted) {
                Navigator.of(context).popUntil((route) => route.isFirst);
              }
            },
            color: Colors.red,
          ),
        ],
      ),
    );
  }

  // ---------------- الشريط العلوي العائم ----------------

  Widget _topBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(34),
        boxShadow: const [
          BoxShadow(
            color: Color(0x261546CC),
            blurRadius: 22,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Material(
            color: Brand.blue.shade50,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => _scaffoldKey.currentState?.openDrawer(),
              child: const SizedBox(
                width: 48,
                height: 48,
                child: Icon(Icons.menu_rounded, color: Brand.blue),
              ),
            ),
          ),
          const Expanded(
            child: Text(
              'لوحة السائق',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Brand.navy,
              ),
            ),
          ),
          IconButton(
            tooltip: 'المحفظة والأرباح',
            onPressed: _openWallet,
            icon: const Icon(Icons.account_balance_wallet_outlined,
                color: Brand.blue, size: 28),
          ),
          const BellButton(audience: 'drivers'),
        ],
      ),
    );
  }

  Widget _statusPill(String text, Color bg, Color dot, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(30),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 3)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(text,
              style: TextStyle(
                  color: fg, fontWeight: FontWeight.w700, fontSize: 14)),
        ],
      ),
    );
  }

  Widget _locateButton() {
    return Material(
      color: Colors.white,
      elevation: 6,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _recenter.value++,
        child: const SizedBox(
          width: 50,
          height: 50,
          child: Icon(Icons.gps_fixed, color: Brand.blue),
        ),
      ),
    );
  }

  // ---------------- محتوى اللوحة السفلية ----------------

  Widget _switchRow(bool blocked) {
    final String subtitle = blocked
        ? 'متوقف تلقائياً بسبب المستحقات'
        : (_isOnline
            ? 'تظهر لك الطلبات القريبة على الخريطة'
            : 'لن تصلك طلبات');

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'أنا متصل لاستقبال الرحلات',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Brand.navy,
                ),
              ),
              const SizedBox(height: 2),
              Text(subtitle,
                  style: const TextStyle(color: Colors.black54, fontSize: 13)),
            ],
          ),
        ),
        Switch(
          value: blocked ? false : _isOnline,
          onChanged: blocked ? null : (v) => setState(() => _isOnline = v),
          thumbColor: WidgetStateProperty.all(Colors.white),
          trackColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? Brand.blue
                : Colors.grey.shade400,
          ),
          trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
        ),
      ],
    );
  }

  // تلميح يظهر قبل أول لمسة فقط (المتصفح يمنع الصوت حتى تلمس الشاشة)
  Widget _soundHint() {
    return ValueListenableBuilder<bool>(
      valueListenable: SoundService.unlockedNotifier,
      builder: (context, unlocked, _) {
        if (unlocked) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              Icon(Icons.touch_app, color: Colors.orange.shade800, size: 18),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'المس أي مكان في الشاشة لتفعيل صوت التنبيه.',
                  style: TextStyle(fontSize: 12, color: Colors.orange),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // بطاقة الرصيد المتدرجة (أزرق)، وتتحول للبرتقالي المحمر عند وجود دَين
  Widget _balanceCard(WalletData w, bool blocked) {
    final bool owes = w.ready && w.debt > 0;
    final limit = WalletConfig.debtLimit;

    final String title;
    final String value;
    final String sub;

    if (w.loading) {
      title = 'رصيدك';
      value = '...';
      sub = 'جارٍ تحميل المحفظة';
    } else if (w.error) {
      title = 'رصيدك';
      value = '--';
      sub = 'تعذر تحميل المحفظة. تحقق من الاتصال';
    } else if (owes) {
      title = 'المستحق للشركة';
      value = w.debt.toStringAsFixed(1);
      sub = blocked
          ? 'بلغ الحد الأقصى، سدّد ليُعاد تفعيل الاستقبال'
          : 'الحد الأقصى للدين ${limit.toStringAsFixed(0)} د.ل';
    } else {
      title = 'رصيدك';
      value = w.credit.toStringAsFixed(1);
      sub = w.freePeriod
          ? 'فترة مجانية: لا عمولة على رحلاتك حالياً'
          : (w.credit > 0
              ? 'تُخصم منه عمولة رحلاتك تلقائياً'
              : 'لا مستحقات عليك حالياً');
    }

    final Color shadow = owes ? const Color(0x55B23A1E) : const Color(0x553563E6);
    final Color buttonText = owes ? const Color(0xFFB23A1E) : Brand.blue.shade800;

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
      decoration: BoxDecoration(
        gradient: owes ? Brand.debtGradient : Brand.balanceGradient,
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(color: shadow, blurRadius: 22, offset: const Offset(0, 10)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(color: Colors.white70, fontSize: 16)),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 46,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  )),
              const SizedBox(width: 8),
              const Text('د.ل',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 4),
          Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 14)),
          const SizedBox(height: 16),
          Material(
            color: Colors.white,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: _openWallet,
              child: SizedBox(
                height: 54,
                width: double.infinity,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.account_balance_wallet_outlined,
                        color: buttonText),
                    const SizedBox(width: 10),
                    Text('المحفظة والأرباح',
                        style: TextStyle(
                          color: buttonText,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        )),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _footnote() {
    return const Text(
      'للسداد افتح المحفظة واختر «سداد بكرت شحن»',
      textAlign: TextAlign.center,
      style: TextStyle(color: Colors.black45, fontSize: 13),
    );
  }

  Widget _hint(IconData icon, String text, Color color) {
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: TextStyle(color: color, fontSize: 13)),
          ),
        ],
      ),
    );
  }

  // رسائل الحالة تحت البطاقة (غير متصل، لا طلبات، ...)
  List<Widget> _hints(
    bool hasActive,
    List<_NearbyRequest> nearby,
    _Snap open,
    bool blocked,
  ) {
    if (hasActive) return [];
    if (blocked) {
      return [
        _hint(Icons.block, 'الحساب موقوف مؤقتاً لبلوغ حد المستحقات', Colors.red)
      ];
    }
    if (!_isOnline) {
      return [
        _hint(Icons.pause_circle_outline,
            'أنت غير متصل حالياً. فعّل المفتاح لاستقبال الطلبات.', Colors.grey)
      ];
    }
    if (open.hasError) {
      return [
        _hint(Icons.cloud_off, 'تعذر تحميل الطلبات. تحقق من الاتصال.',
            Colors.orange)
      ];
    }
    if (!open.hasData) {
      return [_hint(Icons.hourglass_top, 'جارٍ تحميل الطلبات...', Colors.grey)];
    }
    if (_me == null) {
      return [
        _hint(Icons.my_location, 'جارٍ تحديد موقعك لعرض الطلبات القريبة...',
            Colors.grey)
      ];
    }
    if (nearby.isEmpty) {
      return [
        _hint(
          Icons.radar,
          'لا توجد طلبات ضمن ${RequestConfig.radiusKm.toStringAsFixed(0)} كم منك الآن. سيظهر الطلب هنا وعلى الخريطة فور وصوله.',
          Brand.blue,
        )
      ];
    }
    return [];
  }

  // ---------------- الرحلة الجارية ----------------

  Widget _info(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Brand.blue),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 14))),
        ],
      ),
    );
  }

  Widget _activeCard(String rideId, Map<String, dynamic> ride) {
    final fare = (ride['fare'] as num?)?.toDouble() ?? 0.0;
    final started = ride.containsKey('startedAt');

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Brand.blue.shade50,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Brand.blue.shade100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.local_taxi, color: Brand.blue),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('رحلة جارية',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Brand.navy)),
              ),
              Text('${Pricing.format(fare)} د.ل',
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Brand.blue)),
            ],
          ),
          const SizedBox(height: 12),
          DriverLocationSender(key: ValueKey('loc-$rideId'), rideId: rideId),
          const SizedBox(height: 10),
          DriverTripControls(
              key: ValueKey('trip-$rideId'), rideId: rideId, ride: ride),
          const SizedBox(height: 10),
          _info(Icons.person_outline,
              'العميل: ${(ride['customerName'] ?? '').toString()}'),
          _info(Icons.flag_outlined,
              'الوجهة: ${(ride['destination'] ?? '').toString()}'),
          _info(Icons.payments_outlined,
              'الدفع: ${(ride['paymentMethod'] ?? '').toString()}'),
          if (started) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 52,
              child: ElevatedButton.icon(
                onPressed: () => _complete(rideId, ride),
                icon: const Icon(Icons.flag, color: Colors.white),
                label: const Text('إنهاء الرحلة',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Brand.blue,
                  shape: const StadiumBorder(),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------- بطاقات الطلبات ----------------

  Widget _chip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F3F9),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.black54),
          const SizedBox(width: 4),
          Text(text, style: const TextStyle(fontSize: 11, color: Colors.black87)),
        ],
      ),
    );
  }

  Widget _requestTile(_NearbyRequest r) {
    final ride = r.doc.data();
    final fare = (ride['fare'] as num?)?.toDouble() ?? 0.0;
    final km = (ride['distanceKm'] as num?)?.toDouble();
    final sent = OfferState.hasSent(r.doc.id);
    final payment = (ride['paymentMethod'] ?? '').toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: sent ? Colors.green : Brand.blue.shade100,
          width: sent ? 1.5 : 1,
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x141546CC), blurRadius: 14, offset: Offset(0, 5)),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => _openDetails(r.doc.id, ride),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor:
                    sent ? Colors.green.shade50 : Brand.blue.shade50,
                child: Icon(sent ? Icons.check : Icons.person_pin_circle,
                    color: sent ? Colors.green : Brand.blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text((ride['destination'] ?? '').toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Brand.navy)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _chip(Icons.near_me, '${r.km.toStringAsFixed(1)} كم عنك'),
                        if (km != null)
                          _chip(Icons.route, 'رحلة ${km.toStringAsFixed(1)} كم'),
                        if (payment.isNotEmpty) _chip(Icons.payments, payment),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(Pricing.format(fare),
                      style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Brand.blue)),
                  const Text('د.ل',
                      style: TextStyle(fontSize: 12, color: Colors.black54)),
                  const SizedBox(height: 4),
                  Text(sent ? 'تم إرسال عرضك' : 'عرض ›',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: sent ? Colors.green : Brand.blue)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------- بناء الشاشة ----------------

  @override
  Widget build(BuildContext context) {
    return WalletBuilder(
      driverId: _uid,
      builder: (context, wallet) {
        final blocked = wallet.ready && wallet.debt >= WalletConfig.debtLimit;
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _activeStream,
          builder: (context, active) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _requestsStream,
              builder: (context, open) =>
                  _page(wallet, blocked, active, open),
            );
          },
        );
      },
    );
  }

  Widget _page(WalletData wallet, bool blocked, _Snap active, _Snap open) {
    final _Docs activeDocs = active.data?.docs ?? [];
    final bool hasActive = activeDocs.isNotEmpty;

    final _Docs openDocs = open.data?.docs ?? [];
    _hasOpen = openDocs.isNotEmpty;

    final bool showRequests = !hasActive && _isOnline && !blocked;
    final nearby = showRequests ? _nearby(openDocs) : <_NearbyRequest>[];

    // صوت تنبيه عند ظهور طلب قريب جديد
    final currentIds = nearby.map((r) => r.doc.id).toSet();
    final fresh = currentIds.difference(_knownRequests);
    _knownRequests
      ..clear()
      ..addAll(currentIds);
    if (fresh.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => SoundService.notify());
    }

    // دبابيس الطلبات القريبة على الخريطة
    final markers = <MapRequest>[];
    for (final r in nearby) {
      final point = _point(r.doc.data()['pickup']);
      if (point == null) continue;
      final fare = (r.doc.data()['fare'] as num?)?.toDouble() ?? 0.0;
      final label = OfferState.hasSent(r.doc.id)
          ? 'عرضك ✓'
          : '${Pricing.format(fare)} د.ل';
      markers.add(MapRequest(r.doc.id, point, label));
    }

    final activeRide = hasActive ? activeDocs.first.data() : null;

    // شارة الحالة
    final String pillText;
    final Color pillBg;
    final Color pillDot;
    final Color pillFg;
    if (hasActive) {
      pillText = 'رحلة جارية';
      pillBg = Brand.blue.shade50;
      pillDot = Brand.blue;
      pillFg = Brand.blue.shade800;
    } else if (blocked) {
      pillText = 'موقوف · بلغ حد المستحقات';
      pillBg = const Color(0xFFFDE7E4);
      pillDot = Colors.red;
      pillFg = const Color(0xFFB3261E);
    } else if (_isOnline) {
      pillText = 'متصل · بانتظار الطلبات';
      pillBg = const Color(0xFFE1F7EA);
      pillDot = const Color(0xFF35B873);
      pillFg = const Color(0xFF1B6B45);
    } else {
      pillText = 'غير متصل';
      pillBg = const Color(0xFFECEEF3);
      pillDot = Colors.grey;
      pillFg = const Color(0xFF475069);
    }

    final List<Widget> topSection = [];
    if (hasActive) {
      final doc = activeDocs.first;
      topSection.add(const SizedBox(height: 14));
      topSection.add(_activeCard(doc.id, doc.data()));
    } else if (nearby.isNotEmpty) {
      topSection.add(const SizedBox(height: 14));
      topSection.add(Text(
        'طلبات قريبة (${nearby.length})',
        style: const TextStyle(
            fontSize: 16, fontWeight: FontWeight.w800, color: Brand.navy),
      ));
      topSection.add(const SizedBox(height: 2));
      topSection.add(const Text(
        'أرسل عرضك للعميل، وهو من يختار السائق.',
        style: TextStyle(color: Colors.black54, fontSize: 12),
      ));
      topSection.add(const SizedBox(height: 10));
      topSection.addAll(nearby.map(_requestTile));
    } else {
      topSection.add(const SizedBox(height: 14));
    }

    return Scaffold(
      key: _scaffoldKey,
      drawer: _drawer(),
      body: LayoutBuilder(
        builder: (context, c) {
          final h = c.maxHeight;
          final top = MediaQuery.of(context).padding.top;

          return Stack(
            children: [
              Positioned.fill(
                child: DriverMap(
                  requests: markers,
                  onLocation: _onLocation,
                  onRequestTap: (id) {
                    for (final r in nearby) {
                      if (r.doc.id == id) {
                        _openDetails(r.doc.id, r.doc.data());
                        return;
                      }
                    }
                  },
                  pickup: _point(activeRide?['pickup']),
                  destination: _point(activeRide?['destinationPoint']),
                  topInset: top + 140,
                  recenter: _recenter,
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _topBar(),
                      const SizedBox(height: 10),
                      _statusPill(pillText, pillBg, pillDot, pillFg),
                    ],
                  ),
                ),
              ),
              // زر "موقعي" يتحرك مع اللوحة
              ValueListenableBuilder<double>(
                valueListenable: _extent,
                builder: (context, e, _) {
                  final bottom = (h * e + 14).clamp(0.0, h - 160.0).toDouble();
                  return Positioned(
                    left: 16,
                    bottom: bottom,
                    child: _locateButton(),
                  );
                },
              ),
              NotificationListener<DraggableScrollableNotification>(
                onNotification: (n) {
                  _extent.value = n.extent;
                  return false;
                },
                child: DraggableScrollableSheet(
                  initialChildSize: _sheetStart,
                  minChildSize: 0.17,
                  maxChildSize: 0.92,
                  builder: (context, controller) {
                    return Container(
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius:
                            BorderRadius.vertical(top: Radius.circular(34)),
                        boxShadow: [
                          BoxShadow(
                            blurRadius: 24,
                            color: Color(0x33000000),
                            offset: Offset(0, -4),
                          ),
                        ],
                      ),
                      child: ListView(
                        controller: controller,
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
                        children: [
                          Center(
                            child: Container(
                              width: 44,
                              height: 5,
                              margin: const EdgeInsets.only(bottom: 14),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade300,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                          _switchRow(blocked),
                          _soundHint(),
                          ...topSection,
                          _balanceCard(wallet, blocked),
                          const SizedBox(height: 14),
                          _footnote(),
                          ..._hints(hasActive, nearby, open, blocked),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
// نهاية الملف
