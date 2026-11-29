import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';
import 'rating_screen.dart';
import 'pricing.dart';
import 'live_ride_map.dart';
import 'contact_buttons.dart';
import 'trip_phase.dart';
import 'request_config.dart';
import 'offers_map.dart';
import 'sound_service.dart';

class RideStatusScreen extends StatefulWidget {
  final String rideId;

  const RideStatusScreen({Key? key, required this.rideId}) : super(key: key);

  @override
  State<RideStatusScreen> createState() => _RideStatusScreenState();
}

class _RideStatusScreenState extends State<RideStatusScreen> {
  bool _navigated = false;
  bool _arrivalShown = false;
  bool _expiring = false;
  DateTime? _localArrival;

  DocumentReference<Map<String, dynamic>> get _ref =>
      FirebaseFirestore.instance.collection('rides').doc(widget.rideId);

  LatLng? _point(dynamic v) =>
      v is GeoPoint ? LatLng(v.latitude, v.longitude) : null;

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _cancel() async {
    try {
      await _ref.update({
        'status': 'cancelled',
        'cancelledAt': FieldValue.serverTimestamp(),
        'cancelReason': 'customer',
      });
    } catch (_) {
      _snack('تعذر إلغاء الرحلة، حاول مجدداً.');
    }
  }

