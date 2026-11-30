import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'pricing.dart';

// رحلة مختصرة للحساب
class _R {
  final DateTime created;
  final String status;
  final String reason;
  final double fare;
  final double km;
  final String driverId;
  final String driverName;

  const _R(this.created, this.status, this.reason, this.fare, this.km,
      this.driverId, this.driverName);
}

// إحصاءات التطبيق للإدارة (آخر 30 يوماً)
class AdminStatsScreen extends StatefulWidget {
  const AdminStatsScreen({Key? key}) : super(key: key);

  @override
  State<AdminStatsScreen> createState() => _AdminStatsScreenState();
}

class _AdminStatsScreenState extends State<AdminStatsScreen> {
  static const int _maxRides = 3000;

  bool _loading = true;
  bool _failed = false;
  bool _truncated = false;
  List<_R> _rides = [];
  int _approved = 0;
  int _pending = 0;
  int _rejected = 0;
  int _customers = 0;
  int _days = 7;
  DateTime? _loadedAt;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });

    try {
      final db = FirebaseFirestore.instance;
      final since = DateTime.now().subtract(const Duration(days: 30));

      final snap = await db
          .collection('rides')
          .where('createdAt',
              isGreaterThanOrEqualTo: Timestamp.fromDate(since))
          .limit(_maxRides)
          .get();

      final list = <_R>[];
      for (final d in snap.docs) {
        final m = d.data();
        final c = m['createdAt'];
        if (c is! Timestamp) continue;
        list.add(_R(
          c.toDate(),
          (m['status'] ?? '').toString(),
          (m['cancelReason'] ?? '').toString(),
          (m['fare'] as num?)?.toDouble() ?? 0.0,
          (m['distanceKm'] as num?)?.toDouble() ?? 0.0,
          (m['driverId'] ?? '').toString(),
          (m['driverName'] ?? '').toString(),
        ));
      }

      final users = db.collection('users');
      final counts = await Future.wait([
        users
            .where('role', isEqualTo: 'driver')
            .where('status', isEqualTo: 'approved')
            .count()
            .get(),
        users
            .where('role', isEqualTo: 'driver')
            .where('status', isEqualTo: 'pending')
            .count()
            .get(),
        users
            .where('role', isEqualTo: 'driver')
            .where('status', isEqualTo: 'rejected')
            .count()
            .get(),
        users.where('role', isEqualTo: 'customer').count().get(),
      ]);

      if (!mounted) return;
      setState(() {
        _rides = list;
        _truncated = snap.docs.length >= _maxRides;
        _approved = counts[0].count ?? 0;
        _pending = counts[1].count ?? 0;
        _rejected = counts[2].count ?? 0;
        _customers = counts[3].count ?? 0;
        _loadedAt = DateTime.now();
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _loading = false;
        });
      }
    }
  }

  List<_R> get _inPeriod {
    final now = DateTime.now();
    final from = _days == 1
        ? DateTime(now.year, now.month, now.day)
        : now.subtract(Duration(days: _days));
    return _rides.where((r) => !r.created.isBefore(from)).toList();
  }

  Widget _tile(String label, String value, IconData icon, Color color) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: color.withOpacity(0.12),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 17)),
                  Text(label,
                      style: const TextStyle(color: Colors.grey, fontSize: 11)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _title(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(text,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
    );
  }

  Widget _chip(int days, String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: _days == days,
        onSelected: (_) => setState(() => _days = days),
      ),
    );
  }

  // أعمدة آخر 7 أيام: الطلبات والمكتمل منها
  Widget _chart() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = List.generate(7, (i) => today.subtract(Duration(days: 6 - i)));

    final data = days.map((d) {
      final next = d.add(const Duration(days: 1));
      final list = _rides
          .where((r) => !r.created.isBefore(d) && r.created.isBefore(next))
          .toList();
      return [list.length, list.where((r) => r.status == 'completed').length];
    }).toList();

    final maxV = data.fold<int>(1, (m, c) => c[0] > m ? c[0] : m);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                for (var i = 0; i < 7; i++)
                  Column(
                    children: [
                      Text('${data[i][1]}/${data[i][0]}',
                          style: const TextStyle(fontSize: 10)),
                      const SizedBox(height: 4),
                      Container(
                        width: 22,
                        height: data[i][0] == 0 ? 2 : 90 * data[i][0] / maxV,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            height: data[i][0] == 0
                                ? 0
                                : 90 * data[i][0] / maxV * data[i][1] / data[i][0],
                            decoration: BoxDecoration(
                              color: Colors.teal,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text('${days[i].day}/${days[i].month}',
                          style: const TextStyle(fontSize: 10)),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 8),
            const Text('الرقم فوق العمود: المكتملة / كل الطلبات (الأخضر = المكتملة)',
                style: TextStyle(color: Colors.grey, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إحصاءات التطبيق'),
        backgroundColor: Colors.teal,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث',
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Colors.teal))
          : _failed
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('تعذر تحميل الإحصاءات.',
                          style: TextStyle(color: Colors.grey)),
                      const SizedBox(height: 12),
                      ElevatedButton(
                          onPressed: _load,
                          child: const Text('إعادة المحاولة')),
                    ],
                  ),
                )
              : _content(),
    );
  }

  Widget _content() {
    final rides = _inPeriod;
    final total = rides.length;
    final done = rides.where((r) => r.status == 'completed').toList();
    final timeout = rides
        .where((r) => r.status == 'cancelled' && r.reason == 'timeout')
        .length;
    final cancelled = rides
        .where((r) => r.status == 'cancelled' && r.reason != 'timeout')
        .length;
    final income = done.fold<double>(0, (s, r) => s + r.fare);
    final avgFare = done.isEmpty ? 0.0 : income / done.length;
    final avgKm =
        done.isEmpty ? 0.0 : done.fold<double>(0, (s, r) => s + r.km) / done.length;
    final rate = total == 0 ? 0 : (done.length * 100 / total).round();

    // أفضل السائقين بعدد الرحلات المكتملة
    final byDriver = <String, List<_R>>{};
    for (final r in done) {
      if (r.driverId.isEmpty) continue;
      (byDriver[r.driverId] ??= []).add(r);
    }
    final top = byDriver.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Row(
          children: [
            _chip(1, 'اليوم'),
            _chip(7, '7 أيام'),
            _chip(30, '30 يوماً'),
          ],
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 2.2,
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
          children: [
            _tile('طلبات الرحلات', '$total', Icons.receipt_long, Colors.teal),
            _tile('رحلات مكتملة', '${done.length}', Icons.check_circle,
                Colors.green),
            _tile('ألغاها العملاء', '$cancelled', Icons.cancel, Colors.red),
            _tile('بلا كابتن (انتهت مهلتها)', '$timeout', Icons.search_off,
                Colors.orange),
            _tile('إجمالي الأجرة', '${Pricing.format(income)} د.ل',
                Icons.payments, Colors.teal),
            _tile('متوسط الأجرة', '${avgFare.toStringAsFixed(1)} د.ل',
                Icons.price_change, Colors.blueGrey),
            _tile('نسبة الإتمام', '$rate%', Icons.percent, Colors.green),
            _tile('متوسط المسافة', '${avgKm.toStringAsFixed(1)} كم',
                Icons.route, Colors.blueGrey),
          ],
        ),
        _title('آخر 7 أيام'),
        _chart(),
        _title('أفضل السائقين في الفترة'),
        if (top.isEmpty)
          const Text('لا رحلات مكتملة في هذه الفترة.',
              style: TextStyle(color: Colors.grey))
        else
          ...top.take(5).toList().asMap().entries.map((e) {
            final list = e.value.value;
            final name = list.first.driverName.isEmpty
                ? 'سائق'
                : list.first.driverName;
            final sum = list.fold<double>(0, (s, r) => s + r.fare);
            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.teal.shade50,
                  child: Text('${e.key + 1}',
                      style: const TextStyle(
                          color: Colors.teal, fontWeight: FontWeight.bold)),
                ),
                title: Text(name,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${list.length} رحلة مكتملة'),
                trailing: Text('${Pricing.format(sum)} د.ل',
                    style: const TextStyle(
                        color: Colors.teal, fontWeight: FontWeight.bold)),
              ),
            );
          }),
        _title('المستخدمون'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 2.2,
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
          children: [
            _tile('سائقون مفعّلون', '$_approved', Icons.verified, Colors.green),
            _tile('بانتظار القبول', '$_pending', Icons.hourglass_top,
                Colors.orange),
            _tile('سائقون مرفوضون', '$_rejected', Icons.block, Colors.red),
            _tile('العملاء', '$_customers', Icons.people, Colors.teal),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'البيانات من آخر 30 يوماً${_truncated ? ' (أول $_maxRides رحلة فقط)' : ''}'
          '${_loadedAt == null ? '' : '، حُمّلت عند ${_loadedAt!.hour.toString().padLeft(2, '0')}:${_loadedAt!.minute.toString().padLeft(2, '0')}'}. اضغط تحديث لإعادة التحميل.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.grey, fontSize: 11),
        ),
      ],
    );
  }
}
// نهاية الملف
