import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'wallet_builder.dart';
import 'admin_stats_screen.dart';

// تبويب الإدارة: الإحصاءات + إعدادات العمولة (الفترة المجانية)
class AdminSettingsView extends StatefulWidget {
  const AdminSettingsView({Key? key}) : super(key: key);

  @override
  State<AdminSettingsView> createState() => _AdminSettingsViewState();
}

class _AdminSettingsViewState extends State<AdminSettingsView> {
  bool _saving = false;

  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _stream =
      FirebaseFirestore.instance
          .collection('settings')
          .doc('commission')
          .snapshots();

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String _date(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}/${two(d.month)}/${two(d.day)}';
  }

  Future<bool> _confirm(String title, String message) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
            child: const Text('تأكيد', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _save(DateTime? start) async {
    setState(() => _saving = true);
    try {
      await FirebaseFirestore.instance
          .collection('settings')
          .doc('commission')
          .set({
        'startAt': start == null ? null : Timestamp.fromDate(start),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _snack(start == null
          ? 'تم تفعيل الفترة المجانية.'
          : 'تم تحديد بدء العمولة.');
    } catch (_) {
      _snack('تعذر الحفظ. تأكد من نشر القواعد الجديدة.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _makeFree() async {
    final ok = await _confirm(
      'تفعيل الفترة المجانية',
      'لن تُحتسب أي عمولة على أي رحلة، وستختفي مستحقات السائقين. متابعة؟',
    );
    if (ok) await _save(null);
  }

  Future<void> _pickStart() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 730)),
      helpText: 'اختر تاريخ بدء العمولة',
    );
    if (picked == null) return;

    final start = DateTime(picked.year, picked.month, picked.day);
    final rate = (WalletConfig.commissionRate * 100).round();
    final ok = await _confirm(
      'بدء العمولة',
      'ستُحتسب عمولة $rate% على الرحلات المكتملة من تاريخ ${_date(start)} فصاعداً. الرحلات السابقة تبقى بلا عمولة. متابعة؟',
    );
    if (ok) await _save(start);
  }

  @override
  Widget build(BuildContext context) {
    final rate = (WalletConfig.commissionRate * 100).round();

    return Scaffold(
      appBar: AppBar(
        title: const Text('الإعدادات'),
        backgroundColor: Colors.teal,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'تسجيل الخروج',
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _stream,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(
              child: Text('تعذر تحميل الإعدادات. تأكد من نشر القواعد.',
                  style: TextStyle(color: Colors.grey)),
            );
          }
          if (!snap.hasData) {
            return const Center(
                child: CircularProgressIndicator(color: Colors.teal));
          }

          final raw = snap.data!.data()?['startAt'];
          final DateTime? start = raw is Timestamp ? raw.toDate() : null;
          final bool active = start != null && !DateTime.now().isBefore(start);
          final bool scheduled = start != null && !active;

          final Color color = active ? Colors.blueGrey : Colors.green;
          final String status;
          if (start == null) {
            status = 'الفترة المجانية فعّالة: لا عمولة على أي رحلة.';
          } else if (scheduled) {
            status =
                'الفترة المجانية فعّالة حالياً. ستبدأ العمولة ($rate%) في ${_date(start)}.';
          } else {
            status =
                'العمولة ($rate%) سارية على الرحلات المكتملة منذ ${_date(start)}.';
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                elevation: 3,
                color: Colors.teal.shade50,
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Colors.teal,
                    child: Icon(Icons.bar_chart, color: Colors.white),
                  ),
                  title: const Text('إحصاءات التطبيق',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle:
                      const Text('الرحلات والإيرادات وأفضل السائقين والمستخدمون'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (context) => const AdminStatsScreen()),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Card(
                elevation: 3,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('عمولة الشركة',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: color.withOpacity(0.1),
                          border: Border.all(color: color),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(
                                active
                                    ? Icons.percent
                                    : Icons.celebration,
                                color: color),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(status,
                                  style: TextStyle(
                                      color: color,
                                      fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      ElevatedButton.icon(
                        onPressed: _saving ? null : _pickStart,
                        icon: const Icon(Icons.event, color: Colors.white),
                        label: Text(
                            active || scheduled
                                ? 'تغيير تاريخ بدء العمولة'
                                : 'بدء العمولة من تاريخ...',
                            style: const TextStyle(color: Colors.white)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.teal,
                          minimumSize: const Size(double.infinity, 46),
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: (_saving || start == null) ? null : _makeFree,
                        icon: const Icon(Icons.celebration, color: Colors.green),
                        label: const Text('العودة إلى الفترة المجانية',
                            style: TextStyle(color: Colors.green)),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.green),
                          minimumSize: const Size(double.infinity, 46),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'تُحتسب العمولة ($rate%) فقط على الرحلات المكتملة بعد تاريخ البدء، ولا تُطبَّق على ما قبله. ويُوقف السائق تلقائياً في واجهته عند بلوغ دَينه ${WalletConfig.debtLimit.toStringAsFixed(0)} د.ل.',
                        style:
                            const TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    ],
                  ),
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
