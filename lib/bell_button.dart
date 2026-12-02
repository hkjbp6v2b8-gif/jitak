import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:jitak/brand.dart';
import 'notifications_screen.dart';

// جرس الإشعارات بنقطة برتقالية عند وجود إشعار غير مقروء
class BellButton extends StatefulWidget {
  final String audience; // 'drivers' أو 'customers'
  final Color color;

  const BellButton({
    Key? key,
    required this.audience,
    this.color = Brand.blue,
  }) : super(key: key);

  @override
  State<BellButton> createState() => _BellButtonState();
}

class _BellButtonState extends State<BellButton> {
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _announcements =
      FirebaseFirestore.instance
          .collection('announcements')
          .where('audience', isEqualTo: widget.audience)
          .snapshots();

  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _me = () {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      return const Stream<DocumentSnapshot<Map<String, dynamic>>>.empty();
    }
    return FirebaseFirestore.instance.collection('users').doc(uid).snapshots();
  }();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _me,
      builder: (context, meSnap) {
        final seenRaw = meSnap.data?.data()?['notifSeenAt'];
        final Timestamp? seen = seenRaw is Timestamp ? seenRaw : null;

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _announcements,
          builder: (context, snap) {
            var unread = false;
            if (snap.hasData) {
              for (final doc in snap.data!.docs) {
                final t = doc.data()['createdAt'];
                if (t is Timestamp && (seen == null || t.compareTo(seen) > 0)) {
                  unread = true;
                  break;
                }
              }
            }

            return IconButton(
              tooltip: 'الإشعارات',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        NotificationsScreen(audience: widget.audience),
                  ),
                );
              },
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(Icons.notifications_none_rounded,
                      color: widget.color, size: 28),
                  if (unread)
                    Positioned(
                      top: 0,
                      right: 1,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: Brand.orange,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
// نهاية الملف
