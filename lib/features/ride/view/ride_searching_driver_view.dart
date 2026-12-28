import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cooli/features/dashboard/view/main_navigation_view.dart';
import 'package:cooli/features/ride/model/ride_model.dart';
import 'package:cooli/features/ride/repo/ride_repo.dart';
import 'package:cooli/features/ride/service/ride_location_service.dart';
import 'package:cooli/features/ride/view/ride_tracking_view.dart';
import 'package:cooli/features/ride/view/ride_vehicle_selection_view.dart';
import 'package:cooli/features/ride/view_model/ride_view_model.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:lottie/lottie.dart' hide Marker;

class RideSearchingDriverView extends StatefulWidget {
  static const String routeName = '/ride-searching-driver';

  final RideOption? selectedOption;
  final String? pickupLocation;
  final String? dropLocation;
  final double? pickupLat;
  final double? pickupLng;
  final double? dropLat;
  final double? dropLng;
  final double? fare;
  final RideBookingData? bookingData;
  final int? bookingId;
  final String? paymentMethod;
  final RideRepo? rideRepo;
  final RideLocationService? locationService;
  final Duration pollInterval;

  const RideSearchingDriverView({
    super.key,
    this.selectedOption,
    this.pickupLocation,
    this.dropLocation,
    this.pickupLat,
    this.pickupLng,
    this.dropLat,
    this.dropLng,
    this.fare,
    this.bookingData,
    this.bookingId,
    this.paymentMethod,
    this.rideRepo,
    this.locationService,
    this.pollInterval = const Duration(seconds: 3),
  });

  @override
  State<RideSearchingDriverView> createState() =>
      _RideSearchingDriverViewState();
}

