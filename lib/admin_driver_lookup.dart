import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'wallet_builder.dart';
import 'admin_driver_rides.dart';

// بحث الإدارة عن سائق: برقم الهاتف، أو الاسم، أو اللوحة
class DriverLookupScreen extends StatefulWidget {
  const DriverLookupScreen({Key? key}) : super(key: key);

  @override
  State<DriverLookupScreen> createState() => _DriverLookupScreenState();
}

class _DriverLookupScreenState extends State<DriverLookupScreen> {
  final TextEditingController _controller = TextEditingController();
  String _q = '';

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _stream =
      FirebaseFirestore.instance
          .collection('users')
          .where('role', isEqualTo: 'driver')
          .snapshots();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // أرقام عربية-هندية إلى لاتينية
  String _latin(String s) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    final b = StringBuffer();
    for (final ch in s.split('')) {
      final i = arabic.indexOf(ch);
      b.write(i >= 0 ? '$i' : ch);
    }
    return b.toString();
  }

  // يوحّد صيغ الأرقام: 0912.. و +218912.. و 00218912.. كلها تصير 912..
  String _norm(String s) {
    var d = _latin(s).replaceAll(RegExp(r'[^0-9]'), '');
    if (d.startsWith('00')) d = d.substring(2);
    if (d.startsWith('218')) d = d.substring(3);
    if (d.startsWith('0')) d = d.substring(1);
    return d;
  }

  bool _matches(Map<String, dynamic> d, String raw) {
    final q = raw.trim();
    if (q.isEmpty) return false;

    final hasLetters = RegExp(r'[A-Za-z\u0621-\u064A]').hasMatch(q);
    if (hasLetters) {
      final text = q.toLowerCase();
      return [d['name'], d['carModel'], d['plateNumber'], d['email']]
          .any((v) => (v ?? '').toString().toLowerCase().contains(text));
    }

    // أرقام: هاتف أو لوحة
    final digits = _norm(q);
    if (digits.length < 4) return false;
    final phone = _norm((d['phone'] ?? '').toString());
    final plate = _latin((d['plateNumber'] ?? '').toString());
    return phone.contains(digits) || plate.contains(_latin(q.trim()));
  }

  String _date(dynamic ts) {
    if (ts is! Timestamp) return '';
    final d = ts.toDate();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}/${two(d.month)}/${two(d.day)}';
  }

  Widget _line(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Colors.teal),
          const SizedBox(width: 8),
          Expanded(
            child: SelectableText(text, style: const TextStyle(fontSize: 14)),
          ),
        ],
      ),
    );
  }

  Widget _walletLine(WalletData w) {
    if (w.loading) {
      return const Text('جارٍ حساب الرصيد...',
          style: TextStyle(color: Colors.grey, fontSize: 12));
    }
    if (w.error) {
      return const Text('تعذر حساب الرصيد.',
          style: TextStyle(color: Colors.red, fontSize: 12));
    }
    final hasCredit = w.credit > 0;
    final balance = hasCredit
        ? 'رصيد: +${w.credit.toStringAsFixed(1)} د.ل'
        : 'مستحق للشركة: ${w.debt.toStringAsFixed(1)} د.ل';
    return Text(
      '$balance  •  المدفوع: ${w.paidTotal.toStringAsFixed(1)} د.ل  •  الرحلات المكتملة: ${w.tripsTotal}',
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: hasCredit ? Colors.green.shade700 : Colors.black87,
      ),
    );
  }

  Widget _card(
      QueryDocumentSnapshot<Map<String, dynamic>> doc, bool showWallet) {
    final d = doc.data();
    final status = (d['status'] ?? 'pending').toString();

    final String statusText;
    final Color statusColor;
    if (status == 'approved') {
      statusText = 'مفعّل';
      statusColor = Colors.green;
    } else if (status == 'rejected') {
      statusText = 'موقوف/مرفوض';
      statusColor = Colors.red;
    } else {
      statusText = 'قيد المراجعة';
      statusColor = Colors.orange;
    }

    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text((d['name'] ?? '').toString(),
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.bold)),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(statusText,
                      style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Directionality(
              textDirection: TextDirection.ltr,
              child: _line(Icons.phone, (d['phone'] ?? '').toString()),
            ),
            _line(Icons.email_outlined, (d['email'] ?? '').toString()),
            _line(Icons.directions_car,
                '${(d['carModel'] ?? '').toString()}  •  لوحة ${(d['plateNumber'] ?? '').toString()}'),
            if (_date(d['createdAt']).isNotEmpty)
              _line(Icons.event, 'تاريخ التسجيل: ${_date(d['createdAt'])}'),
            if (showWallet && status == 'approved') ...[
              const SizedBox(height: 6),
              WalletBuilder(
                driverId: doc.id,
                builder: (context, w) => _walletLine(w),
              ),
            ],
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => AdminDriverRidesScreen(
                      driverId: doc.id,
                      driverName: (d['name'] ?? '').toString(),
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.history, color: Colors.white, size: 18),
              label: const Text('رحلات السائق',
                  style: TextStyle(color: Colors.white)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal,
                minimumSize: const Size(double.infinity, 42),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('بحث عن سائق'),
        backgroundColor: Colors.teal,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: (v) => setState(() => _q = v),
              decoration: InputDecoration(
                hintText: 'رقم الهاتف، أو الاسم، أو اللوحة',
                prefixIcon: const Icon(Icons.search, color: Colors.teal),
                suffixIcon: _q.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _controller.clear();
                          setState(() => _q = '');
                        },
                      ),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _stream,
              builder: (context, snap) {
                if (snap.hasError) {
                  return const Center(
                    child: Text('تعذر تحميل السائقين.',
                        style: TextStyle(color: Colors.grey)),
                  );
                }
                if (!snap.hasData) {
                  return const Center(
                      child: CircularProgressIndicator(color: Colors.teal));
                }

                if (_q.trim().isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'اكتب رقم هاتف السائق (4 أرقام على الأقل) أو اسمه أو رقم لوحته.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  );
                }

                final results = snap.data!.docs
                    .where((d) => _matches(d.data(), _q))
                    .take(20)
                    .toList();

                if (results.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'لا يوجد سائق مطابق. إن كنت تبحث برقم فاكتب 4 أرقام على الأقل.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  );
                }

                // ملخص المحفظة لعدد قليل من النتائج فقط (توفيراً للقراءات)
                final showWallet = results.length <= 3;

                return ListView(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  children: results.map((d) => _card(d, showWallet)).toList(),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
// نهاية الملف