  // انتهت مهلة الطلب: نلغيه إن كان ما زال "requested"
  Future<void> _expire() async {
    if (_expiring) return;
    _expiring = true;
    try {
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final snap = await tx.get(_ref);
        if (snap.data()?['status'] != 'requested') return;
        tx.update(_ref, {
          'status': 'cancelled',
          'cancelledAt': FieldValue.serverTimestamp(),
          'cancelReason': 'timeout',
        });
      });
    } catch (_) {
      _expiring = false; // نعيد المحاولة في اللحظة التالية
    }
  }

  // العميل يختار أحد السائقين الذين عرضوا خدمتهم
  Future<void> _choose(String driverId, String driverName) async {
    try {
      await _ref.update({
        'status': 'accepted',
        'driverId': driverId,
        'driverName': driverName,
        'acceptedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      _snack('تعذر اختيار هذا الكابتن. ربما انتهت المهلة أو توقف عرضه.');
    }
  }

  Widget _cancelButton(String label) {
    return OutlinedButton(
      onPressed: _cancel,
      child: Text(label, style: const TextStyle(color: Colors.red)),
    );
  }

  Widget _contactButtons() {
    return ContactButtons(
      rideId: widget.rideId,
      me: 'customer',
      other: 'driver',
      otherLabel: 'الكابتن',
    );
  }

  Widget _screen({
    required Widget icon,
    required String title,
    required String subtitle,
    List<Widget> actions = const [],
  }) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('حالة الرحلة'),
        backgroundColor: Colors.teal,
        automaticallyImplyLeading: false,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              const SizedBox(height: 20),
              Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Text(subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey, fontSize: 14)),
              const SizedBox(height: 28),
              ...actions,
            ],
          ),
        ),
      ),
    );
  }

  Widget _back(String label) {
    return ElevatedButton(
      onPressed: () => Navigator.of(context).pop(),
      style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
      child: Text(label, style: const TextStyle(color: Colors.white)),
    );
  }

  Widget _loadingScreen() {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator(color: Colors.teal)),
    );
  }

  // وقت وصول الكابتن (من الخادم، أو وقت محلي مؤقتاً)
  DateTime _arrivedAt(Map<String, dynamic> data) {
    final v = data['arrivedAt'];
    if (v is Timestamp) return v.toDate();
    _localArrival ??= DateTime.now();
    return _localArrival!;
  }

  // إشعار داخل التطبيق: وصل الكابتن
  void _showArrivalDialog(String driverName) {
    SoundService.notify();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.directions_car, color: Colors.teal, size: 48),
        title: Text('وصل $driverName!', textAlign: TextAlign.center),
        content: Text(
          'مدة الانتظار المجاني: ${WaitConfig.freeMinutes} دقيقة.\n'
          'ثم مهلة إضافية ${WaitConfig.extraMinutes} دقائق، وبعدها يُضاف ${WaitConfig.fee} د.ل إلى أجرة الرحلة.',
          textAlign: TextAlign.center,
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
            child: const Text('حسناً', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  // شريط المرحلة: عدّاد الانتظار، أو "بدأت رحلتك"
  Widget? _phaseBanner(Map<String, dynamic> data) {
    if (data.containsKey('startedAt')) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.green.shade50,
          border: Border.all(color: Colors.green),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Row(
          children: [
            Icon(Icons.directions_car, color: Colors.green),
            SizedBox(width: 10),
            Expanded(
              child: Text('بدأت رحلتك. نتمنى لك رحلة سعيدة.',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
    }
    if (data.containsKey('arrivedAt')) {
      return WaitCountdown(arrivedAt: _arrivedAt(data), forDriver: false);
    }
    return null;
  }

  // بعد اختيار الكابتن: مراحل الرحلة + خريطة مباشرة + أزرار التواصل
  Widget _acceptedView(
      Map<String, dynamic> data, String driverName, String details) {
    final pickup = _point(data['pickup']);
    final dest = _point(data['destinationPoint']);
    final driver = _point(data['driverLocation']);
    final started = data.containsKey('startedAt');
    final arrived = data.containsKey('arrivedAt');

    // أول مرة نرى فيها وصول الكابتن: نافذة تنبيه
    if (arrived && !started && !_arrivalShown) {
      _arrivalShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showArrivalDialog(driverName);
      });
    }

    final banner = _phaseBanner(data);
    final String title = started
        ? 'رحلتك جارية'
        : (arrived ? 'وصل $driverName' : 'كابتنك $driverName في الطريق');

    // طلب قديم بلا إحداثيات
    if (pickup == null || dest == null) {
      return _screen(
        icon: const Icon(Icons.directions_car, size: 90, color: Colors.teal),
        title: title,
        subtitle: started ? details : 'الكابتن في طريقه إليك.\n$details',
        actions: [
          if (banner != null) ...[banner, const SizedBox(height: 12)],
          _contactButtons(),
          if (!started) ...[
            const SizedBox(height: 12),
            _cancelButton('إلغاء الرحلة'),
          ],
        ],
      );
    }

    String? distanceText;
    if (!arrived && !started) {
      if (driver == null) {
        distanceText = 'جارٍ انتظار موقع الكابتن...';
      } else {
        final km = const Distance().as(LengthUnit.Kilometer, driver, pickup);
        distanceText = 'الكابتن يبعد عنك نحو ${km.toStringAsFixed(1)} كم';
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('حالة الرحلة'),
        backgroundColor: Colors.teal,
        automaticallyImplyLeading: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (banner != null) ...[banner, const SizedBox(height: 12)],
          LiveRideMap(
            pickup: pickup,
            destination: dest,
            driver: driver,
            height: 300,
          ),
          const SizedBox(height: 16),
          Text(title,
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          if (distanceText != null) ...[
            const SizedBox(height: 8),
            Text(distanceText,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.teal,
                    fontSize: 15,
                    fontWeight: FontWeight.bold)),
          ],
          const SizedBox(height: 8),
          Text(details,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey, fontSize: 14)),
          const SizedBox(height: 16),
          _contactButtons(),
          if (!started) ...[
            const SizedBox(height: 12),
            Center(child: _cancelButton('إلغاء الرحلة')),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _ref.snapshots(),
      builder: (context, snap) {
        if (snap.hasError) {
          return _screen(
            icon: const Icon(Icons.error_outline, size: 80, color: Colors.red),
            title: 'تعذر تحميل الرحلة',
            subtitle: 'تحقق من الاتصال وحاول مجدداً.',
            actions: [_back('العودة')],
          );
        }
        if (!snap.hasData) return _loadingScreen();

        final data = snap.data!.data();
        if (data == null) {
          return _screen(
            icon: const Icon(Icons.help_outline, size: 80, color: Colors.grey),
            title: 'الرحلة غير موجودة',
            subtitle: '',
            actions: [_back('العودة')],
          );
        }

        final status = (data['status'] ?? '').toString();
        final destination = (data['destination'] ?? '').toString();
        final fare = (data['fare'] as num?)?.toDouble() ?? 0.0;
        final waitFee = (data['waitFee'] as num?)?.toInt() ?? 0;
        final driverName = (data['driverName'] ?? 'الكابتن').toString();

        var details =
            'الوجهة: $destination\nالتكلفة: ${Pricing.format(fare)} د.ل';
        if (waitFee > 0) {
          details += '\n(شامل رسم انتظار $waitFee د.ل)';
        }

        if (status == 'completed') {
          if (!_navigated) {
            _navigated = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (context) =>
                      RatingScreen(tripFare: fare, rideId: widget.rideId),
                ),
              );
            });
          }
          return _loadingScreen();
        }

        if (status == 'cancelled') {
          // انتهت مهلة الطلب بلا كابتن
          if (data['cancelReason'] == 'timeout') {
            return _screen(
              icon:
                  const Icon(Icons.search_off, size: 90, color: Colors.orange),
              title: 'لم يتوفر كابتن حالياً',
              subtitle:
                  'لم يعرض أي كابتن خدمته على طلبك، أو لم تختر أحداً في المهلة. جرّب مرة أخرى، فقد يتوفر كابتن قريب.',
              actions: [_back('إعادة المحاولة')],
            );
          }
          return _screen(
            icon:
                const Icon(Icons.cancel_outlined, size: 90, color: Colors.red),
            title: 'تم إلغاء الرحلة',
            subtitle: details,
            actions: [_back('العودة للرئيسية')],
          );
        }

        if (status == 'accepted') {
          return _acceptedView(data, driverName, details);
        }

        // requested: عروض السائقين
        return _RequestedPanel(
          key: ValueKey('panel-${widget.rideId}'),
          rideId: widget.rideId,
          data: data,
          details: details,
          onChoose: _choose,
          onCancel: _cancel,
          onExpire: _expire,
        );
      },
    );
  }
}