class _RideSearchingDriverViewState extends State<RideSearchingDriverView>
    with SingleTickerProviderStateMixin {
  late AnimationController _progressController;

  late final RideRepo _repo;
  late final RideLocationService _locationService;
  late final DateTime _searchStartTime;

  GoogleMapController? _mapController;
  Timer? _stepTimer1;
  Timer? _pollTimer;

  bool _isPollingInFlight = false;
  bool _hasNavigated = false;
  bool _isCancelled = false;
  bool _isCancelling = false;
  bool _hasShownCancelledAlert = false;
  RideBookingData? _latestBooking;

  int _searchStep = 1;
  String _statusText = 'Connecting you to a driver';
  String _statusSubtext = '';

  List<LatLng> _routePoints = [];
  int? _routeDurationMinutes;

  BitmapDescriptor? _pickupIcon;
  BitmapDescriptor? _dropIcon;
  final ValueNotifier<Offset?> _pickupScreenOffset = ValueNotifier<Offset?>(null);
  final ValueNotifier<Offset?> _dropScreenOffset = ValueNotifier<Offset?>(null);
  bool _isUpdatingCallouts = false;
  bool _isDisposed = false;
  DateTime _lastCalloutUpdate = DateTime.fromMillisecondsSinceEpoch(0);

  int? get _effectiveBookingId => widget.bookingId ?? widget.bookingData?.id;

  LatLng get _pickupLatLng {
    final lat =
        (_latestBooking != null && _latestBooking!.pickupLatitude != 0.0)
            ? _latestBooking!.pickupLatitude
            : (widget.pickupLat ?? 12.9716);
    final lng =
        (_latestBooking != null && _latestBooking!.pickupLongitude != 0.0)
            ? _latestBooking!.pickupLongitude
            : (widget.pickupLng ?? 77.5946);
    return LatLng(lat, lng);
  }

  LatLng get _dropLatLng {
    final lat = (_latestBooking != null && _latestBooking!.dropLatitude != 0.0)
        ? _latestBooking!.dropLatitude
        : (widget.dropLat ?? 12.9352);
    final lng = (_latestBooking != null && _latestBooking!.dropLongitude != 0.0)
        ? _latestBooking!.dropLongitude
        : (widget.dropLng ?? 77.6245);
    return LatLng(lat, lng);
  }

  String get _pickupAddress {
    final fromBooking = _latestBooking?.pickupAddress.trim() ?? '';
    if (fromBooking.isNotEmpty) return fromBooking;
    final fromWidget = widget.pickupLocation?.trim() ?? '';
    return fromWidget.isNotEmpty ? fromWidget : 'Pickup location';
  }

  String get _dropAddress {
    final fromBooking = _latestBooking?.dropAddress.trim() ?? '';
    if (fromBooking.isNotEmpty) return fromBooking;
    final fromWidget = widget.dropLocation?.trim() ?? '';
    return fromWidget.isNotEmpty ? fromWidget : 'Destination';
  }

  @override
  void initState() {
    super.initState();
    _repo = widget.rideRepo ?? RideRepo();
    _locationService = widget.locationService ?? RideLocationService();
    _latestBooking = widget.bookingData;
    _searchStartTime = DateTime.now();

    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();

    _routePoints = [_pickupLatLng, _dropLatLng];
    _initMarkerIcons();
    _loadRoute();

    if (_latestBooking != null && _latestBooking!.hasDriverAccepted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _navigateToTracking(_latestBooking!);
      });
      return;
    }

    _stepTimer1 = Timer(const Duration(milliseconds: 1400), () {
      if (mounted && !_hasNavigated && !_isCancelled && _searchStep < 2) {
        setState(() {
          _searchStep = 2;
        });
      }
    });

    final bookingId = _effectiveBookingId;
    if (bookingId != null && bookingId > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pollBookingStatus();
      });
      _pollTimer = Timer.periodic(widget.pollInterval, (_) {
        _pollBookingStatus();
      });
    }
  }

  Future<void> _initMarkerIcons() async {
    try {
      final pickup = await _createMarkerBitmap(isSquare: false);
      final drop = await _createMarkerBitmap(isSquare: true);
      if (!mounted) return;
      setState(() {
        _pickupIcon = pickup;
        _dropIcon = drop;
      });
    } catch (_) {
      // Fallback to default GoogleMap markers if bitmap rendering is unavailable.
    }
  }

  Future<BitmapDescriptor?> _createMarkerBitmap({required bool isSquare}) async {
    const double size = 48.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const center = Offset(size / 2, size / 2);

    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.18);

    final whitePaint = Paint()..color = Colors.white;
    final blackPaint = Paint()..color = const Color(0xFF111827);

    if (isSquare) {
      final outerRect = Rect.fromCenter(center: center, width: 32, height: 32);
      final midRect = Rect.fromCenter(center: center, width: 26, height: 26);
      final innerRect = Rect.fromCenter(center: center, width: 9, height: 9);
      canvas.drawRect(outerRect.shift(const Offset(0, 2)), shadowPaint);
      canvas.drawRect(outerRect, whitePaint);
      canvas.drawRect(midRect, blackPaint);
      canvas.drawRect(innerRect, whitePaint);
    } else {
      canvas.drawCircle(center.translate(0, 2), 16, shadowPaint);
      canvas.drawCircle(center, 16, whitePaint);
      canvas.drawCircle(center, 13, blackPaint);
      canvas.drawCircle(center, 4.5, whitePaint);
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return null;

    return BitmapDescriptor.bytes(
      byteData.buffer.asUint8List(),
      width: 20,
      height: 20,
    );
  }

  Future<void> _loadRoute() async {
    final start = _pickupLatLng;
    final end = _dropLatLng;
    try {
      final details = await _locationService.getRouteDetails(start, end);
      if (!mounted) return;
      if (details != null && details.coordinates.isNotEmpty) {
        setState(() {
          _routePoints = details.coordinates;
          _routeDurationMinutes = details.durationMinutes;
        });
      }
    } catch (_) {
      // Keep direct fallback route between pickup and dropoff.
    }
    if (!mounted) return;
    _fitMapToBounds();
  }

  Future<void> _fitMapToBounds() async {
    final controller = _mapController;
    if (controller == null || _isDisposed || !mounted) return;

    final start = _pickupLatLng;
    final end = _dropLatLng;
    double south = math.min(start.latitude, end.latitude);
    double north = math.max(start.latitude, end.latitude);
    double west = math.min(start.longitude, end.longitude);
    double east = math.max(start.longitude, end.longitude);

    for (final p in _routePoints) {
      if (p.latitude < south) south = p.latitude;
      if (p.latitude > north) north = p.latitude;
      if (p.longitude < west) west = p.longitude;
      if (p.longitude > east) east = p.longitude;
    }

    try {
      if ((north - south).abs() < 0.0005 && (east - west).abs() < 0.0005) {
        await controller.moveCamera(CameraUpdate.newLatLngZoom(start, 14.5));
      } else {
        final bounds = LatLngBounds(
          southwest: LatLng(south, west),
          northeast: LatLng(north, east),
        );
        await controller.moveCamera(
          CameraUpdate.newLatLngBounds(bounds, 72),
        );
      }
    } catch (_) {
      // Ignore camera update errors if map surface is not ready or disposed.
    }
    await _updateCalloutPositions(force: true);
  }

  Future<void> _updateCalloutPositions({bool force = false}) async {
    final controller = _mapController;
    if (controller == null || _isDisposed || !mounted || _isUpdatingCallouts) {
      return;
    }
    final now = DateTime.now();
    if (!force && now.difference(_lastCalloutUpdate).inMilliseconds < 80) {
      return;
    }
    _isUpdatingCallouts = true;
    _lastCalloutUpdate = now;
    try {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final scale =
          (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
              ? dpr
              : 1.0;

      final pCoord = await controller.getScreenCoordinate(_pickupLatLng);
      if (_isDisposed || !mounted) return;
      final dCoord = await controller.getScreenCoordinate(_dropLatLng);
      if (_isDisposed || !mounted) return;

      _pickupScreenOffset.value = Offset(pCoord.x / scale, pCoord.y / scale);
      _dropScreenOffset.value = Offset(dCoord.x / scale, dCoord.y / scale);
    } catch (_) {
      // Screen coordinate lookup may not be supported in test/headless bindings.
    } finally {
      _isUpdatingCallouts = false;
    }
  }

  Future<void> _cancelRide() async {
    if (_isCancelling || _hasNavigated) return;
    final bookingId = _effectiveBookingId;
    if (bookingId == null || bookingId <= 0) {
      _goToHome();
      return;
    }

    setState(() {
      _isCancelling = true;
    });

    final userId = (_latestBooking != null && _latestBooking!.user > 0)
        ? _latestBooking!.user
        : null;
    final result = await _repo.cancelRideBooking(
      bookingId,
      userId: userId,
      reason: 'Change of plan',
    );
    if (!mounted || _hasNavigated) return;

    if (result.success) {
      _pollTimer?.cancel();
      _stepTimer1?.cancel();
      _progressController.stop();
      setState(() {
        _isCancelling = false;
        _isCancelled = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          duration: const Duration(seconds: 2),
        ),
      );
      _goToHome();
    } else {
      setState(() {
        _isCancelling = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: const Color(0xFFEF4444),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _showCancelledAlertAndGoHome() async {
    if (!mounted || _hasNavigated || _hasShownCancelledAlert) return;
    _hasShownCancelledAlert = true;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.cancel_rounded, color: Color(0xFFEF4444), size: 26),
            SizedBox(width: 10),
            Text(
              'Ride Cancelled',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
              ),
            ),
          ],
        ),
        content: const Text(
          'Your ride has been cancelled. You will be redirected to the home screen.',
          style: TextStyle(
            fontSize: 14,
            color: Color(0xFF475569),
            height: 1.4,
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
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
    _goToHome();
  }

  void _goToHome() {
    if (!mounted || _hasNavigated) return;
    _hasNavigated = true;
    _pollTimer?.cancel();
    _stepTimer1?.cancel();
    if (_isCancelled) {
      RideViewModel.setCachedActiveRide(null);
    }
    Navigator.pushNamedAndRemoveUntil(
      context,
      MainNavigationView.routeName,
      (route) => false,
    );
  }

  void _navigateToRideHome() {
    if (!mounted || _hasNavigated) return;
    _hasNavigated = true;
    _pollTimer?.cancel();
    _stepTimer1?.cancel();
    RideViewModel.setCachedActiveRide(_latestBooking ?? widget.bookingData);
    final navigator = Navigator.of(context);
    navigator.pushNamedAndRemoveUntil(
      MainNavigationView.routeName,
      (route) => false,
    );
    navigator.pushNamed(RideVehicleSelectionView.routeName);
  }

  Future<void> _pollBookingStatus() async {
    final bookingId = _effectiveBookingId;
    if (!mounted ||
        _hasNavigated ||
        _isPollingInFlight ||
        bookingId == null ||
        bookingId <= 0) {
      return;
    }
    _isPollingInFlight = true;
    try {
      final booking = await _repo.fetchRideStatus(bookingId) ??
          await _repo.fetchRideBookingDetails(bookingId);
      if (!mounted || _hasNavigated || booking == null) return;

      _latestBooking = booking;
      final st = booking.status.toLowerCase().trim();

      if (st == 'cancelled' ||
          st == 'canceled' ||
          st == 'rejected' ||
          st == 'failed') {
        _pollTimer?.cancel();
        _stepTimer1?.cancel();
        _progressController.stop();
        setState(() {
          _isCancelled = true;
          _statusText = booking.statusDisplay?.isNotEmpty == true
              ? booking.statusDisplay!
              : 'Ride request cancelled';
          _statusSubtext = 'Please try booking another ride';
        });
        if (st == 'cancelled' || st == 'canceled') {
          await _showCancelledAlertAndGoHome();
        }
        return;
      }

      if (booking.hasDriverAccepted) {
        _navigateToTracking(booking);
      } else if (mounted) {
        setState(() {
          _searchStep = 2;
        });
      }
    } finally {
      _isPollingInFlight = false;
    }
  }

  void _navigateToTracking(RideBookingData booking) {
    if (_hasNavigated || !mounted) return;
    _hasNavigated = true;
    _pollTimer?.cancel();
    _stepTimer1?.cancel();

    final driverLabel =
        (booking.driverName != null && booking.driverName!.trim().isNotEmpty)
            ? booking.driverName!.trim()
            : 'Driver';

    setState(() {
      _searchStep = 3;
      _statusText = 'Driver matched!';
      _statusSubtext = '$driverLabel accepted your booking';
    });

    Navigator.pushReplacementNamed(
      context,
      RideTrackingView.routeName,
      arguments: {
        'pickup': booking.pickupAddress.isNotEmpty
            ? booking.pickupAddress
            : widget.pickupLocation,
        'drop': booking.dropAddress.isNotEmpty
            ? booking.dropAddress
            : widget.dropLocation,
        'pickupLat': booking.pickupLatitude != 0.0
            ? booking.pickupLatitude
            : widget.pickupLat,
        'pickupLng': booking.pickupLongitude != 0.0
            ? booking.pickupLongitude
            : widget.pickupLng,
        'dropLat':
            booking.dropLatitude != 0.0 ? booking.dropLatitude : widget.dropLat,
        'dropLng': booking.dropLongitude != 0.0
            ? booking.dropLongitude
            : widget.dropLng,
        'fare': booking.finalFare ?? booking.estimatedFare ?? widget.fare,
        'selectedOption': widget.selectedOption,
        'bookingId': booking.id,
        'bookingData': booking,
        'driverPhone': booking.driverMobile,
        'paymentMethod': widget.paymentMethod ?? 'Cash',
      },
    );
  }

  String _computeDropoffLabel() {
    if (_isCancelled) {
      return _statusSubtext.isNotEmpty
          ? _statusSubtext
          : 'Please try booking another ride';
    }
    if (_searchStep == 3 && _statusSubtext.isNotEmpty) {
      return _statusSubtext;
    }

    int? minutes = _latestBooking?.estimatedTravelTime;
    if (minutes == null || minutes <= 0) {
      minutes = _routeDurationMinutes;
    }
    if (minutes == null || minutes <= 0) {
      minutes = widget.selectedOption?.fareEstimate?.estimatedTravelTime;
    }
    if (minutes == null || minutes <= 0) {
      final p = _pickupLatLng;
      final d = _dropLatLng;
      final distKm = RideLocationService.calculateDistanceKm(
        p.latitude,
        p.longitude,
        d.latitude,
        d.longitude,
      );
      minutes = distKm > 0 ? math.max(8, (distKm / 25 * 60).round() + 5) : 15;
    }

    final eta = _searchStartTime.add(Duration(minutes: minutes));
    final hour12 = eta.hour % 12 == 0 ? 12 : eta.hour % 12;
    final minuteStr = eta.minute.toString().padLeft(2, '0');
    final period = eta.hour >= 12 ? 'pm' : 'am';
    return 'Dropoff by $hour12:$minuteStr$period';
  }

  Set<Marker> _buildMarkers() {
    return {
      Marker(
        markerId: const MarkerId('searching_pickup_pin'),
        position: _pickupLatLng,
        anchor: const Offset(0.5, 0.5),
        icon: _pickupIcon ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      ),
      Marker(
        markerId: const MarkerId('searching_drop_pin'),
        position: _dropLatLng,
        anchor: const Offset(0.5, 0.5),
        icon: _dropIcon ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
      ),
    };
  }

  Set<Polyline> _buildPolylines() {
    if (_routePoints.length < 2) return {};
    return {
      Polyline(
        polylineId: const PolylineId('searching_route_polyline'),
        points: _routePoints,
        color: const Color(0xFF4267B2),
        width: 5,
        geodesic: false,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      ),
    };
  }

  @override
  void dispose() {
    _isDisposed = true;
    _progressController.dispose();
    _stepTimer1?.cancel();
    _pollTimer?.cancel();
    _pickupScreenOffset.dispose();
    _dropScreenOffset.dispose();
    _mapController?.dispose();
    _mapController = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _navigateToRideHome();
        }
      },
      child: Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          // Top Map Section with Route & Floating Location Callouts
          Expanded(
            flex: 60,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final mapWidth = constraints.maxWidth;
                final mapHeight = constraints.maxHeight;

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    GoogleMap(
                      initialCameraPosition: CameraPosition(
                        target: LatLng(
                          (_pickupLatLng.latitude + _dropLatLng.latitude) / 2,
                          (_pickupLatLng.longitude + _dropLatLng.longitude) / 2,
                        ),
                        zoom: 13.0,
                      ),
                      onMapCreated: (controller) {
                        _mapController = controller;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!_isDisposed && mounted) {
                            _fitMapToBounds();
                          }
                        });
                      },
                      onCameraMove: (_) => _updateCalloutPositions(),
                      onCameraIdle: () => _updateCalloutPositions(force: true),
                      markers: _buildMarkers(),
                      polylines: _buildPolylines(),
                      myLocationEnabled: false,
                      myLocationButtonEnabled: false,
                      zoomControlsEnabled: false,
                      compassEnabled: false,
                      mapToolbarEnabled: false,
                    ),

                    // Floating Pickup Callout Card
                    ValueListenableBuilder<Offset?>(
                      valueListenable: _pickupScreenOffset,
                      builder: (context, offset, _) => _buildMapCallout(
                        mapWidth: mapWidth,
                        mapHeight: mapHeight,
                        topPadding: topPadding,
                        screenOffset: offset,
                        fallbackLeft: math.max(16.0, (mapWidth - 200) * 0.48),
                        fallbackTop: topPadding + 16.0,
                        dxOffset: -185.0,
                        dyOffset: 10.0,
                        text: 'Pick-up by $_pickupAddress',
                      ),
                    ),

                    // Floating Dropoff Callout Card
                    ValueListenableBuilder<Offset?>(
                      valueListenable: _dropScreenOffset,
                      builder: (context, offset, _) => _buildMapCallout(
                        mapWidth: mapWidth,
                        mapHeight: mapHeight,
                        topPadding: topPadding,
                        screenOffset: offset,
                        fallbackLeft: 24.0,
                        fallbackTop:
                            math.max(topPadding + 72.0, mapHeight - 92.0),
                        dxOffset: 12.0,
                        dyOffset: -58.0,
                        text: _dropAddress,
                      ),
                    ),

                    // Subtle Back / Cancel Button at Top-Left
                    Positioned(
                      top: topPadding + 10,
                      left: 14,
                      child: Material(
                        color: Colors.white,
                        shape: const CircleBorder(),
                        elevation: 3,
                        shadowColor: Colors.black.withValues(alpha: 0.18),
                        child: InkWell(
                          onTap: _navigateToRideHome,
                          customBorder: const CircleBorder(),
                          child: const SizedBox(
                            width: 38,
                            height: 38,
                            child: Icon(
                              Icons.arrow_back_rounded,
                              color: Color(0xFF111827),
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),

          // Bottom White Connecting Sheet
          Expanded(
            flex: 40,
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 16,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Title
                      Text(
                        _statusText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _isCancelled
                              ? const Color(0xFFDC2626)
                              : const Color(0xFF111827),
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 4-Segment Progress Bar
                      AnimatedBuilder(
                        animation: _progressController,
                        builder: (context, _) {
                          return _SegmentedDriverProgressBar(
                            progressValue: _progressController.value,
                            isMatched: _searchStep >= 3,
                            isCancelled: _isCancelled,
                          );
                        },
                      ),

                      // Center Driver Lottie Animation
                      Expanded(
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: SizedBox(
                              width: 112,
                              height: 112,
                              child: Lottie.asset(
                                'assets/animation/driver.json',
                                fit: BoxFit.contain,
                                repeat: true,
                                animate: !_isCancelled,
                                errorBuilder: (_, __, ___) => Container(
                                  width: 104,
                                  height: 104,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Color(0xFFE8EEFB),
                                  ),
                                  child: ClipOval(
                                    child: CustomPaint(
                                      size: const Size(104, 104),
                                      painter: _DriverIllustrationPainter(),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Dropoff ETA / Status Text
                      Center(
                        child: Text(
                          _computeDropoffLabel(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFF1F2937),
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                            letterSpacing: -0.1,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Cancel Ride Button
                      Center(
                        child: TextButton(
                          onPressed: _isCancelling
                              ? null
                              : (_isCancelled ? _goToHome : _cancelRide),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 6,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            foregroundColor: const Color(0xFFEF4444),
                          ),
                          child: _isCancelling
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Color(0xFFEF4444),
                                  ),
                                )
                              : Text(
                                  _isCancelled ? 'Go to Home' : 'Cancel Ride',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }

  Widget _buildMapCallout({
    required double mapWidth,
    required double mapHeight,
    required double topPadding,
    required Offset? screenOffset,
    required double fallbackLeft,
    required double fallbackTop,
    required double dxOffset,
    required double dyOffset,
    required String text,
  }) {
    const double maxCalloutWidth = 195.0;
    const double estimatedHeight = 52.0;

    double left = fallbackLeft;
    double top = fallbackTop;

    if (screenOffset != null) {
      left = screenOffset.dx + dxOffset;
      top = screenOffset.dy + dyOffset;
    }

    final maxLeft = math.max(12.0, mapWidth - maxCalloutWidth - 12.0);
    final minTop = topPadding + 10.0;
    final maxTop = math.max(minTop, mapHeight - estimatedHeight - 14.0);

    left = left.clamp(12.0, maxLeft);
    top = top.clamp(minTop, maxTop);

    return Positioned(
      left: left,
      top: top,
      child: IgnorePointer(
        child: Container(
          constraints: const BoxConstraints(maxWidth: maxCalloutWidth),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(4),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.16),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF111827),
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              height: 1.25,
            ),
          ),
        ),
      ),
    );
  }
}

class _SegmentedDriverProgressBar extends StatelessWidget {
  final double progressValue;
  final bool isMatched;
  final bool isCancelled;

  const _SegmentedDriverProgressBar({
    required this.progressValue,
    required this.isMatched,
    required this.isCancelled,
  });

  @override
  Widget build(BuildContext context) {
    const int segmentCount = 4;
    const Color activeBlue = Color(0xFF276EF1);
    const Color trackGrey = Color(0xFFE5E7EB);
    const Color cancelledRed = Color(0xFFEF4444);

    final double overallProgress = isMatched
        ? 1.0
        : isCancelled
            ? 0.0
            : (0.2 + 0.8 * Curves.easeInOut.transform(progressValue));

    return Row(
      children: List.generate(segmentCount, (index) {
        final double fillFraction = isCancelled
            ? 1.0
            : (overallProgress * segmentCount - index).clamp(0.0, 1.0);

        return Expanded(
          child: Container(
            height: 3.5,
            margin: EdgeInsets.only(right: index < segmentCount - 1 ? 8.0 : 0.0),
            decoration: BoxDecoration(
              color: trackGrey,
              borderRadius: BorderRadius.circular(2),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: fillFraction,
                  heightFactor: 1.0,
                  child: Container(
                    color: isCancelled ? cancelledRed : activeBlue,
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

class _DriverIllustrationPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Subtle geometric car interior / window shapes in background
    final windowLight = Paint()..color = const Color(0xFFF3F6FD);
    final windowPath = Path()
      ..moveTo(w * 0.10, h * 0.56)
      ..lineTo(w * 0.42, h * 0.08)
      ..lineTo(w * 0.88, h * 0.08)
      ..lineTo(w * 0.58, h * 0.62)
      ..close();
    canvas.drawPath(windowPath, windowLight);

    // Subtle car cabin sill at bottom right
    final doorTrimPaint = Paint()..color = const Color(0xFF94A3B8);
    final doorPath = Path()
      ..moveTo(w * 0.36, h * 0.82)
      ..lineTo(w * 0.98, h * 0.72)
      ..lineTo(w * 0.98, h * 1.0)
      ..lineTo(w * 0.36, h * 1.0)
      ..close();
    canvas.drawPath(doorPath, doorTrimPaint);

    // Steering wheel rim (behind hands)
    final wheelPaint = Paint()
      ..color = const Color(0xFF1F2937)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.045
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(w * 0.68, h * 0.82),
        width: w * 0.30,
        height: h * 0.24,
      ),
      math.pi * 1.02,
      math.pi * 0.85,
      false,
      wheelPaint,
    );

    // Driver hair bun (left back of head)
    final hairPaint = Paint()..color = const Color(0xFF1A1C22);
    canvas.drawCircle(Offset(w * 0.31, h * 0.37), w * 0.078, hairPaint);

    // Driver head / skin profile facing right
    final skinPaint = Paint()..color = const Color(0xFF96634B);
    // Neck
    canvas.drawRect(
      Rect.fromLTWH(w * 0.41, h * 0.43, w * 0.11, h * 0.14),
      skinPaint,
    );
    // Head oval
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.49, h * 0.35),
        width: w * 0.22,
        height: h * 0.24,
      ),
      skinPaint,
    );
    // Nose silhouette facing right
    final nosePath = Path()
      ..moveTo(w * 0.58, h * 0.32)
      ..lineTo(w * 0.635, h * 0.365)
      ..lineTo(w * 0.58, h * 0.385)
      ..close();
    canvas.drawPath(nosePath, skinPaint);

    // Driver hair crown & side
    final hairCrown = Path()
      ..moveTo(w * 0.37, h * 0.39)
      ..quadraticBezierTo(w * 0.36, h * 0.22, w * 0.51, h * 0.22)
      ..quadraticBezierTo(w * 0.60, h * 0.23, w * 0.61, h * 0.30)
      ..quadraticBezierTo(w * 0.51, h * 0.28, w * 0.46, h * 0.36)
      ..quadraticBezierTo(w * 0.42, h * 0.43, w * 0.37, h * 0.39)
      ..close();
    canvas.drawPath(hairCrown, hairPaint);

    // Driver dark torso / turtleneck
    final shirtPaint = Paint()..color = const Color(0xFF0F131A);
    final torsoPath = Path()
      ..moveTo(w * 0.18, h * 0.88)
      ..quadraticBezierTo(w * 0.26, h * 0.56, w * 0.46, h * 0.52)
      ..quadraticBezierTo(w * 0.62, h * 0.52, w * 0.64, h * 0.68)
      ..lineTo(w * 0.80, h * 0.72)
      ..lineTo(w * 0.80, h * 0.80)
      ..lineTo(w * 0.62, h * 0.88)
      ..close();
    canvas.drawPath(torsoPath, shirtPaint);

    // Seatbelt diagonal white strap across torso
    final beltPaint = Paint()..color = const Color(0xFFF3F4F6);
    final beltPath = Path()
      ..moveTo(w * 0.40, h * 0.54)
      ..lineTo(w * 0.47, h * 0.54)
      ..lineTo(w * 0.33, h * 0.88)
      ..lineTo(w * 0.25, h * 0.88)
      ..close();
    canvas.drawPath(beltPath, beltPaint);

    // Driver forearm / sleeve reaching toward steering wheel
    final armPaint = Paint()..color = const Color(0xFFCBD5E1);
    final armPath = Path()
      ..moveTo(w * 0.40, h * 0.72)
      ..lineTo(w * 0.64, h * 0.72)
      ..lineTo(w * 0.64, h * 0.79)
      ..lineTo(w * 0.38, h * 0.80)
      ..close();
    canvas.drawPath(armPath, armPaint);

    // Driver hand gripping steering wheel
    canvas.drawCircle(Offset(w * 0.65, h * 0.745), w * 0.042, skinPaint);
  }

  @override
  bool shouldRepaint(covariant _DriverIllustrationPainter oldDelegate) => false;
}
