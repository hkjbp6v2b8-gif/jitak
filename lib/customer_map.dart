import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:jitak/brand.dart';

// خريطة العميل بملء الشاشة: موقعه، والوجهة، والمسار
class CustomerMap extends StatefulWidget {
  final LatLng? destination;
  final List<LatLng> route;
  final ValueChanged<LatLng>? onTap;
  final ValueChanged<LatLng>? onLocated;

  // مسافات تُترك للشريط العلوي واللوحة السفلية عند ضبط الكاميرا
  final double topInset;
  final double bottomInset;

  // إشارة خارجية لزر "موقعي" (تزداد قيمتها عند الضغط)
  final Listenable? recenter;

  const CustomerMap({
    Key? key,
    this.destination,
    this.route = const [],
    this.onTap,
    this.onLocated,
    this.topInset = 100,
    this.bottomInset = 300,
    this.recenter,
  }) : super(key: key);

  @override
  State<CustomerMap> createState() => _CustomerMapState();
}

class _CustomerMapState extends State<CustomerMap> {
  // نقطة افتراضية قبل تحديد الموقع (طرابلس)
  static const LatLng _fallback = LatLng(32.8872, 13.1913);

  final MapController _controller = MapController();
  StreamSubscription<Position>? _sub;
  LatLng? _me;
  String? _error;
  bool _centered = false;

  @override
  void initState() {
    super.initState();
    widget.recenter?.addListener(_recenterNow);
    _start();
  }

  @override
  void didUpdateWidget(CustomerMap oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.recenter != widget.recenter) {
      oldWidget.recenter?.removeListener(_recenterNow);
      widget.recenter?.addListener(_recenterNow);
    }

    final dest = widget.destination;
    if (dest == null && oldWidget.destination != null) {
      // أُلغيت الوجهة: نعود لموقع العميل
      WidgetsBinding.instance.addPostFrameCallback((_) => _recenterNow());
    } else if (dest != null &&
        (dest != oldWidget.destination ||
            widget.route.length != oldWidget.route.length)) {
      // وجهة جديدة أو مسار جديد: نضبط الكاميرا ليشملهما
      WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
    }
  }

  @override
  void dispose() {
    widget.recenter?.removeListener(_recenterNow);
    _sub?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _setError(String text) {
    if (mounted) setState(() => _error = text);
  }

  Future<void> _start() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _setError('خدمة الموقع مغلقة في جهازك.');
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _setError('لم يتم السماح بالوصول إلى موقعك.');
        return;
      }

      await _sub?.cancel();
      _sub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10,
        ),
      ).listen(
        (pos) => _onPosition(LatLng(pos.latitude, pos.longitude)),
        onError: (_) => _setError('تعذر متابعة موقعك.'),
      );
    } catch (_) {
      _setError('تعذر تحديد موقعك. حاول مجدداً.');
    }
  }

  void _onPosition(LatLng position) {
    if (!mounted) return;
    setState(() {
      _me = position;
      _error = null;
    });
    widget.onLocated?.call(position);
    if (!_centered) {
      _centered = true;
      try {
        _controller.move(position, 15);
      } catch (_) {}
    }
  }

  // يضبط الكاميرا لتشمل موقعي والوجهة والمسار
  void _fit() {
    if (!mounted) return;
    final points = <LatLng>[
      if (_me != null) _me!,
      if (widget.destination != null) widget.destination!,
      ...widget.route,
    ];

    try {
      if (points.length < 2) {
        if (widget.destination != null) {
          _controller.move(widget.destination!, 15);
        }
        return;
      }
      _controller.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: EdgeInsets.fromLTRB(
              40, widget.topInset, 40, widget.bottomInset),
          maxZoom: 16,
        ),
      );
    } catch (_) {}
  }

  void _recenterNow() {
    final me = _me;
    if (me == null) {
      setState(() => _error = null);
      _start();
      return;
    }
    try {
      _controller.move(me, 15);
    } catch (_) {}
  }

  // موقعي: نقطة زرقاء بهالة شفافة
  Widget _meMarker() {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 90,
          height: 90,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Brand.blue.withOpacity(0.18),
          ),
        ),
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: Brand.blue,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3.5),
            boxShadow: const [
              BoxShadow(blurRadius: 8, color: Colors.black38)
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final markers = <Marker>[];

    final me = _me;
    if (me != null) {
      markers.add(Marker(point: me, width: 90, height: 90, child: _meMarker()));
    }

    final dest = widget.destination;
    if (dest != null) {
      markers.add(
        Marker(
          point: dest,
          width: 56,
          height: 56,
          alignment: Alignment.topCenter,
          child: const Icon(Icons.location_on,
              color: Color(0xFFE53935), size: 56),
        ),
      );
    }

    return Stack(
      children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: _fallback,
            initialZoom: 13,
            onTap: widget.onTap == null
                ? null
                : (tapPosition, point) => widget.onTap!(point),
          ),
          children: [
            TileLayer(
              urlTemplate: Brand.tileUrl,
              tileBuilder: Brand.softTile,
              userAgentPackageName: 'ly.jitak.app',
            ),
            if (widget.route.length >= 2)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: widget.route,
                    strokeWidth: 6,
                    color: Brand.blue,
                    borderStrokeWidth: 2,
                    borderColor: Colors.white,
                  ),
                ],
              ),
            MarkerLayer(markers: markers),
            RichAttributionWidget(
              attributions: [
                TextSourceAttribution('© OpenStreetMap contributors'),
              ],
            ),
          ],
        ),
        if (_error != null)
          Positioned(
            top: widget.topInset,
            left: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.orange.shade100,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(_error!, style: const TextStyle(fontSize: 12)),
                  ),
                  TextButton(
                    onPressed: _recenterNow,
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
// نهاية الملف