// عرض سائق
class _Offer {
  final String id;
  final String name;
  final String car;
  final String plate;
  final LatLng point;
  final double km;

  const _Offer(this.id, this.name, this.car, this.plate, this.point, this.km);
}

// شاشة الانتظار والاختيار: العروض على الخريطة وبطاقات السائقين
class _RequestedPanel extends StatefulWidget {
  final String rideId;
  final Map<String, dynamic> data;
  final String details;
  final Future<void> Function(String driverId, String driverName) onChoose;
  final VoidCallback onCancel;
  final VoidCallback onExpire;

  const _RequestedPanel({
    Key? key,
    required this.rideId,
    required this.data,
    required this.details,
    required this.onChoose,
    required this.onCancel,
    required this.onExpire,
  }) : super(key: key);

  @override
  State<_RequestedPanel> createState() => _RequestedPanelState();
}

class _RequestedPanelState extends State<_RequestedPanel> {
  // سرعة تقديرية لحساب وقت الوصول (كم/س) ومعامل طول الطريق
  static const double _speedKmh = 30;
  static const double _roadFactor = 1.3;

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _offersStream =
      FirebaseFirestore.instance
          .collection('rides')
          .doc(widget.rideId)
          .collection('offers')
          .snapshots();

  Timer? _timer;
  DateTime? _localStart;
  final Set<String> _known = {};
  int _offerCount = 0;
  bool _choosing = false;

  DateTime get _start {
    final created = widget.data['createdAt'];
    if (created is Timestamp) return created.toDate();
    return _localStart ??= DateTime.now();
  }

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      final age = DateTime.now().difference(_start).inSeconds;
      if (age >= _limit(_offerCount)) widget.onExpire();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // مدة بقاء الطلب: بلا عروض = مهلة العروض، ومع عروض = + مهلة الاختيار
  int _limit(int offers) => offers == 0
      ? RequestConfig.timeoutSeconds
      : RequestConfig.timeoutSeconds + RequestConfig.chooseSeconds;

  LatLng? get _pickup {
    final g = widget.data['pickup'];
    return g is GeoPoint ? LatLng(g.latitude, g.longitude) : null;
  }

  List<_Offer> _parse(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    final now = DateTime.now();
    final pickup = _pickup;
    final list = <_Offer>[];

    for (final d in docs) {
      final m = d.data();
      final loc = m['location'];
      if (loc is! GeoPoint) continue;

      // نُخفي العرض إن توقف موقعه عن التجدد (أغلق السائق التطبيق مثلاً)
      final up = m['locationUpdatedAt'];
      if (up is Timestamp && now.difference(up.toDate()).inSeconds > 40) {
        continue;
      }

      final point = LatLng(loc.latitude, loc.longitude);
      final km = pickup == null
          ? 0.0
          : const Distance().as(LengthUnit.Kilometer, pickup, point);

      list.add(_Offer(
        d.id,
        (m['driverName'] ?? 'الكابتن').toString(),
        (m['car'] ?? '').toString(),
        (m['plate'] ?? '').toString(),
        point,
        km,
      ));
    }

    list.sort((a, b) => a.km.compareTo(b.km));
    return list;
  }

  // صوت عند وصول عرض جديد
  void _announceNew(List<_Offer> offers) {
    final fresh = offers.map((o) => o.id).toSet().difference(_known);
    if (fresh.isEmpty) return;
    _known.addAll(fresh);
    WidgetsBinding.instance.addPostFrameCallback((_) => SoundService.notify());
  }

  String _dist(double km) {
    if (km < 1) {
      final m = ((km * 1000) / 10).round() * 10;
      return '${m < 10 ? 10 : m} م';
    }
    return '${km.toStringAsFixed(1)} كم';
  }

  int _etaMinutes(double km) {
    final minutes = (km * _roadFactor / _speedKmh * 60).ceil();
    return minutes < 1 ? 1 : minutes;
  }

