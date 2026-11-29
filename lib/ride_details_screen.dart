import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';
import 'ride_map.dart';
import 'pricing.dart';
import 'request_config.dart';
import 'offer_state.dart';

// تفاصيل الطلب للسائق: يرسل عرضه للعميل، والعميل هو من يختار
class RideDetailsScreen extends StatefulWidget {
  final String rideId;
  final Map<String, dynamic> ride;

  const RideDetailsScreen({
    Key? key,
    required this.rideId,
    required this.ride,
  }) : super(key: key);

  @override
  State<RideDetailsScreen> createState() => _RideDetailsScreenState();
}

class _RideDetailsScreenState extends State<RideDetailsScreen> {
  bool _loading = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // الثواني المتبقية من مهلة العروض (null إن لم يُعرف وقت الإنشاء)
  int? get _remaining {
    final created = widget.ride['createdAt'];
    if (created is! Timestamp) return null;
    return RequestConfig.timeoutSeconds -
        DateTime.now().difference(created.toDate()).inSeconds;
  }

  LatLng? _point(dynamic value) {
    if (value is GeoPoint) return LatLng(value.latitude, value.longitude);
    return null;
  }

  Future<void> _offer() async {
    final messenger = ScaffoldMessenger.of(context);

    setState(() => _loading = true);
    final error = await OfferState.send(widget.rideId);
    if (!mounted) return;

    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      setState(() => _loading = false);
      return;
    }

    messenger.showSnackBar(
      const SnackBar(
        content: Text(
            'تم إرسال عرضك للعميل. إن اختارك ستظهر الرحلة تلقائياً في شاشتك.'),
      ),
    );
    Navigator.pop(context, true);
  }

  Widget _info(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, color: Colors.teal, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 15)),
          ),
        ],
      ),
    );
  }

  // شريط مهلة الطلب
  Widget _timeoutBanner(int? remaining) {
    if (remaining == null) return const SizedBox.shrink();

    final expired = remaining <= 0;
    final color = expired ? Colors.red : Colors.orange.shade800;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(expired ? Icons.timer_off : Icons.timer, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              expired
                  ? 'انتهت مهلة استقبال العروض لهذا الطلب.'
                  : 'تستقبل العروض خلال $remaining ثانية، أرسل عرضك بسرعة.',
              style: TextStyle(color: color, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
    final pickup = _point(ride['pickup']);
    final destination = _point(ride['destinationPoint']);
    final fare = (ride['fare'] as num?)?.toDouble() ?? 0.0;
    final km = (ride['distanceKm'] as num?)?.toDouble();
    final remaining = _remaining;
    final expired = remaining != null && remaining <= 0;
    final sent = OfferState.hasSent(widget.rideId);

    return Scaffold(
      appBar: AppBar(
        title: const Text('تفاصيل الطلب'),
        backgroundColor: Colors.teal,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!sent) _timeoutBanner(remaining),
          if (pickup != null && destination != null)
            RideMap(
              key: ValueKey(widget.rideId),
              pickup: pickup,
              destination: destination,
              height: 280,
            )
          else
            Container(
              height: 120,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Text(
                'لا توجد إحداثيات لهذه الرحلة (طلب قديم).',
                style: TextStyle(color: Colors.grey),
              ),
            ),
          const SizedBox(height: 16),
          Card(
            elevation: 3,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _info(Icons.person,
                      'العميل: ${(ride['customerName'] ?? '').toString()}'),
                  _info(Icons.flag,
                      'الوجهة: ${(ride['destination'] ?? '').toString()}'),
                  if (km != null)
                    _info(Icons.straighten,
                        'المسافة: ${km.toStringAsFixed(1)} كم'),
                  _info(Icons.payments,
                      'التكلفة: ${Pricing.format(fare)} د.ل'),
                  _info(Icons.account_balance_wallet,
                      'الدفع: ${(ride['paymentMethod'] ?? '').toString()}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (sent)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                border: Border.all(color: Colors.green),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(Icons.check_circle, color: Colors.green),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'تم إرسال عرضك للعميل. إن اختارك ستظهر الرحلة تلقائياً في شاشتك.',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            )
          else
            const Text(
              'عند الضغط يصل العميل عرضك مع اسمك وسيارتك وموقعك الحالي، وهو من يختار السائق الذي يناسبه.',
              style: TextStyle(color: Colors.grey, fontSize: 13),
            ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: (_loading || expired || sent) ? null : _offer,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.teal,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              minimumSize: const Size(double.infinity, 50),
            ),
            child: _loading
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : Text(
                    sent
                        ? 'تم إرسال عرضك'
                        : (expired ? 'انتهت المهلة' : 'إرسال عرضي للعميل'),
                    style: const TextStyle(
                        fontSize: 16,
                        color: Colors.white,
                        fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
// نهاية الملف
