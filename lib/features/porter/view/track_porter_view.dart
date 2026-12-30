import 'dart:async';
import 'dart:math' as math;

import 'package:cooli/features/dashboard/model/dashboard_model.dart';
import 'package:cooli/features/dashboard/view/main_navigation_view.dart';
import 'package:cooli/features/dashboard/view/service_sub_categories_view.dart';
import 'package:cooli/features/dashboard/view_model/dashboard_view_model.dart';
import 'package:cooli/features/porter/view_model/porter_view_model.dart';
import 'package:cooli/features/ride/service/ride_location_service.dart';
import 'package:cooli/helpers/url_helpers.dart';
import 'package:cooli/utils/cooli_theme.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

class TrackPorterView extends StatefulWidget {
  static const String routeName = '/track-porter';

  final Map<String, dynamic>? booking;
  final String? bookingId;

  const TrackPorterView({super.key, this.booking, this.bookingId});

  @override
  State<TrackPorterView> createState() => _TrackPorterViewState();
}

class _TrackPorterViewState extends State<TrackPorterView> {
  static const LatLng _fallbackCenter = LatLng(9.9312, 76.2673);
  static const Set<String> _terminalStatuses = {
    'delivered',
    'cancelled',
    'canceled',
    'completed',
    'failed',
    'rejected',
    'expired',
  };

  final RideLocationService _locationService = RideLocationService();

  bool _didInit = false;
  bool _hasShownDeliveredAlert = false;
  bool _hasShownCancelledAlert = false;
  String? _activeBookingId;
  Timer? _pollTimer;
  GoogleMapController? _mapController;
  String? _lastCameraSignature;
  String? _lastRouteSignature;
  List<LatLng> _tripRoutePoints = [];
  List<LatLng> _driverRoutePoints = [];
  bool _isLoadingRoute = false;

