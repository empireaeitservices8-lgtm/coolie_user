import 'dart:math' as math;

import 'package:cooli/features/dashboard/model/dashboard_model.dart';
import 'package:cooli/features/dashboard/view/main_navigation_view.dart';
import 'package:cooli/features/dashboard/view/service_sub_categories_view.dart';
import 'package:cooli/features/dashboard/view_model/dashboard_view_model.dart';
import 'package:cooli/features/porter/view/my_porter_bookings_view.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import 'package:cooli/features/porter/view_model/porter_view_model.dart';
import 'package:cooli/features/ride/service/ride_location_service.dart';
import 'package:cooli/utils/cooli_theme.dart';

class TrackPorterView extends StatefulWidget {
  static const String routeName = '/track-porter';

  final Map<String, dynamic>? booking;
  final String? bookingId;

  const TrackPorterView({super.key, this.booking, this.bookingId});

  @override
  State<TrackPorterView> createState() => _TrackPorterViewState();
}

class _TrackPorterViewState extends State<TrackPorterView> {
  bool _didInit = false;
  final RideLocationService _locationService = RideLocationService();
  GoogleMapController? _mapController;
  String? _lastCameraSignature;
  String? _lastRouteSignature;
  List<LatLng> _tripRoutePoints = [];
  List<LatLng> _driverRoutePoints = [];
  bool _isLoadingRoute = false;