  Future<void> _confirmChoose(_Offer o) async {
    if (_choosing) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('اختيار ${o.name}؟'),
        content: Text(
          '${o.car.isEmpty ? '' : 'السيارة: ${o.car}\n'}'
          '${o.plate.isEmpty ? '' : 'اللوحة: ${o.plate}\n'}'
          'يبعد عنك ${_dist(o.km)} (يصلك خلال نحو ${_etaMinutes(o.km)} دقيقة تقريباً).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('رجوع'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
            child:
                const Text('اختيار', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _choosing = true);
    await widget.onChoose(o.id, o.name);
    if (mounted) setState(() => _choosing = false);
  }

  // شريط الحالة: عدّاد دائري + شرح
  Widget _banner(int offerCount, int remaining, int limit) {
    final age = DateTime.now().difference(_start).inSeconds;

    final String text;
    if (offerCount == 0) {
      text =
          'نعرض طلبك على الكباتن القريبين منك (ضمن ${RequestConfig.radiusKm.toStringAsFixed(0)} كم). إن لم يعرض أحد خدمته خلال $remaining ثانية يُلغى الطلب.';
    } else if (age < RequestConfig.timeoutSeconds) {
      text =
          'وصلك $offerCount ${offerCount == 1 ? 'عرض' : 'عروض'}. قد يصلك المزيد، فاختر الآن أو انتظر قليلاً. ينتهي الطلب خلال $remaining ثانية.';
    } else {
      text = 'اختر الكابتن المناسب. ينتهي الطلب خلال $remaining ثانية.';
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.teal.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.teal.shade200),
      ),
      child: Row(
        children: [
          SizedBox(
            height: 54,
            width: 54,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  height: 54,
                  width: 54,
                  child: CircularProgressIndicator(
                    value: limit == 0 ? 0 : remaining / limit,
                    strokeWidth: 5,
                    color: Colors.teal,
                    backgroundColor: Colors.grey.shade300,
                  ),
                ),
                Text('$remaining',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }

  Widget _offerCard(_Offer o, bool nearest) {
    final extra = [
      if (o.car.isNotEmpty) o.car,
      if (o.plate.isNotEmpty) 'لوحة ${o.plate}',
    ].join(' • ');

    return Card(
      elevation: nearest ? 4 : 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: nearest ? Colors.green : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor:
                  (nearest ? Colors.green : Colors.teal).withOpacity(0.15),
              child: Icon(Icons.directions_car,
                  color: nearest ? Colors.green : Colors.teal),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(o.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 15)),
                      ),
                      if (nearest) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.green,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text('الأقرب',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ],
                  ),
                  if (extra.isNotEmpty)
                    Text(extra, style: const TextStyle(fontSize: 12)),
                  Text(
                    'يبعد ${_dist(o.km)} • يصلك خلال نحو ${_etaMinutes(o.km)} د (تقديري)',
                    style: const TextStyle(
                        fontSize: 12,
                        color: Colors.teal,
                        fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: _choosing ? null : () => _confirmChoose(o),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
              child:
                  const Text('اختيار', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _offersStream,
      builder: (context, snap) {
        final offers = _parse(snap.data?.docs ?? []);
        _offerCount = offers.length;
        _announceNew(offers);

        final age = DateTime.now().difference(_start).inSeconds;
        final limit = _limit(offers.length);
        final remaining = (limit - age).clamp(0, limit);
        final pickup = _pickup;

        return Scaffold(
          appBar: AppBar(
            title: Text(offers.isEmpty ? 'جارٍ البحث عن كابتن...' : 'اختر كابتنك'),
            backgroundColor: Colors.teal,
            automaticallyImplyLeading: false,
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _banner(offers.length, remaining, limit),
              const SizedBox(height: 12),
              if (offers.isNotEmpty && pickup != null) ...[
                OffersMap(
                  pickup: pickup,
                  offers: [
                    for (var i = 0; i < offers.length; i++)
                      OfferPin(
                        offers[i].id,
                        offers[i].point,
                        _dist(offers[i].km),
                        nearest: i == 0,
                      ),
                  ],
                  onTap: (id) {
                    for (final o in offers) {
                      if (o.id == id) {
                        _confirmChoose(o);
                        return;
                      }
                    }
                  },
                  height: 260,
                ),
                const SizedBox(height: 12),
              ],
              if (offers.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: SizedBox(
                      height: 60,
                      width: 60,
                      child: CircularProgressIndicator(
                          strokeWidth: 5, color: Colors.teal),
                    ),
                  ),
                )
              else
                for (var i = 0; i < offers.length; i++)
                  _offerCard(offers[i], i == 0),
              const SizedBox(height: 8),
              Text(widget.details,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey, fontSize: 13)),
              const SizedBox(height: 12),
              Center(
                child: OutlinedButton(
                  onPressed: widget.onCancel,
                  child: const Text('إلغاء الطلب',
                      style: TextStyle(color: Colors.red)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
// نهاية الملف
