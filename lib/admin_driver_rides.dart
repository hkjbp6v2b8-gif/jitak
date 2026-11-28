import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'pricing.dart';

// رحلات سائق معيّن (للإدارة)
class AdminDriverRidesScreen extends StatefulWidget {
  final String driverId;
  final String driverName;

  const AdminDriverRidesScreen({
    Key? key,
    required this.driverId,
    required this.driverName,
  }) : super(key: key);

  @override
  State<AdminDriverRidesScreen> createState() => _AdminDriverRidesScreenState();
}

class _AdminDriverRidesScreenState extends State<AdminDriverRidesScreen> {
  String _filter = 'all';

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _stream =
      FirebaseFirestore.instance
          .collection('rides')
          .where('driverId', isEqualTo: widget.driverId)
          .snapshots();

  String _date(dynamic ts) {
    if (ts is! Timestamp) return '';
    final d = ts.toDate();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}/${two(d.month)}/${two(d.day)}  ${two(d.hour)}:${two(d.minute)}';
  }

  int _millis(Map<String, dynamic> d) {
    final t = d['createdAt'];
    return t is Timestamp
        ? t.millisecondsSinceEpoch
        : DateTime.now().millisecondsSinceEpoch;
  }

  String _label(String s) {
    switch (s) {
      case 'completed':
        return 'مكتملة';
      case 'cancelled':
        return 'ملغاة';
      case 'accepted':
        return 'جارية';
      default:
        return s;
    }
  }

  Color _color(String s) {
    switch (s) {
      case 'completed':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.teal;
    }
  }

  Widget _stat(String label, String value, {Color? color}) {
    return Column(
      children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        const SizedBox(height: 4),
        Text(value,
            style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 17,
                color: color ?? Colors.black87)),
      ],
    );
  }

  Widget _chip(String value, String label, int count) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: ChoiceChip(
        label: Text('$label ($count)'),
        selected: _filter == value,
        onSelected: (_) => setState(() => _filter = value),
      ),
    );
  }

  Widget _rideCard(Map<String, dynamic> r) {
    final status = (r['status'] ?? '').toString();
    final color = _color(status);
    final fare = (r['fare'] as num?)?.toDouble() ?? 0.0;
    final km = (r['distanceKm'] as num?)?.toDouble();
    final wait = (r['waitFee'] as num?)?.toInt() ?? 0;
    final rating = r['rating'];
    final note = (r['ratingNote'] ?? '').toString();
    final customer = (r['customerName'] ?? '').toString();

    final info = <String>[
      _date(r['createdAt']),
      if (km != null) '${km.toStringAsFixed(1)} كم',
      (r['paymentMethod'] ?? '').toString(),
    ].where((s) => s.isNotEmpty).join(' • ');

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: color.withOpacity(0.15),
              child: Icon(Icons.directions_car, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text((r['destination'] ?? '').toString(),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(info, style: const TextStyle(fontSize: 12)),
                  if (customer.isNotEmpty)
                    Text('العميل: $customer',
                        style: const TextStyle(fontSize: 12)),
                  if (wait > 0)
                    Text('شامل رسم انتظار $wait د.ل',
                        style: const TextStyle(
                            fontSize: 12, color: Colors.orange)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(_label(status),
                          style: TextStyle(
                              color: color,
                              fontSize: 12,
                              fontWeight: FontWeight.bold)),
                      if (rating is int) ...[
                        const SizedBox(width: 8),
                        const Icon(Icons.star, color: Colors.amber, size: 16),
                        Text('$rating', style: const TextStyle(fontSize: 12)),
                      ],
                    ],
                  ),
                  if (note.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('"$note"',
                          style: const TextStyle(
                              fontSize: 12,
                              color: Colors.grey,
                              fontStyle: FontStyle.italic)),
                    ),
                ],
              ),
            ),
            Text('${Pricing.format(fare)} د.ل',
                style: const TextStyle(
                    fontWeight: FontWeight.bold, color: Colors.teal)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.driverName.isEmpty ? 'السائق' : widget.driverName;

    return Scaffold(
      appBar: AppBar(
        title: Text('رحلات $name'),
        backgroundColor: Colors.teal,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _stream,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(
              child: Text('تعذر تحميل الرحلات.',
                  style: TextStyle(color: Colors.grey)),
            );
          }
          if (!snap.hasData) {
            return const Center(
                child: CircularProgressIndicator(color: Colors.teal));
          }

          final all = snap.data!.docs.map((d) => d.data()).toList();
          all.sort((a, b) => _millis(b).compareTo(_millis(a)));

          var completed = 0, cancelled = 0, active = 0;
          var income = 0.0, ratingSum = 0.0, ratingCount = 0;
          for (final r in all) {
            final s = r['status'];
            if (s == 'completed') {
              completed++;
              income += (r['fare'] as num?)?.toDouble() ?? 0.0;
              final rt = r['rating'];
              if (rt is num) {
                ratingSum += rt;
                ratingCount++;
              }
            } else if (s == 'cancelled') {
              cancelled++;
            } else if (s == 'accepted') {
              active++;
            }
          }

          final shown = _filter == 'all'
              ? all
              : all.where((r) => r['status'] == _filter).toList();

          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Card(
                color: Colors.teal.shade50,
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _stat('كل الرحلات', '${all.length}'),
                          _stat('مكتملة', '$completed', color: Colors.green),
                          _stat('ملغاة', '$cancelled', color: Colors.red),
                        ],
                      ),
                      const Divider(height: 22),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _stat('مجموع الأجرة',
                              '${Pricing.format(income)} د.ل',
                              color: Colors.teal),
                          _stat(
                              'متوسط التقييم',
                              ratingCount == 0
                                  ? 'لا يوجد'
                                  : '${(ratingSum / ratingCount).toStringAsFixed(1)} ★ ($ratingCount)'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _chip('all', 'الكل', all.length),
                    _chip('completed', 'مكتملة', completed),
                    _chip('cancelled', 'ملغاة', cancelled),
                    _chip('accepted', 'جارية', active),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (shown.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(30),
                  child: Center(
                    child: Text('لا توجد رحلات في هذا القسم.',
                        style: TextStyle(color: Colors.grey)),
                  ),
                )
              else
                ...shown.map(_rideCard),
            ],
          );
        },
      ),
    );
  }
}
// نهاية الملف