  @override
  void dispose() {
    _pollTimer?.cancel();
    _mapController?.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInit) {
      _didInit = true;
      final routeArgs = ModalRoute.of(context)?.settings.arguments;
      Map<String, dynamic>? initialMap;
      if (widget.booking != null) {
        initialMap = widget.booking;
      } else if (routeArgs is Map<String, dynamic>) {
        initialMap = routeArgs;
      }

      final bId = widget.bookingId ??
          initialMap?['id']?.toString() ??
          (routeArgs is String || routeArgs is int
              ? routeArgs.toString()
              : null);
      _activeBookingId =
          (bId != null && bId.isNotEmpty && bId != '--') ? bId : null;

      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final vm = context.read<PorterViewModel>();
        if (_activeBookingId != null) {
          final latest = await vm.fetchBookingDetails(
            _activeBookingId!,
            initialData: initialMap,
          );
          if (!mounted) return;
          final status =
              (latest?['status'] ?? '').toString().toLowerCase().trim();
          if (status == 'delivered') {
            await _showDeliveredAlertAndGoHome(latest);
          } else if (status == 'cancelled' || status == 'canceled') {
            await _showCancelledAlertAndGoHome();
          } else if (!_terminalStatuses.contains(status)) {
            _startPolling();
          }
        } else if (initialMap != null) {
          vm.setActiveBooking(initialMap);
          final status =
              (initialMap['status'] ?? '').toString().toLowerCase().trim();
          if (status == 'delivered') {
            await _showDeliveredAlertAndGoHome(initialMap);
          } else if (status == 'cancelled' || status == 'canceled') {
            await _showCancelledAlertAndGoHome();
          }
        }
      });
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    if (_activeBookingId == null) return;
    _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) async {
      if (!mounted || _activeBookingId == null) return;
      final vm = context.read<PorterViewModel>();
      final latest = await vm.fetchBookingDetails(_activeBookingId!);
      if (!mounted) return;
      final status = (latest?['status'] ?? '').toString().toLowerCase().trim();
      if (status == 'delivered') {
        _pollTimer?.cancel();
        await _showDeliveredAlertAndGoHome(latest);
      } else if (status == 'cancelled' || status == 'canceled') {
        _pollTimer?.cancel();
        await _showCancelledAlertAndGoHome();
      } else if (_terminalStatuses.contains(status)) {
        _pollTimer?.cancel();
      }
    });
  }

  Future<void> _showDeliveredAlertAndGoHome(
    Map<String, dynamic>? bookingData,
  ) async {
    if (!mounted || _hasShownDeliveredAlert) return;
    _hasShownDeliveredAlert = true;
    _pollTimer?.cancel();

    final rawFare =
        bookingData?['final_fare'] ?? bookingData?['estimated_fare'];
    final fareNum =
        rawFare != null ? double.tryParse(rawFare.toString()) : null;
    final message = (fareNum != null && fareNum > 0)
        ? 'Your consignment has been delivered successfully. Fare: ₹${fareNum.toStringAsFixed(0)}.'
        : 'Your consignment has been delivered successfully.';

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(
              Icons.check_circle_rounded,
              color: Color(0xFF10B981),
              size: 26,
            ),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Consignment Delivered',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: const TextStyle(
            fontSize: 14,
            color: Color(0xFF475569),
            height: 1.4,
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            style: ElevatedButton.styleFrom(
              backgroundColor: CooliColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Go to Home',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(
      context,
      MainNavigationView.routeName,
      (route) => false,
    );
  }

  Future<void> _showCancelledAlertAndGoHome() async {
    if (!mounted || _hasShownCancelledAlert) return;
    _hasShownCancelledAlert = true;
    _pollTimer?.cancel();

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(
              Icons.cancel_rounded,
              color: Color(0xFFEF4444),
              size: 26,
            ),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Booking Cancelled',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
          ],
        ),
        content: const Text(
          'Your consignment booking has been cancelled. You will be redirected to the home screen.',
          style: TextStyle(
            fontSize: 14,
            color: Color(0xFF475569),
            height: 1.4,
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            style: ElevatedButton.styleFrom(
              backgroundColor: CooliColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Go to Home',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(
      context,
      MainNavigationView.routeName,
      (route) => false,
    );
  }

  String? _extractRouteStage(Map<String, dynamic> data) {
    final route = data['route'];
    if (route is Map) {
      final stage = route['stage']?.toString().trim();
      if (stage != null && stage.isNotEmpty && stage.toLowerCase() != 'null') {
        return stage;
      }
    }
    return null;
  }

  String _formatStageLabel(String stage) {
    final cleaned = stage.trim().replaceAll('_', ' ');
    if (cleaned.isEmpty) return '';
    return cleaned
        .split(RegExp(r'\s+'))
        .map((w) => w.isEmpty
            ? ''
            : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  String _statusLabel(String status) {
    switch (status.toLowerCase().trim()) {
      case 'pending':
        return 'Finding Driver';
      case 'assigned':
        return 'Driver Assigned';
      case 'pickup':
        return 'Pickup in Progress';
      case 'in_transit':
        return 'On the Way';
      case 'delivered':
        return 'Delivered';
      case 'cancelled':
      case 'canceled':
        return 'Cancelled';
      default:
        return 'Booking Confirmed';
    }
  }

  void _navigateToConsignmentHome(BuildContext context) {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }
    HomeServiceItem goodsService;
    try {
      final services = context.read<DashboardViewModel>().homeData.services;
      goodsService =
          services.where((s) => s.name.toLowerCase() == 'goods').firstOrNull ??
              initialHomeServices
                  .firstWhere((s) => s.name.toLowerCase() == 'goods');
    } catch (_) {
      goodsService = initialHomeServices
          .firstWhere((s) => s.name.toLowerCase() == 'goods');
    }
    navigator.pushNamedAndRemoveUntil(
      MainNavigationView.routeName,
      (route) => false,
    );
    navigator.push(
      MaterialPageRoute(
        builder: (_) => ServiceSubCategoriesView(service: goodsService),
      ),
    );
  }

  double? _parseCoord(List<dynamic> candidates) {
    for (final c in candidates) {
      if (c == null) continue;
      final parsed =
          c is num ? c.toDouble() : double.tryParse(c.toString().trim());
      if (parsed != null && !parsed.isNaN && parsed != 0) {
        return parsed;
      }
    }
    return null;
  }

  LatLng? _buildLatLng(
    List<dynamic> latCandidates,
    List<dynamic> lngCandidates,
  ) {
    final lat = _parseCoord(latCandidates);
    final lng = _parseCoord(lngCandidates);
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }

  bool _arePointsDistinct(LatLng a, LatLng b) {
    return (a.latitude - b.latitude).abs() >= 0.0001 ||
        (a.longitude - b.longitude).abs() >= 0.0001;
  }

  Future<List<LatLng>> _fetchSegmentRoute(LatLng start, LatLng end) async {
    try {
      final details = await _locationService.getRouteDetails(start, end);
      if (details != null && details.coordinates.length >= 2) {
        return details.coordinates;
      }
    } catch (_) {}
    return [start, end];
  }

  Future<void> _fetchRoutesIfNeeded({
    required LatLng? driverPos,
    required LatLng? pickupPos,
    required LatLng? dropPos,
    required String statusLower,
  }) async {
    final driverTarget = statusLower == 'in_transit' ? dropPos : pickupPos;
    final shouldFetchTrip = pickupPos != null &&
        dropPos != null &&
        _arePointsDistinct(pickupPos, dropPos);
    final isActive = !_terminalStatuses.contains(statusLower);
    final shouldFetchDriver = isActive &&
        driverPos != null &&
        driverTarget != null &&
        _arePointsDistinct(driverPos, driverTarget);

    final signature = [
      statusLower,
      driverPos?.latitude,
      driverPos?.longitude,
      pickupPos?.latitude,
      pickupPos?.longitude,
      dropPos?.latitude,
      dropPos?.longitude,
    ].join(',');

    if (_lastRouteSignature == signature) return;
    _lastRouteSignature = signature;

    if (!shouldFetchTrip && !shouldFetchDriver) {
      if (_tripRoutePoints.isNotEmpty ||
          _driverRoutePoints.isNotEmpty ||
          _isLoadingRoute) {
        if (mounted) {
          setState(() {
            _tripRoutePoints = [];
            _driverRoutePoints = [];
            _isLoadingRoute = false;
          });
        }
      }
      return;
    }

    if (mounted) {
      setState(() => _isLoadingRoute = true);
    }

    final tripFuture = shouldFetchTrip
        ? _fetchSegmentRoute(pickupPos, dropPos)
        : Future.value(<LatLng>[]);
    final driverFuture = shouldFetchDriver
        ? _fetchSegmentRoute(driverPos, driverTarget)
        : Future.value(<LatLng>[]);

    final results = await Future.wait([tripFuture, driverFuture]);
    if (!mounted || _lastRouteSignature != signature) return;

    setState(() {
      _tripRoutePoints = results[0];
      _driverRoutePoints = results[1];
      _isLoadingRoute = false;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fitMapToPoints(
        driverPos: driverPos,
        pickupPos: pickupPos,
        dropPos: dropPos,
      );
    });
  }

  void _fitMapToPoints({
    LatLng? driverPos,
    LatLng? pickupPos,
    LatLng? dropPos,
  }) {
    if (_mapController == null || !mounted) return;
    final points = <LatLng>[
      if (driverPos != null) driverPos,
      if (pickupPos != null) pickupPos,
      if (dropPos != null) dropPos,
      ..._tripRoutePoints,
      ..._driverRoutePoints,
    ];
    if (points.isEmpty) return;

    try {
      if (points.length == 1) {
        _mapController!.animateCamera(
          CameraUpdate.newLatLngZoom(points.first, 15.0),
        );
        return;
      }

      double south = points.first.latitude;
      double north = points.first.latitude;
      double west = points.first.longitude;
      double east = points.first.longitude;

      for (final p in points.skip(1)) {
        south = math.min(south, p.latitude);
        north = math.max(north, p.latitude);
        west = math.min(west, p.longitude);
        east = math.max(east, p.longitude);
      }

      if ((north - south).abs() < 0.0001 && (east - west).abs() < 0.0001) {
        _mapController!.animateCamera(
          CameraUpdate.newLatLngZoom(points.first, 15.0),
        );
        return;
      }

      final bounds = LatLngBounds(
        southwest: LatLng(south, west),
        northeast: LatLng(north, east),
      );
      _mapController!.animateCamera(
        CameraUpdate.newLatLngBounds(bounds, 72),
      );
    } catch (_) {}
  }

  void _recenterOnDriver(
    LatLng? driverPos,
    LatLng? pickupPos,
    LatLng? dropPos,
  ) {
    if (_mapController == null || !mounted) return;
    if (driverPos != null) {
      try {
        _mapController!.animateCamera(
          CameraUpdate.newLatLngZoom(driverPos, 15.5),
        );
      } catch (_) {}
      return;
    }
    _fitMapToPoints(
      driverPos: driverPos,
      pickupPos: pickupPos,
      dropPos: dropPos,
    );
  }

  Future<void> _callDriver(String phoneNumber) async {
    final sanitized = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), '');
    if (sanitized.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: sanitized);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open phone dialer'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open phone dialer'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _confirmAndCancelBooking(
    BuildContext context,
    PorterViewModel vm,
    String bookingId,
  ) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _CancelReasonDialog(),
    );

    if (reason == null || reason.trim().isEmpty || !mounted) return;

    _pollTimer?.cancel();
    final result = await vm.cancelBooking(bookingId, reason: reason.trim());
    if (!mounted) return;

    ScaffoldMessenger.of(this.context).hideCurrentSnackBar();
    ScaffoldMessenger.of(this.context).showSnackBar(
      SnackBar(
        content: Text(result.message),
        backgroundColor:
            result.success ? const Color(0xFF10B981) : const Color(0xFFEF4444),
        behavior: SnackBarBehavior.fixed,
      ),
    );

    if (result.success) {
      _hasShownCancelledAlert = true;
      Navigator.pushNamedAndRemoveUntil(
        this.context,
        MainNavigationView.routeName,
        (route) => false,
      );
    } else {
      _startPolling();
    }
  }

  String? _firstNonEmpty(List<dynamic> candidates) {
    for (final c in candidates) {
      final s = c?.toString().trim();
      if (s != null && s.isNotEmpty && s.toLowerCase() != 'null') {
        return s;
      }
    }
    return null;
  }

  String? _resolvePhotoUrl(List<dynamic> candidates) {
    final raw = _firstNonEmpty(candidates);
    if (raw == null) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return raw;
    }
    final baseUri = Uri.parse(UrlHelpers.baseURL);
    final origin =
        '${baseUri.scheme}://${baseUri.host}${baseUri.hasPort ? ':${baseUri.port}' : ''}';
    return raw.startsWith('/') ? '$origin$raw' : '$origin/$raw';
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<PorterViewModel>(
      builder: (context, vm, _) {
        final bookingData = vm.activeBooking ?? widget.booking ?? {};
        final isLoading = vm.isLoadingBookingDetails;
        final isCancelling = vm.isCancellingBooking;

        final bookingId =
            bookingData['id']?.toString() ?? widget.bookingId ?? '--';
        final status = (bookingData['status'] ?? 'pending').toString();
        final statusLower = status.toLowerCase().trim();
        final routeStage = _extractRouteStage(bookingData);
        final isTerminal = _terminalStatuses.contains(statusLower);
        final displayStatusLabel = (!isTerminal && routeStage != null)
            ? _formatStageLabel(routeStage)
            : _statusLabel(status);
        final canCancel = bookingId != '--' && !isTerminal;

        final pickupAddress = bookingData['pickup_address']?.toString() ?? '--';
        final deliveryAddress =
            bookingData['delivery_address']?.toString() ?? '--';
        final distanceKm = bookingData['distance_km']?.toString();

        final vehicleType = bookingData['vehicle_name']?.toString() ??
            bookingData['vehicle_type_name']?.toString() ??
            (bookingData['vehicle_type'] != null
                ? vm.getVehicleName(bookingData['vehicle_type'])
                : 'Consignment');

        final rawFare =
            bookingData['final_fare'] ?? bookingData['estimated_fare'];
        double? fareNum;
        if (rawFare != null) {
          fareNum = double.tryParse(rawFare.toString());
        }
        if (fareNum == null || fareNum <= 0) {
          final distRaw = bookingData['distance_km'];
          final dist = distRaw is num
              ? distRaw.toDouble()
              : (double.tryParse(distRaw?.toString() ?? '') ?? 0.0);
          final vMatch = vm.vehicles
              .where((v) => v.id == bookingData['vehicle_type']?.toString())
              .firstOrNull;
          fareNum =
              (vMatch?.basePrice ?? 0.0) + (dist * (vMatch?.perKmRate ?? 0.0));
        }
        final fareStr = fareNum > 0 ? '₹${fareNum.toStringAsFixed(0)}' : '--';

        final driverMap = bookingData['driver'] is Map
            ? Map<String, dynamic>.from(bookingData['driver'] as Map)
            : (bookingData['driver_details'] is Map
                ? Map<String, dynamic>.from(
                    bookingData['driver_details'] as Map)
                : (bookingData['assigned_driver'] is Map
                    ? Map<String, dynamic>.from(
                        bookingData['assigned_driver'] as Map)
                    : null));
        final vehicleMap = bookingData['vehicle'] is Map
            ? Map<String, dynamic>.from(bookingData['vehicle'] as Map)
            : null;

        final driverName = _firstNonEmpty([
          bookingData['driver_name'],
          bookingData['driverName'],
          bookingData['assigned_driver_name'],
          bookingData['porter_name'],
          driverMap?['driver_name'],
          driverMap?['full_name'],
          driverMap?['name'],
          driverMap?['username'],
        ]);
        final driverPhone = _firstNonEmpty([
          bookingData['driver_mobile_number'],
          bookingData['driver_mobile'],
          bookingData['driver_phone'],
          driverMap?['mobile'],
          driverMap?['phone'],
          driverMap?['phone_number'],
          driverMap?['driver_mobile_number'],
        ]);
        final driverPhoto = _resolvePhotoUrl([
          bookingData['driver_photo'],
          bookingData['driver_profile_photo'],
          bookingData['driver_profile_pic'],
          bookingData['driver_image'],
          bookingData['driver_avatar'],
          bookingData['porter_photo'],
          driverMap?['profile_photo'],
          driverMap?['profile_pic'],
          driverMap?['photo'],
          driverMap?['driver_photo'],
          driverMap?['image'],
          driverMap?['avatar'],
        ]);
        final vehicleNumber = _firstNonEmpty([
          bookingData['vehicle_number'],
          bookingData['vehicleNumber'],
          bookingData['vehicle_no'],
          bookingData['truck_number'],
          bookingData['registration_number'],
          driverMap?['vehicle_number'],
          driverMap?['vehicle_no'],
          driverMap?['truck_number'],
          driverMap?['registration_number'],
          vehicleMap?['vehicle_number'],
          vehicleMap?['registration_number'],
          vehicleMap?['number'],
        ]);

        final driverPos = _buildLatLng(
          [
            bookingData['driver_lat'],
            bookingData['driver_latitude'],
            driverMap?['latitude'],
            driverMap?['lat'],
          ],
          [
            bookingData['driver_lng'],
            bookingData['driver_longitude'],
            driverMap?['longitude'],
            driverMap?['lng'],
          ],
        );
        final pickupPos = _buildLatLng(
              [bookingData['pickup_lat'], bookingData['pickup_latitude']],
              [bookingData['pickup_lng'], bookingData['pickup_longitude']],
            ) ??
            (vm.pickupLat != null && vm.pickupLng != null
                ? LatLng(vm.pickupLat!, vm.pickupLng!)
                : null);
        final dropPos = _buildLatLng(
              [bookingData['drop_lat'], bookingData['drop_latitude']],
              [bookingData['drop_lng'], bookingData['drop_longitude']],
            ) ??
            (vm.dropLat != null && vm.dropLng != null
                ? LatLng(vm.dropLat!, vm.dropLng!)
                : null);

        final routeSignature = [
          statusLower,
          driverPos?.latitude,
          driverPos?.longitude,
          pickupPos?.latitude,
          pickupPos?.longitude,
          dropPos?.latitude,
          dropPos?.longitude,
        ].join(',');
        if (_lastRouteSignature != routeSignature) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _fetchRoutesIfNeeded(
              driverPos: driverPos,
              pickupPos: pickupPos,
              dropPos: dropPos,
              statusLower: statusLower,
            );
          });
        }

        final cameraSignature = [
          driverPos?.latitude,
          driverPos?.longitude,
          pickupPos?.latitude,
          pickupPos?.longitude,
          dropPos?.latitude,
          dropPos?.longitude,
        ].join(',');
        if (_mapController != null && _lastCameraSignature != cameraSignature) {
          _lastCameraSignature = cameraSignature;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _fitMapToPoints(
              driverPos: driverPos,
              pickupPos: pickupPos,
              dropPos: dropPos,
            );
          });
        }

        final markers = <Marker>{
          if (pickupPos != null)
            Marker(
              markerId: const MarkerId('pickup_pin'),
              position: pickupPos,
              icon: BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueGreen,
              ),
              infoWindow: const InfoWindow(title: 'Pickup Location'),
            ),
          if (dropPos != null)
            Marker(
              markerId: const MarkerId('drop_pin'),
              position: dropPos,
              icon: BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueRed,
              ),
              infoWindow: const InfoWindow(title: 'Drop Location'),
            ),
          if (driverPos != null)
            Marker(
              markerId: const MarkerId('driver_pin'),
              position: driverPos,
              icon: BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueAzure,
              ),
              infoWindow: InfoWindow(
                title: driverName ?? 'Driver',
                snippet: vehicleNumber != null
                    ? 'Vehicle: $vehicleNumber'
                    : 'Live driver location',
              ),
            ),
        };

        final polylines = <Polyline>{
          if (_tripRoutePoints.length >= 2)
            Polyline(
              polylineId: const PolylineId('porter_trip_route'),
              points: _tripRoutePoints,
              color: CooliColors.primary,
              width: 4,
              geodesic: false,
              jointType: JointType.round,
              startCap: Cap.roundCap,
              endCap: Cap.roundCap,
            ),
          if (_driverRoutePoints.length >= 2)
            Polyline(
              polylineId: const PolylineId('porter_driver_route'),
              points: _driverRoutePoints,
              color: const Color(0xFF0EA5E9),
              width: 4,
              geodesic: false,
              jointType: JointType.round,
              startCap: Cap.roundCap,
              endCap: Cap.roundCap,
              patterns: [PatternItem.dash(16), PatternItem.gap(10)],
            ),
        };

        final initialTarget =
            driverPos ?? pickupPos ?? dropPos ?? _fallbackCenter;

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _navigateToConsignmentHome(context);
          },
          child: Scaffold(
            backgroundColor: Colors.white,
            body: Column(
              children: [
                // 1. Live Map Area
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: GoogleMap(
                          initialCameraPosition: CameraPosition(
                            target: initialTarget,
                            zoom: 14.0,
                          ),
                          onMapCreated: (controller) {
                            _mapController = controller;
                            _lastCameraSignature = cameraSignature;
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              _fitMapToPoints(
                                driverPos: driverPos,
                                pickupPos: pickupPos,
                                dropPos: dropPos,
                              );
                            });
                          },
                          markers: markers,
                          polylines: polylines,
                          myLocationEnabled: false,
                          myLocationButtonEnabled: false,
                          zoomControlsEnabled: false,
                          compassEnabled: true,
                          mapToolbarEnabled: false,
                        ),
                      ),

                      // Floating Top Header
                      SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                          child: Row(
                            children: [
                              _buildCircleIconButton(
                                icon: Icons.arrow_back_ios_new_rounded,
                                onTap: () =>
                                    _navigateToConsignmentHome(context),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(24),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.10),
                                        blurRadius: 12,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Container(
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: driverPos != null
                                              ? const Color(0xFF10B981)
                                              : (statusLower == 'cancelled' ||
                                                      statusLower == 'canceled'
                                                  ? const Color(0xFFEF4444)
                                                  : const Color(0xFFF59E0B)),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          '$displayStatusLabel • #$bookingId',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF0F172A),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              _buildCircleIconButton(
                                icon: Icons.refresh_rounded,
                                isLoading: isLoading,
                                onTap: () async {
                                  if (bookingId == '--') return;
                                  final latest =
                                      await vm.fetchBookingDetails(bookingId);
                                  if (!mounted) return;
                                  final st = (latest?['status'] ?? '')
                                      .toString()
                                      .toLowerCase()
                                      .trim();
                                  if (st == 'delivered') {
                                    await _showDeliveredAlertAndGoHome(latest);
                                  } else if (st == 'cancelled' ||
                                      st == 'canceled') {
                                    await _showCancelledAlertAndGoHome();
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      ),

                      if (_isLoadingRoute)
                        Positioned(
                          top: MediaQuery.of(context).padding.top + 66,
                          left: 16,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.1),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      CooliColors.primary,
                                    ),
                                  ),
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Loading route...',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: CooliColors.textDark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                      // Map Legend Pill
                      Positioned(
                        left: 16,
                        bottom: 14,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.95),
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.1),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Wrap(
                            spacing: 10,
                            children: [
                              if (driverPos != null)
                                _buildLegendDot(
                                    const Color(0xFF0EA5E9), 'Driver'),
                              if (pickupPos != null)
                                _buildLegendDot(
                                    const Color(0xFF10B981), 'Pickup'),
                              if (dropPos != null)
                                _buildLegendDot(
                                    const Color(0xFFEF4444), 'Drop'),
                              if (driverPos == null)
                                _buildLegendDot(
                                  const Color(0xFFF59E0B),
                                  'Waiting for driver location',
                                ),
                            ],
                          ),
                        ),
                      ),

                      // Recenter FAB
                      Positioned(
                        right: 16,
                        bottom: 14,
                        child: _buildCircleIconButton(
                          icon: Icons.my_location_rounded,
                          iconColor: CooliColors.primary,
                          onTap: () => _recenterOnDriver(
                            driverPos,
                            pickupPos,
                            dropPos,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // 2. Bottom Floating Details Card
                Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(28),
                      topRight: Radius.circular(28),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black12,
                        blurRadius: 20,
                        offset: Offset(0, -4),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Drag handle
                        Container(
                          width: 38,
                          height: 4,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE2E8F0),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Driver Row
                        Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEEF2FF),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(0xFFE2E8F0),
                                  width: 1.5,
                                ),
                              ),
                              child: driverPhoto != null
                                  ? ClipOval(
                                      child: Image.network(
                                        driverPhoto,
                                        width: 48,
                                        height: 48,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Icon(
                                          Icons.local_shipping_rounded,
                                          color: CooliColors.primary,
                                          size: 24,
                                        ),
                                      ),
                                    )
                                  : const Icon(
                                      Icons.local_shipping_rounded,
                                      color: CooliColors.primary,
                                      size: 24,
                                    ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          driverName ?? 'Assigning Driver...',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF0F172A),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: statusLower == 'cancelled' ||
                                                  statusLower == 'canceled'
                                              ? const Color(0xFFFEF2F2)
                                              : const Color(0xFFECFDF5),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                            color: statusLower == 'cancelled' ||
                                                    statusLower == 'canceled'
                                                ? const Color(0xFFFECACA)
                                                : const Color(0xFFA7F3D0),
                                          ),
                                        ),
                                        child: Text(
                                          displayStatusLabel,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: statusLower == 'cancelled' ||
                                                    statusLower == 'canceled'
                                                ? const Color(0xFFDC2626)
                                                : const Color(0xFF047857),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    [
                                      vehicleType,
                                      if (vehicleNumber != null) vehicleNumber,
                                    ].join('  •  '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: Color(0xFF64748B),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (driverPhone != null) ...[
                              const SizedBox(width: 8),
                              Material(
                                color: const Color(0xFFECFDF5),
                                shape: const CircleBorder(),
                                child: InkWell(
                                  onTap: () => _callDriver(driverPhone),
                                  customBorder: const CircleBorder(),
                                  child: const Padding(
                                    padding: EdgeInsets.all(10),
                                    child: Icon(
                                      Icons.call_rounded,
                                      color: Color(0xFF059669),
                                      size: 20,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),

                        const SizedBox(height: 12),

                        // Distance & Fare Summary
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF2FF),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (distanceKm != null &&
                                  distanceKm.isNotEmpty &&
                                  distanceKm != 'null') ...[
                                Text(
                                  'Distance: $distanceKm km',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF1E1B4B),
                                  ),
                                ),
                                const Text(
                                  '   •   ',
                                  style: TextStyle(color: Color(0xFF94A3B8)),
                                ),
                              ],
                              Text(
                                'Fare: $fareStr',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF059669),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 12),

                        // Compact Pickup -> Drop Summary
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.circle,
                                    size: 9,
                                    color: Color(0xFF10B981),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      pickupAddress,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.location_on_rounded,
                                    size: 13,
                                    color: Color(0xFFEF4444),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      deliveryAddress,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        if (canCancel) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            height: 46,
                            child: OutlinedButton.icon(
                              onPressed: isCancelling
                                  ? null
                                  : () => _confirmAndCancelBooking(
                                        context,
                                        vm,
                                        bookingId,
                                      ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFFEF4444),
                                side: const BorderSide(
                                  color: Color(0xFFFECACA),
                                  width: 1.4,
                                ),
                                backgroundColor: const Color(0xFFFEF2F2),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: isCancelling
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Color(0xFFEF4444),
                                      ),
                                    )
                                  : const Icon(Icons.close_rounded, size: 18),
                              label: Text(
                                isCancelling
                                    ? 'Cancelling...'
                                    : 'Cancel Booking',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCircleIconButton({
    required IconData icon,
    required VoidCallback onTap,
    Color iconColor = const Color(0xFF0F172A),
    bool isLoading = false,
  }) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 3,
      shadowColor: Colors.black.withValues(alpha: 0.14),
      child: InkWell(
        onTap: isLoading ? null : onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 42,
          height: 42,
          child: Center(
            child: isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: CooliColors.primary,
                    ),
                  )
                : Icon(icon, size: 20, color: iconColor),
          ),
        ),
      ),
    );
  }

  Widget _buildLegendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: CooliColors.textDark,
          ),
        ),
      ],
    );
  }
}

class _CancelReasonDialog extends StatefulWidget {
  const _CancelReasonDialog();

  @override
  State<_CancelReasonDialog> createState() => _CancelReasonDialogState();
}

class _CancelReasonDialogState extends State<_CancelReasonDialog> {
  final TextEditingController _reasonCtrl = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _reasonCtrl.text.trim();
    if (text.isEmpty) {
      setState(() => _errorText = 'Please enter a reason for cancellation.');
      return;
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text(
        'Cancel Booking?',
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: Color(0xFF0F172A),
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Please enter a reason for cancelling this consignment booking.',
            style: TextStyle(
              fontSize: 13.5,
              color: Color(0xFF475569),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reasonCtrl,
            maxLines: 3,
            minLines: 2,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) {
              if (_errorText != null) {
                setState(() => _errorText = null);
              }
            },
            decoration: InputDecoration(
              hintText: 'Enter cancellation reason...',
              errorText: _errorText,
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding: const EdgeInsets.all(12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: Color(0xFFEF4444),
                  width: 1.4,
                ),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            'Keep Booking',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        ElevatedButton(
          onPressed: _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFEF4444),
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text(
            'Cancel Booking',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}