  @override
  void dispose() {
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

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final vm = context.read<PorterViewModel>();
        if (bId != null && bId.isNotEmpty && bId != '--') {
          vm.fetchBookingDetails(bId, initialData: initialMap);
        } else if (initialMap != null) {
          vm.setActiveBooking(initialMap);
        }
      });
    }
  }

  String _formatDateTime(String? raw) {
    if (raw == null || raw.isEmpty) return '--';
    try {
      final dt = DateTime.parse(raw).toLocal();
      const months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec'
      ];
      final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
      final minute = dt.minute.toString().padLeft(2, '0');
      final period = dt.hour >= 12 ? 'PM' : 'AM';
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $hour:$minute $period';
    } catch (_) {
      return raw;
    }
  }

  String _statusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return 'Booking Confirmed 🎉';
      case 'assigned':
        return 'Porter Assigned';
      case 'pickup':
        return 'Pickup in Progress';
      case 'in_transit':
        return 'On the Way';
      case 'delivered':
        return 'Delivered ✅';
      case 'cancelled':
        return 'Booking Cancelled';
      default:
        return 'Booking Confirmed 🎉';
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
      goodsService = services
              .where((s) => s.name.toLowerCase() == 'goods')
              .firstOrNull ??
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

  void _navigateToMyBookings(BuildContext context) {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }
    navigator.pushNamedAndRemoveUntil(
      MainNavigationView.routeName,
      (route) => false,
    );
    navigator.pushNamed(MyPorterBookingsView.routeName);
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
      List<dynamic> latCandidates, List<dynamic> lngCandidates) {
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
    final isActive = statusLower != 'delivered' && statusLower != 'cancelled';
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
        CameraUpdate.newLatLngBounds(bounds, 52),
      );
    } catch (_) {}
  }

  void _recenterOnDriver(
      LatLng? driverPos, LatLng? pickupPos, LatLng? dropPos) {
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

  Widget _buildDriverMapCard({
    required LatLng? driverPos,
    required LatLng? pickupPos,
    required LatLng? dropPos,
    required String? driverName,
    required String? vehicleNumber,
    required String statusLower,
  }) {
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

    final markers = <Marker>{};
    if (pickupPos != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('pickup_pin'),
          position: pickupPos,
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueGreen,
          ),
          infoWindow: const InfoWindow(title: 'Pickup Location'),
        ),
      );
    }
    if (dropPos != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('drop_pin'),
          position: dropPos,
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueRed,
          ),
          infoWindow: const InfoWindow(title: 'Drop Location'),
        ),
      );
    }
    if (driverPos != null) {
      final snippet = vehicleNumber != null
          ? 'Vehicle: $vehicleNumber'
          : 'Live driver location';
      markers.add(
        Marker(
          markerId: const MarkerId('driver_pin'),
          position: driverPos,
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueAzure,
          ),
          infoWindow: InfoWindow(
            title: driverName ?? 'Driver',
            snippet: snippet,
          ),
        ),
      );
    }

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

    final initialTarget = driverPos ?? pickupPos ?? dropPos!;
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

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: CooliShadows.card,
        border: Border.all(color: CooliColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF2FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.location_on_rounded,
                    color: CooliColors.primary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Driver Location',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: CooliColors.textDark,
                          letterSpacing: -0.2,
                        ),
                      ),
                      if (driverPos != null &&
                          (driverName != null || vehicleNumber != null))
                        Text(
                          [
                            if (driverName != null) driverName,
                            if (vehicleNumber != null) vehicleNumber,
                          ].join(' · '),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: CooliColors.textMuted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        )
                      else if (driverPos == null)
                        const Text(
                          'Waiting for driver location',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: CooliColors.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                if (driverPos != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.circle,
                          size: 7,
                          color: Color(0xFF10B981),
                        ),
                        SizedBox(width: 4),
                        Text(
                          'LIVE',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF047857),
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 220,
                width: double.infinity,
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
                        gestureRecognizers: <Factory<
                            OneSequenceGestureRecognizer>>{
                          Factory<OneSequenceGestureRecognizer>(
                            () => EagerGestureRecognizer(),
                          ),
                        },
                        myLocationEnabled: false,
                        myLocationButtonEnabled: false,
                        zoomControlsEnabled: false,
                        compassEnabled: true,
                        mapToolbarEnabled: false,
                        scrollGesturesEnabled: true,
                        zoomGesturesEnabled: true,
                      ),
                    ),
                    if (_isLoadingRoute)
                      Positioned(
                        top: 10,
                        left: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.1),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 10,
                                height: 10,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.8,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    CooliColors.primary,
                                  ),
                                ),
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Loading route...',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: CooliColors.textDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: Material(
                        color: Colors.white,
                        elevation: 2,
                        borderRadius: BorderRadius.circular(10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => _recenterOnDriver(
                            driverPos,
                            pickupPos,
                            dropPos,
                          ),
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(
                              Icons.my_location_rounded,
                              size: 18,
                              color: CooliColors.primary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                if (driverPos != null)
                  _buildMapLegendItem(const Color(0xFF0EA5E9), 'Driver'),
                if (pickupPos != null)
                  _buildMapLegendItem(const Color(0xFF10B981), 'Pickup'),
                if (dropPos != null)
                  _buildMapLegendItem(const Color(0xFFEF4444), 'Drop'),
                if (_driverRoutePoints.length >= 2)
                  _buildMapLegendItem(
                    const Color(0xFF0EA5E9),
                    statusLower == 'in_transit'
                        ? 'Route to Drop'
                        : 'Route to Pickup',
                    isLine: true,
                  ),
                if (_tripRoutePoints.length >= 2)
                  _buildMapLegendItem(
                    CooliColors.primary,
                    'Trip Route',
                    isLine: true,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapLegendItem(
    Color color,
    String label, {
    bool isLine = false,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: isLine ? 14 : 8,
          height: isLine ? 3 : 8,
          decoration: BoxDecoration(
            color: color,
            shape: isLine ? BoxShape.rectangle : BoxShape.circle,
            borderRadius: isLine ? BorderRadius.circular(2) : null,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: CooliColors.textMuted,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<PorterViewModel>(
      builder: (context, vm, child) {
        final bookingData = vm.activeBooking ?? widget.booking ?? {};
        final isLoading = vm.isLoadingBookingDetails;
        final bookingId =
            bookingData['id']?.toString() ?? widget.bookingId ?? '--';
        final status = (bookingData['status'] ?? 'pending').toString();
        final pickupAddress = bookingData['pickup_address']?.toString() ?? '--';
        final deliveryAddress =
            bookingData['delivery_address']?.toString() ?? '--';
        final pickupContact =
            bookingData['pickup_contact_person']?.toString() ?? '--';
        final pickupPhone =
            bookingData['pickup_mobile_number']?.toString() ?? '--';
        final pickupInstructions =
            bookingData['pickup_instructions']?.toString();
        final receiverName = bookingData['receiver_name']?.toString() ?? '--';
        final receiverPhone =
            bookingData['receiver_mobile_number']?.toString() ?? '--';
        final deliveryInstructions =
            bookingData['delivery_instructions']?.toString();

        final vehicleType = bookingData['vehicle_name']?.toString() ??
            bookingData['vehicle_type_name']?.toString() ??
            (bookingData['vehicle_type'] != null
                ? vm.getVehicleName(bookingData['vehicle_type'])
                : '--');
        final goodsCategory = bookingData['goods_category']?.toString() ?? '--';
        final approxWeight = bookingData['approximate_weight']?.toString();
        final numberOfItems = bookingData['number_of_items']?.toString();
        final specialInstructions =
            bookingData['special_instructions']?.toString();
        final distanceKm = bookingData['distance_km']?.toString();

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
          final base = vMatch?.basePrice ?? 0.0;
          final perKm = vMatch?.perKmRate ?? 0.0;
          fareNum = base + (dist * perKm);
        }
        final fareStr = '₹${fareNum.toStringAsFixed(0)}';

        final scheduledTime =
            _formatDateTime(bookingData['scheduled_pickup_time']?.toString());
        final actualPickupTime =
            _formatDateTime(bookingData['actual_pickup_time']?.toString());
        final deliveryTime =
            _formatDateTime(bookingData['delivery_time']?.toString());
        final createdAt =
            _formatDateTime(bookingData['created_at']?.toString());
        final updatedAt =
            _formatDateTime(bookingData['updated_at']?.toString());

        final loadingReq = bookingData['loading_requirement'] == true;
        final unloadingReq = bookingData['unloading_requirement'] == true;

        String? firstNonEmpty(List<dynamic> candidates) {
          for (final c in candidates) {
            final s = c?.toString().trim();
            if (s != null && s.isNotEmpty && s.toLowerCase() != 'null') {
              return s;
            }
          }
          return null;
        }

        final deliveryOtp = firstNonEmpty([
          bookingData['delivery_pin'],
          bookingData['receiver_pin'],
          bookingData['deliveryPin'],
          bookingData['receiverPin'],
          bookingData['delivery_otp'],
          bookingData['deliveryOtp'],
          bookingData['pod_otp'],
          bookingData['POD_otp'],
          bookingData['otp_code'],
          bookingData['otp'],
        ]);
        final hasDeliveryOtp = deliveryOtp != null;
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

        final driverName = firstNonEmpty([
          bookingData['driver_name'],
          bookingData['driverName'],
          bookingData['assigned_driver_name'],
          bookingData['porter_name'],
          driverMap?['driver_name'],
          driverMap?['full_name'],
          driverMap?['name'],
          driverMap?['username'],
        ]);

        final vehicleNumber = firstNonEmpty([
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
          [
            bookingData['pickup_lat'],
            bookingData['pickup_latitude'],
          ],
          [
            bookingData['pickup_lng'],
            bookingData['pickup_longitude'],
          ],
        );
        final dropPos = _buildLatLng(
          [
            bookingData['drop_lat'],
            bookingData['drop_latitude'],
          ],
          [
            bookingData['drop_lng'],
            bookingData['drop_longitude'],
          ],
        );
        final hasMapCoords =
            driverPos != null || pickupPos != null || dropPos != null;

        final statusLower = status.toLowerCase();

        final steps = [
          {
            'title': 'Booking Confirmed',
            'subtitle': createdAt != '--' ? createdAt : 'Order placed',
            'done': true,
            'icon': Icons.check_circle_rounded,
          },
          {
            'title': 'Porter Assigned',
            'subtitle': status == 'assigned' ||
                    status == 'pickup' ||
                    status == 'in_transit' ||
                    status == 'delivered'
                ? 'Driver assigned to order'
                : 'Looking for nearby driver',
            'done': status == 'assigned' ||
                status == 'pickup' ||
                status == 'in_transit' ||
                status == 'delivered',
            'icon': Icons.person_rounded,
          },
          {
            'title': 'Pickup in Progress',
            'subtitle': actualPickupTime != '--'
                ? 'Picked up at $actualPickupTime'
                : (scheduledTime != '--'
                    ? 'Scheduled for $scheduledTime'
                    : 'En route to pickup point'),
            'done': status == 'pickup' ||
                status == 'in_transit' ||
                status == 'delivered',
            'icon': Icons.local_shipping_rounded,
          },
          {
            'title': 'Delivered',
            'subtitle': deliveryTime != '--'
                ? 'Delivered at $deliveryTime'
                : (status == 'delivered'
                    ? 'Completed'
                    : 'Expected destination arrival'),
            'done': status == 'delivered',
            'icon': Icons.where_to_vote_rounded,
          },
        ];

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              _navigateToConsignmentHome(context);
            }
          },
          child: Scaffold(
            backgroundColor: CooliColors.background,
            appBar: AppBar(
              leading: IconButton(
                  onPressed: () => _navigateToConsignmentHome(context),
                  icon: Icon(Icons.arrow_back_ios)),
              backgroundColor: Colors.white,
              elevation: 0,
              automaticallyImplyLeading: false,
              title: Column(
                children: [
                  const Text(
                    'Track Booking',
                    style: CooliTextStyles.pageTitle,
                  ),
                ],
              ),
              centerTitle: true,
              actions: [
                IconButton(
                  icon: isLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                                CooliColors.primary),
                          ),
                        )
                      : const Icon(Icons.refresh_rounded,
                          color: CooliColors.primary),
                  tooltip: 'Refresh Status',
                  onPressed: () {
                    if (bookingId != '--') {
                      context
                          .read<PorterViewModel>()
                          .fetchBookingDetails(bookingId);
                    }
                  },
                ),
              ],
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(1),
                child: Container(color: const Color(0xFFF1F5F9), height: 1),
              ),
            ),
            body: RefreshIndicator(
              color: CooliColors.primary,
              onRefresh: () async {
                if (bookingId != '--') {
                  await context
                      .read<PorterViewModel>()
                      .fetchBookingDetails(bookingId);
                }
              },
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Status Hero Banner
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                        ),
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color:
                                const Color(0xFF4F46E5).withValues(alpha: 0.25),
                            blurRadius: 14,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.local_shipping_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _statusLabel(status),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Booking #$bookingId · $fareStr',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.3)),
                            ),
                            child: Text(
                              status.toUpperCase(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // if (hasDeliveryOtp && statusLower != 'cancelled') ...[
                    //   const SizedBox(height: 12),
                    //   Container(
                    //     width: double.infinity,
                    //     padding: const EdgeInsets.symmetric(
                    //         horizontal: 16, vertical: 14),
                    //     decoration: BoxDecoration(
                    //       gradient: const LinearGradient(
                    //         colors: [Color(0xFF059669), Color(0xFF10B981)],
                    //         begin: Alignment.centerLeft,
                    //         end: Alignment.centerRight,
                    //       ),
                    //       borderRadius: BorderRadius.circular(18),
                    //       boxShadow: [
                    //         BoxShadow(
                    //           color:
                    //               const Color(0xFF059669).withValues(alpha: 0.25),
                    //           blurRadius: 14,
                    //           offset: const Offset(0, 4),
                    //         ),
                    //       ],
                    //     ),
                    //     child: Row(
                    //       children: [
                    //         Container(
                    //           padding: const EdgeInsets.all(10),
                    //           decoration: BoxDecoration(
                    //             color: Colors.white.withValues(alpha: 0.2),
                    //             borderRadius: BorderRadius.circular(12),
                    //           ),
                    //           child: const Icon(
                    //             Icons.verified_user_rounded,
                    //             color: Colors.white,
                    //             size: 22,
                    //           ),
                    //         ),
                    //         const SizedBox(width: 12),
                    //         Expanded(
                    //           child: Column(
                    //             crossAxisAlignment: CrossAxisAlignment.start,
                    //             children: [
                    //               const Text(
                    //                 'Delivery OTP',
                    //                 style: TextStyle(
                    //                   color: Colors.white,
                    //                   fontSize: 15,
                    //                   fontWeight: FontWeight.w800,
                    //                 ),
                    //               ),
                    //               const SizedBox(height: 2),
                    //               Text(
                    //                 statusLower == 'delivered'
                    //                     ? 'Verified at delivery'
                    //                     : 'Share with driver at delivery',
                    //                 style: TextStyle(
                    //                   color: Colors.white.withValues(alpha: 0.9),
                    //                   fontSize: 12,
                    //                   fontWeight: FontWeight.w500,
                    //                 ),
                    //               ),
                    //             ],
                    //           ),
                    //         ),
                    //         GestureDetector(
                    //           onTap: () {
                    //             Clipboard.setData(
                    //                 ClipboardData(text: deliveryOtp));
                    //             ScaffoldMessenger.of(context)
                    //               ..hideCurrentSnackBar()
                    //               ..showSnackBar(
                    //                 const SnackBar(
                    //                   content: Text('Delivery OTP copied'),
                    //                   duration: Duration(seconds: 2),
                    //                   behavior: SnackBarBehavior.floating,
                    //                 ),
                    //               );
                    //           },
                    //           child: Container(
                    //             padding: const EdgeInsets.symmetric(
                    //                 horizontal: 12, vertical: 8),
                    //             decoration: BoxDecoration(
                    //               color: Colors.white,
                    //               borderRadius: BorderRadius.circular(12),
                    //             ),
                    //             child: Row(
                    //               mainAxisSize: MainAxisSize.min,
                    //               children: [
                    //                 Text(
                    //                   deliveryOtp,
                    //                   style: const TextStyle(
                    //                     color: Color(0xFF065F46),
                    //                     fontSize: 16,
                    //                     fontWeight: FontWeight.w900,
                    //                     letterSpacing: 2.5,
                    //                   ),
                    //                 ),
                    //                 // const SizedBox(width: 6),
                    //                 // const Icon(
                    //                 //   Icons.copy_rounded,
                    //                 //   size: 14,
                    //                 //   color: Color(0xFF059669),
                    //                 // ),
                    //               ],
                    //             ),
                    //           ),
                    //         ),
                    //       ],
                    //     ),
                    //   ),
                    // ] else if (statusLower != 'cancelled' &&
                    //     statusLower != 'delivered') ...[
                    //   const SizedBox(height: 12),
                    //   Container(
                    //     width: double.infinity,
                    //     padding: const EdgeInsets.symmetric(
                    //         horizontal: 16, vertical: 12),
                    //     decoration: BoxDecoration(
                    //       color: const Color(0xFFECFDF5),
                    //       borderRadius: BorderRadius.circular(16),
                    //       border: Border.all(
                    //         color: const Color(0xFFA7F3D0),
                    //       ),
                    //     ),
                    //     child: Row(
                    //       children: [
                    //         Container(
                    //           padding: const EdgeInsets.all(8),
                    //           decoration: BoxDecoration(
                    //             color: const Color(0xFFD1FAE5),
                    //             borderRadius: BorderRadius.circular(10),
                    //           ),
                    //           child: const Icon(
                    //             Icons.verified_user_outlined,
                    //             color: Color(0xFF059669),
                    //             size: 20,
                    //           ),
                    //         ),
                    //         const SizedBox(width: 12),
                    //         Expanded(
                    //           child: Column(
                    //             crossAxisAlignment: CrossAxisAlignment.start,
                    //             children: [
                    //               const Text(
                    //                 'Delivery OTP',
                    //                 style: TextStyle(
                    //                   color: Color(0xFF065F46),
                    //                   fontSize: 14,
                    //                   fontWeight: FontWeight.w800,
                    //                 ),
                    //               ),
                    //               const SizedBox(height: 2),
                    //               Text(
                    //                 isLoading
                    //                     ? 'Fetching OTP from server...'
                    //                     : 'OTP will appear once generated',
                    //                 style: const TextStyle(
                    //                   color: Color(0xFF047857),
                    //                   fontSize: 11.5,
                    //                   fontWeight: FontWeight.w500,
                    //                 ),
                    //               ),
                    //             ],
                    //           ),
                    //         ),
                    //         Container(
                    //           padding: const EdgeInsets.symmetric(
                    //               horizontal: 10, vertical: 5),
                    //           decoration: BoxDecoration(
                    //             color: Colors.white,
                    //             borderRadius: BorderRadius.circular(10),
                    //             border: Border.all(
                    //               color: const Color(0xFFA7F3D0),
                    //             ),
                    //           ),
                    //           child: Text(
                    //             isLoading ? '...' : 'PENDING',
                    //             style: const TextStyle(
                    //               color: Color(0xFF059669),
                    //               fontSize: 11,
                    //               fontWeight: FontWeight.w800,
                    //               letterSpacing: 0.6,
                    //             ),
                    //           ),
                    //         ),
                    //       ],
                    //     ),
                    //   ),
                    // ],

                    const SizedBox(height: 16),

                    // Route & Contact Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: CooliShadows.card,
                        border: Border.all(color: CooliColors.border),
                      ),
                      child: Column(
                        children: [
                          _buildAddressSection(
                            icon: Icons.my_location_rounded,
                            color: const Color(0xFF10B981),
                            bgColor: const Color(0xFFECFDF5),
                            label: 'PICKUP LOCATION',
                            address: pickupAddress,
                            contactPerson: pickupContact,
                            phone: pickupPhone,
                            instructions: pickupInstructions,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 18, vertical: 4),
                            child: Row(
                              children: [
                                Container(
                                    width: 2,
                                    height: 26,
                                    color: const Color(0xFFCBD5E1)),
                                const SizedBox(width: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    distanceKm != null && distanceKm != 'null'
                                        ? '$distanceKm km'
                                        : 'Calculated along route',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF475569),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _buildAddressSection(
                            icon: Icons.location_on_rounded,
                            color: const Color(0xFFEF4444),
                            bgColor: const Color(0xFFFEE2E2),
                            label: 'DELIVERY DESTINATION',
                            address: deliveryAddress,
                            contactPerson: receiverName,
                            phone: receiverPhone,
                            instructions: deliveryInstructions,
                          ),
                        ],
                      ),
                    ),

                    if (hasMapCoords) ...[
                      const SizedBox(height: 16),
                      _buildDriverMapCard(
                        driverPos: driverPos,
                        pickupPos: pickupPos,
                        dropPos: dropPos,
                        driverName: driverName,
                        vehicleNumber: vehicleNumber,
                        statusLower: statusLower,
                      ),
                    ],

                    const SizedBox(height: 16),

                    // Progress Timeline Card
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: CooliShadows.card,
                        border: Border.all(color: CooliColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Booking Progress',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: CooliColors.textDark,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: steps.length,
                            itemBuilder: (context, index) {
                              final step = steps[index];
                              final isDone = step['done'] as bool;
                              final isLast = index == steps.length - 1;
                              final isActive = !isDone &&
                                  (index == 0 ||
                                      (steps[index - 1]['done'] as bool));

                              return IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Column(
                                      children: [
                                        Container(
                                          width: 32,
                                          height: 32,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: isDone
                                                ? const Color(0xFF4F46E5)
                                                : isActive
                                                    ? const Color(0xFFEEF2FF)
                                                    : CooliColors.surfaceAlt,
                                            border: Border.all(
                                              color: isDone
                                                  ? const Color(0xFF4F46E5)
                                                  : isActive
                                                      ? const Color(0xFF4F46E5)
                                                      : CooliColors.border,
                                              width: isActive ? 2 : 1.5,
                                            ),
                                          ),
                                          child: Center(
                                            child: isDone
                                                ? const Icon(
                                                    Icons.check_rounded,
                                                    size: 16,
                                                    color: Colors.white)
                                                : isActive
                                                    ? Container(
                                                        width: 10,
                                                        height: 10,
                                                        decoration:
                                                            const BoxDecoration(
                                                          shape:
                                                              BoxShape.circle,
                                                          color:
                                                              Color(0xFF4F46E5),
                                                        ),
                                                      )
                                                    : null,
                                          ),
                                        ),
                                        if (!isLast)
                                          Expanded(
                                            child: Container(
                                              width: 2,
                                              color: isDone
                                                  ? const Color(0xFF4F46E5)
                                                  : CooliColors.border,
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.only(top: 5),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              step['title'] as String,
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                                color: isDone || isActive
                                                    ? CooliColors.textDark
                                                    : CooliColors.textMuted,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              step['subtitle'] as String,
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: isDone
                                                    ? const Color(0xFF4F46E5)
                                                    : CooliColors.textMuted,
                                                fontWeight: isDone
                                                    ? FontWeight.w600
                                                    : FontWeight.w400,
                                              ),
                                            ),
                                            if (index == 0 &&
                                                (driverName != null ||
                                                    vehicleNumber != null)) ...[
                                              const SizedBox(height: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 6,
                                                ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFFEEF2FF),
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                  border: Border.all(
                                                    color:
                                                        const Color(0xFFC7D2FE),
                                                  ),
                                                ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    if (driverName != null)
                                                      Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          const Icon(
                                                            Icons
                                                                .person_rounded,
                                                            size: 13,
                                                            color: Color(
                                                                0xFF4F46E5),
                                                          ),
                                                          const SizedBox(
                                                              width: 5),
                                                          Flexible(
                                                            child: Text(
                                                              'Driver: $driverName',
                                                              style:
                                                                  const TextStyle(
                                                                fontSize: 11.5,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                color: CooliColors
                                                                    .textDark,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    if (driverName != null &&
                                                        vehicleNumber != null)
                                                      const SizedBox(height: 3),
                                                    if (vehicleNumber != null)
                                                      Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          const Icon(
                                                            Icons
                                                                .local_shipping_rounded,
                                                            size: 13,
                                                            color: Color(
                                                                0xFF4F46E5),
                                                          ),
                                                          const SizedBox(
                                                              width: 5),
                                                          Flexible(
                                                            child: Text(
                                                              'Vehicle: $vehicleNumber',
                                                              style:
                                                                  const TextStyle(
                                                                fontSize: 11.5,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                color: CooliColors
                                                                    .textDark,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                            if (!isLast)
                                              const SizedBox(height: 28),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Goods Details Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: CooliShadows.card,
                        border: Border.all(color: CooliColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.inventory_2_rounded,
                                  size: 18, color: CooliColors.primary),
                              SizedBox(width: 8),
                              Text(
                                'Goods Information',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: CooliColors.textDark,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _buildDetailRow('Category', goodsCategory),
                          if (numberOfItems != null && numberOfItems.isNotEmpty)
                            _buildDetailRow('Quantity', '$numberOfItems items'),
                          if (approxWeight != null &&
                              approxWeight.isNotEmpty &&
                              approxWeight != '0' &&
                              approxWeight != '0.00')
                            _buildDetailRow('Approximate Weight',
                                '${double.tryParse(approxWeight)?.toStringAsFixed(1) ?? approxWeight} kg'),
                          _buildDetailRow(
                            'Helpers Requested',
                            [
                              if (loadingReq) 'Loading',
                              if (unloadingReq) 'Unloading',
                              if (!loadingReq && !unloadingReq) 'None',
                            ].join(', '),
                          ),
                          if (specialInstructions != null &&
                              specialInstructions.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color: const Color(0xFFF59E0B)
                                          .withValues(alpha: 0.3)),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.info_outline_rounded,
                                        size: 16, color: Color(0xFFD97706)),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Note: $specialInstructions',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF92400E),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Booking & Fare Summary Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: CooliShadows.card,
                        border: Border.all(color: CooliColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.receipt_long_rounded,
                                  size: 18, color: CooliColors.primary),
                              SizedBox(width: 8),
                              Text(
                                'Fare & Details Summary',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: CooliColors.textDark,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _buildDetailRow('Vehicle Type', vehicleType),
                          _buildDetailRow(
                            'Distance',
                            distanceKm != null && distanceKm != 'null'
                                ? '$distanceKm km'
                                : '--',
                          ),
                          _buildDetailRow('Estimated Fare', fareStr),
                          if (bookingData['final_fare'] != null)
                            _buildDetailRow(
                                'Final Fare', '₹${bookingData['final_fare']}'),
                          _buildDetailRow('Booked At', createdAt),
                          if (updatedAt != '--' && updatedAt != createdAt)
                            _buildDetailRow('Last Updated', updatedAt),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: OutlinedButton.icon(
                        onPressed: () => _navigateToMyBookings(context),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: CooliColors.primary,
                          side: const BorderSide(
                            color: CooliColors.primary,
                            width: 1.5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon:
                            const Icon(Icons.local_shipping_outlined, size: 18),
                        label: const Text(
                          'Go to My Bookings',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pushNamedAndRemoveUntil(
                            context,
                            MainNavigationView.routeName,
                            (route) => false,
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: CooliColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.home_rounded, size: 18),
                        label: const Text(
                          'Go to Home',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAddressSection({
    required IconData icon,
    required Color color,
    required Color bgColor,
    required String label,
    required String address,
    required String contactPerson,
    required String phone,
    String? instructions,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10,
                  color: CooliColors.textMuted,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                address,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: CooliColors.textDark,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (contactPerson != '--' || phone != '--')
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '$contactPerson${phone != '--' ? ' · $phone' : ''}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: CooliColors.textMuted,
                    ),
                  ),
                ),
              if (instructions != null && instructions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Instructions: $instructions',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF475569),
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: CooliColors.textMuted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            flex: 6,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: CooliColors.textDark,
              ),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}
