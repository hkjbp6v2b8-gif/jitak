import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';
import 'package:jitak/brand.dart';
import 'ride_history_screen.dart';
import 'settings_screen.dart';
import 'ride_status_screen.dart';
import 'customer_map.dart';
import 'pricing.dart';
import 'routing_service.dart';
import 'geocoding_service.dart';
import 'place_search_box.dart';
import 'notifications_screen.dart';
import 'contact_us_screen.dart';
import 'bell_button.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const double _sheetStart = 0.46;
  static const double _sheetDetails = 0.62;
  static const String _payment = 'نقداً (كاش)';

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final DraggableScrollableController _sheet = DraggableScrollableController();
  final ValueNotifier<double> _extent = ValueNotifier<double>(_sheetStart);
  final ValueNotifier<int> _recenter = ValueNotifier<int>(0);

  final TextEditingController _note = TextEditingController();
  final TextEditingController _promo = TextEditingController();

  double _discount = 0.0;
  String _promoCode = '';
  bool _loading = false;

  LatLng? _pickup; // موقع العميل الحالي
  LatLng? _destination; // الوجهة المختارة
  List<LatLng> _route = [];
  double? _km;
  bool _estimated = false; // المسافة تقديرية (تعذر جلب المسار)
  bool _routing = false;
  int _token = 0;

  // اسم المكان الذي وضعه البحث تلقائياً في خانة وصف الوجهة
  String _autoNoteText = '';

  @override
  void dispose() {
    _note.dispose();
    _promo.dispose();
    _extent.dispose();
    _recenter.dispose();
    _sheet.dispose();
    super.dispose();
  }

  void _msg(String text, {Color? color}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), backgroundColor: color),
    );
  }

  // ---------------- الخصم والأجرة ----------------

  void _applyPromo() {
    FocusScope.of(context).unfocus();
    final code = _promo.text.trim().toUpperCase();
    if (code.isEmpty) {
      _msg('يرجى إدخال كود الخصم أولاً.');
    } else if (code == 'JITAK10' || code == 'WELCOME') {
      setState(() {
        _discount = 3.0;
        _promoCode = code;
      });
      _promo.clear();
      _msg('تم تطبيق الكوبون ($code)! تم خصم 3 د.ل', color: Colors.green);
    } else {
      _msg('كود الخصم غير صحيح أو منتهي الصلاحية!', color: Colors.red);
    }
  }

  void _removePromo() {
    setState(() {
      _discount = 0.0;
      _promoCode = '';
    });
  }

  // السعر من المسافة قبل الخصم
  double? get _routeFare => _km == null ? null : Pricing.fareForKm(_km!);

  // السعر النهائي بعد الخصم
  double? get _finalFare {
    final fare = _routeFare;
    if (fare == null) return null;
    final value = fare - _discount;
    return value > 0 ? value : 0.0;
  }

  int _minutes(double km) {
    final m = (km / 30 * 60).ceil();
    return m < 1 ? 1 : m;
  }

  // ---------------- الوجهة والمسار ----------------

  void _expandSheet() {
    if (!_sheet.isAttached) return;
    _sheet.animateTo(
      _sheetDetails,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  void _shrinkSheet() {
    if (!_sheet.isAttached) return;
    _sheet.animateTo(
      _sheetStart,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  // ضبط الوجهة وحساب المسار والمسافة
  Future<void> _setDestination(LatLng point) async {
    final pickup = _pickup;
    if (pickup == null) {
      _msg('انتظر حتى يتم تحديد موقعك الحالي أولاً.');
      return;
    }

    FocusScope.of(context).unfocus();
    final token = ++_token;
    setState(() {
      _destination = point;
      _route = [];
      _km = null;
      _estimated = false;
      _routing = true;
    });
    _expandSheet();

    final result = await RoutingService.getRoute(pickup, point);
    if (!mounted || token != _token) return;

    if (result != null) {
      setState(() {
        _route = result.points;
        _km = result.distanceKm;
        _estimated = false;
        _routing = false;
      });
    } else {
      // بديل: مسافة الخط المستقيم × 1.3 كتقدير
      final straight =
          const Distance().as(LengthUnit.Kilometer, pickup, point);
      setState(() {
        _route = [pickup, point];
        _km = straight * 1.3;
        _estimated = true;
        _routing = false;
      });
      _msg('تعذر جلب المسار، السعر تقديري.');
    }
  }

  void _clearDestination() {
    FocusScope.of(context).unfocus();
    setState(() {
      _token++;
      _destination = null;
      _route = [];
      _km = null;
      _estimated = false;
      _routing = false;
      _autoNoteText = '';
      _note.clear();
    });
    _shrinkSheet();
  }

  // الضغط على الخريطة
  Future<void> _onMapTap(LatLng point) async {
    // إن كان الوصف من البحث السابق فنمسحه لأن الوجهة تغيّرت
    if (_autoNoteText.isNotEmpty && _note.text == _autoNoteText) {
      _note.clear();
    }
    _autoNoteText = '';
    await _setDestination(point);
  }

  // اختيار نتيجة من البحث
  Future<void> _onPlaceSelected(PlaceResult place) async {
    _autoNoteText = place.name;
    _note.text = place.name;
    await _setDestination(place.point);
  }

  // ---------------- طلب الرحلة ----------------

  Future<void> _requestRide() async {
    final user = FirebaseAuth.instance.currentUser;
    final pickup = _pickup;
    final destination = _destination;
    final km = _km;
    final fare = _finalFare;

    if (user == null) return;
    if (pickup == null) {
      _msg('انتظر حتى يتم تحديد موقعك الحالي.');
      return;
    }
    if (destination == null || km == null || fare == null) {
      _msg('اختر وجهتك بالبحث أو بالضغط على الخريطة أولاً!');
      return;
    }

    final note = _note.text.trim();

    setState(() => _loading = true);
    try {
      final ref = await FirebaseFirestore.instance.collection('rides').add({
        'customerId': user.uid,
        'customerName': user.displayName ?? '',
        'destination': note.isEmpty ? 'وجهة على الخريطة' : note,
        'fare': fare,
        'distanceKm': (km * 10).round() / 10,
        'paymentMethod': _payment,
        'status': 'requested',
        'pickup': GeoPoint(pickup.latitude, pickup.longitude),
        'destinationPoint':
            GeoPoint(destination.latitude, destination.longitude),
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
            builder: (context) => RideStatusScreen(rideId: ref.id)),
      );
    } catch (_) {
      _msg('تعذر إرسال الطلب، حاول مجدداً.', color: Colors.red);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ---------------- القائمة الجانبية ----------------

  void _go(Widget screen) {
    Navigator.pop(context);
    Navigator.push(context, MaterialPageRoute(builder: (context) => screen));
  }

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
        (user?.displayName ?? '').isEmpty ? 'عميلنا العزيز' : user!.displayName!;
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
          _drawerItem(Icons.history, 'رحلاتي',
              () => _go(const RideHistoryScreen())),
          _drawerItem(Icons.notifications, 'الإشعارات',
              () => _go(const NotificationsScreen(audience: 'customers'))),
          _drawerItem(Icons.support_agent, 'المساعدة وتواصل معنا',
              () => _go(const ContactUsScreen(role: 'customer'))),
          _drawerItem(Icons.settings, 'الإعدادات',
              () => _go(const SettingsScreen())),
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

  // ---------------- الشريط العلوي ----------------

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
              'جيتك',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: Brand.navy,
              ),
            ),
          ),
          const BellButton(audience: 'customers'),
        ],
      ),
    );
  }

  Widget _locatingPill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
      decoration: BoxDecoration(
        color: Brand.blue.shade50,
        borderRadius: BorderRadius.circular(30),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 3)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2, color: Brand.blue),
          ),
          const SizedBox(width: 10),
          Text('جارٍ تحديد موقعك...',
              style: TextStyle(
                  color: Brand.blue.shade800,
                  fontWeight: FontWeight.w700,
                  fontSize: 13)),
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

  Widget _handle() {
    return Center(
      child: Container(
        width: 44,
        height: 5,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: Colors.grey.shade300,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
  }

  // قبل اختيار الوجهة
  List<Widget> _searchState() {
    return [
      const Text(
        'إلى أين تريد الذهاب؟',
        style: TextStyle(
            fontSize: 24, fontWeight: FontWeight.w900, color: Brand.navy),
      ),
      const SizedBox(height: 4),
      const Text(
        'اكتب اسم المكان، أو اضغط على الخريطة',
        style: TextStyle(color: Colors.black54, fontSize: 14),
      ),
      const SizedBox(height: 16),
      PlaceSearchBox(near: _pickup, onSelected: _onPlaceSelected),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Brand.blue.shade50,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            const Icon(Icons.touch_app, color: Brand.blue),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'اضغط على أي نقطة في الخريطة لتحديدها كوجهة، وسنحسب لك المسار والسعر فوراً.',
                style: TextStyle(color: Brand.blue.shade800, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  // بطاقة المسار: من موقعك إلى وجهتك
  Widget _routeCard() {
    final label = _note.text.trim().isEmpty ? 'وجهة على الخريطة' : _note.text.trim();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F8FD),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Brand.blue.shade50),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: Brand.blue,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: const [
                    BoxShadow(blurRadius: 4, color: Colors.black26)
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('من',
                        style: TextStyle(color: Colors.black45, fontSize: 12)),
                    Text(
                      _pickup == null ? 'جارٍ تحديد موقعك...' : 'موقعك الحالي',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, color: Brand.navy),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                width: 2,
                height: 18,
                margin: const EdgeInsets.symmetric(vertical: 3),
                color: Brand.blue.shade100,
              ),
            ),
          ),
          Row(
            children: [
              const Icon(Icons.location_on, color: Color(0xFFE53935), size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('إلى',
                        style: TextStyle(color: Colors.black45, fontSize: 12)),
                    Text(label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, color: Brand.navy)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  InputDecoration _fieldDecoration(String hint, IconData icon) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.black38, fontSize: 14),
      filled: true,
      fillColor: const Color(0xFFF1F3F9),
      prefixIcon: Icon(icon, color: Brand.blue),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide.none,
      ),
    );
  }

  // كود الخصم
  Widget _promoBlock() {
    if (_promoCode.isNotEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.green.shade50,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.green.shade200),
        ),
        child: Row(
          children: [
            const Icon(Icons.local_offer, color: Colors.green),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'تم تطبيق $_promoCode (خصم ${Pricing.format(_discount)} د.ل)',
                style: TextStyle(
                    color: Colors.green.shade800, fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: 'إزالة الخصم',
              onPressed: _removePromo,
              icon: const Icon(Icons.close, size: 20),
            ),
          ],
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _promo,
            textCapitalization: TextCapitalization.characters,
            decoration: _fieldDecoration('لديك كود خصم؟', Icons.local_offer_outlined),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          height: 50,
          child: ElevatedButton(
            onPressed: _applyPromo,
            style: ElevatedButton.styleFrom(
              backgroundColor: Brand.blue,
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 22),
            ),
            child: const Text('تطبيق',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w800)),
          ),
        ),
      ],
    );
  }

  Widget _paymentRow() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F8FD),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: Brand.blue.shade50,
            child: const Icon(Icons.payments_outlined,
                color: Brand.blue, size: 20),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('طريقة الدفع',
                    style: TextStyle(color: Colors.black45, fontSize: 12)),
                Text('نقداً (كاش) • ادفع للكابتن عند الوصول',
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Brand.navy,
                        fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // بطاقة الأجرة المتدرجة + زر الطلب
  Widget _fareCard() {
    final fare = _finalFare;
    final routeFare = _routeFare;
    final km = _km;
    final canRequest =
        fare != null && !_routing && _pickup != null && !_loading;

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
      decoration: BoxDecoration(
        gradient: Brand.balanceGradient,
        borderRadius: BorderRadius.circular(32),
        boxShadow: const [
          BoxShadow(
              color: Color(0x553563E6), blurRadius: 22, offset: Offset(0, 10)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('الأجرة المقدّرة',
              style: TextStyle(color: Colors.white70, fontSize: 16)),
          const SizedBox(height: 4),
          if (_routing)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.5, color: Colors.white),
                  ),
                  SizedBox(width: 12),
                  Text('جارٍ حساب المسار...',
                      style: TextStyle(color: Colors.white, fontSize: 16)),
                ],
              ),
            )
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(fare == null ? '--' : Pricing.format(fare),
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
            if (_discount > 0 && routeFare != null)
              Text(
                'بدلاً من ${Pricing.format(routeFare)} د.ل (خصم ${Pricing.format(_discount)} د.ل)',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            if (km != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '${km.toStringAsFixed(1)} كم • نحو ${_minutes(km)} دقيقة${_estimated ? ' • تقديري' : ''}',
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ),
          ],
          const SizedBox(height: 16),
          Opacity(
            opacity: canRequest || _loading ? 1 : 0.6,
            child: Material(
              color: Colors.white,
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: canRequest ? _requestRide : null,
                child: SizedBox(
                  height: 56,
                  width: double.infinity,
                  child: Center(
                    child: _loading
                        ? SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                                strokeWidth: 3, color: Brand.blue.shade800),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.local_taxi, color: Brand.blue.shade800),
                              const SizedBox(width: 10),
                              Text('اطلب الآن',
                                  style: TextStyle(
                                    color: Brand.blue.shade800,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                  )),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // بعد اختيار الوجهة
  List<Widget> _detailsState() {
    return [
      Row(
        children: [
          const Expanded(
            child: Text(
              'تفاصيل رحلتك',
              style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w900, color: Brand.navy),
            ),
          ),
          Material(
            color: const Color(0xFFF1F3F9),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _clearDestination,
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Icon(Icons.close, size: 20, color: Colors.black54),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      _routeCard(),
      const SizedBox(height: 12),
      TextField(
        controller: _note,
        onChanged: (_) => setState(() {}),
        decoration: _fieldDecoration(
            'وصف الوجهة (اختياري)', Icons.edit_location_alt_outlined),
      ),
      const SizedBox(height: 12),
      _promoBlock(),
      const SizedBox(height: 12),
      _paymentRow(),
      const SizedBox(height: 16),
      _fareCard(),
    ];
  }

  // ---------------- بناء الشاشة ----------------

  @override
  Widget build(BuildContext context) {
    final hasDestination = _destination != null;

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
                child: CustomerMap(
                  destination: _destination,
                  route: _route,
                  onTap: _onMapTap,
                  onLocated: (p) {
                    final first = _pickup == null;
                    _pickup = p;
                    if (first && mounted) setState(() {});
                  },
                  topInset: top + 110,
                  bottomInset: h * (hasDestination ? _sheetDetails : _sheetStart),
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
                      if (_pickup == null) ...[
                        const SizedBox(height: 10),
                        _locatingPill(),
                      ],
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
                  controller: _sheet,
                  initialChildSize: _sheetStart,
                  minChildSize: 0.2,
                  maxChildSize: 0.93,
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
                          _handle(),
                          if (hasDestination)
                            ..._detailsState()
                          else
                            ..._searchState(),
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
