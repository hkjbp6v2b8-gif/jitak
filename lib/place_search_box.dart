import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:jitak/brand.dart';
import 'geocoding_service.dart';

// خانة بحث عن مكان بالاسم، وتعرض النتائج ليختار منها
class PlaceSearchBox extends StatefulWidget {
  final LatLng? near;
  final ValueChanged<PlaceResult> onSelected;

  const PlaceSearchBox({Key? key, this.near, required this.onSelected})
      : super(key: key);

  @override
  State<PlaceSearchBox> createState() => _PlaceSearchBoxState();
}

class _PlaceSearchBoxState extends State<PlaceSearchBox> {
  final TextEditingController _controller = TextEditingController();
  bool _loading = false;
  List<PlaceResult>? _results;
  String? _message;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_loading) return;
    FocusScope.of(context).unfocus();

    final query = _controller.text.trim();
    if (query.length < 2) {
      setState(() {
        _results = null;
        _message = 'اكتب حرفين على الأقل للبحث.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _results = null;
      _message = null;
    });

    final found = await GeocodingService.search(query, near: widget.near);
    if (!mounted) return;

    setState(() {
      _loading = false;
      if (found == null) {
        _message = 'تعذر البحث الآن. جرّب لاحقاً أو اضغط على الخريطة.';
      } else if (found.isEmpty) {
        _message = 'لا توجد نتائج. جرّب اسماً آخر أو اضغط على الخريطة.';
      } else {
        _results = found;
      }
    });
  }

  void _select(PlaceResult place) {
    _controller.text = place.name;
    setState(() {
      _results = null;
      _message = null;
    });
    widget.onSelected(place);
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          decoration: InputDecoration(
            hintText: 'ابحث عن وجهتك (مثلاً: ميدان الشهداء)',
            hintStyle: const TextStyle(color: Colors.black38, fontSize: 14),
            filled: true,
            fillColor: const Color(0xFFF1F3F9),
            prefixIcon: const Icon(Icons.search, color: Brand.blue),
            suffixIcon: _loading
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Brand.blue),
                    ),
                  )
                : IconButton(
                    tooltip: 'بحث',
                    onPressed: _search,
                    icon: const Icon(Icons.arrow_forward_rounded,
                        color: Brand.blue),
                  ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: 8, right: 6, left: 6),
            child: Text(_message!,
                style: const TextStyle(color: Colors.orange, fontSize: 12)),
          ),
        if (results != null)
          Container(
            margin: const EdgeInsets.only(top: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Brand.blue.shade100),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x141546CC),
                    blurRadius: 14,
                    offset: Offset(0, 5)),
              ],
            ),
            child: Column(
              children: [
                for (var i = 0; i < results.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    leading: CircleAvatar(
                      radius: 18,
                      backgroundColor: Brand.blue.shade50,
                      child: const Icon(Icons.place_outlined,
                          color: Brand.blue, size: 20),
                    ),
                    title: Text(results[i].name,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, color: Brand.navy)),
                    subtitle: Text(results[i].address,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12)),
                    onTap: () => _select(results[i]),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
// نهاية الملف
