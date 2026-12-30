import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import 'package:cooli/features/dashboard/view/main_navigation_view.dart';
import 'package:cooli/features/ride/model/ride_model.dart';
import 'package:cooli/features/ride/repo/ride_repo.dart';
import 'package:cooli/features/ride/view/ride_rating_view.dart';
import 'package:cooli/features/ride/view/ride_vehicle_selection_view.dart';
import 'package:cooli/features/ride/view_model/ride_view_model.dart';

import 'package:cooli/features/ride/service/ride_location_service.dart';
import 'package:url_launcher/url_launcher.dart';

class RideTrackingView extends StatefulWidget {
  static const String routeName = '/ride-tracking';

  final RideRepo? rideRepo;
  final Duration pollInterval;

  const RideTrackingView({
    super.key,
    this.rideRepo,
    this.pollInterval = const Duration(seconds: 5),
  });

  @override
  State<RideTrackingView> createState() => _RideTrackingViewState();
}

class _RideTrackingViewState extends State<RideTrackingView>
    with SingleTickerProviderStateMixin {
  GoogleMapController? _mapController;
  final RideLocationService _locationService = RideLocationService();

  late RideViewModel _viewModel;
  late final RideRepo _repo;
  late AnimationController _carAnimController;
  late Animation<double> _carProgress;

  String _pickupTitle = 'Pickup Location';
  String _dropTitle = 'Destination';
  double? _pickupLat;
  double? _pickupLng;
  double? _dropLat;
  double? _dropLng;
  double? _fare;
  String _paymentMethod = 'Cash';
  String _driverPhone = '';
  RideOption? _selectedOption;
  int? _bookingId;
  RideBookingData? _bookingData;
  Timer? _bookingPollTimer;
  bool _isRefreshingBooking = false;
  bool _isCancellingRide = false;
  bool _hasShownCancelledAlert = false;
  bool _hasShownCompletedAlert = false;

  List<LatLng> _routePoints = [];
  LatLng? _liveDriverPosition;
  LatLng? _currentCarPosition;
  double _carBearing = 0.0;
  double _lastCarProgress = -1.0;
  bool _initializedArgs = false;

  static const String _darkMapStyleJson = '''
[
  {"elementType": "geometry", "stylers": [{"color": "#1d2c4d"}]},
  {"elementType": "labels.text.fill", "stylers": [{"color": "#8ec3b9"}]},
  {"elementType": "labels.text.stroke", "stylers": [{"color": "#1a3646"}]},
  {"featureType": "administrative.country", "elementType": "geometry.stroke", "stylers": [{"color": "#4b6878"}]},
  {"featureType": "landscape.man_made", "elementType": "geometry.stroke", "stylers": [{"color": "#334e87"}]},
  {"featureType": "landscape.natural", "elementType": "geometry", "stylers": [{"color": "#023e58"}]},
  {"featureType": "poi", "elementType": "geometry", "stylers": [{"color": "#283d6a"}]},
  {"featureType": "poi", "elementType": "labels.text.fill", "stylers": [{"color": "#6f9ba5"}]},
  {"featureType": "poi.park", "elementType": "geometry.fill", "stylers": [{"color": "#023e58"}]},
  {"featureType": "road", "elementType": "geometry", "stylers": [{"color": "#304a7d"}]},
  {"featureType": "road", "elementType": "labels.text.fill", "stylers": [{"color": "#98a5be"}]},
  {"featureType": "road.highway", "elementType": "geometry", "stylers": [{"color": "#2c6675"}]},
  {"featureType": "road.highway", "elementType": "geometry.stroke", "stylers": [{"color": "#255463"}]},
  {"featureType": "transit", "elementType": "labels.text.fill", "stylers": [{"color": "#98a5be"}]},
  {"featureType": "water", "elementType": "geometry", "stylers": [{"color": "#0e1626"}]},
  {"featureType": "water", "elementType": "labels.text.fill", "stylers": [{"color": "#4e6d70"}]}
]
''';

  @override
  void initState() {
    super.initState();
    _repo = widget.rideRepo ?? RideRepo();

    _carAnimController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    )..repeat();

    _carProgress = Tween<double>(begin: 0.02, end: 0.98).animate(
      CurvedAnimation(parent: _carAnimController, curve: Curves.easeInOut),
    )..addListener(_updateCarPosition);
  }

  void _applyBookingData(RideBookingData data) {
    _bookingData = data;
    if (data.id > 0) {
      _bookingId = data.id;
    }
    if (data.pickupAddress.trim().isNotEmpty) {
      _pickupTitle = data.pickupAddress.trim();
    }
    if (data.dropAddress.trim().isNotEmpty) {
      _dropTitle = data.dropAddress.trim();
    }
    if (data.pickupLatitude != 0.0) {
      _pickupLat = data.pickupLatitude;
    }
    if (data.pickupLongitude != 0.0) {
      _pickupLng = data.pickupLongitude;
    }
    if (data.dropLatitude != 0.0) {
      _dropLat = data.dropLatitude;
    }
    if (data.dropLongitude != 0.0) {
      _dropLng = data.dropLongitude;
    }
    final liveFare = data.finalFare ?? data.estimatedFare;
    if (liveFare != null && liveFare > 0) {
      _fare = liveFare;
    }
    final mobile = data.driverMobile?.trim() ?? '';
    if (mobile.isNotEmpty) {
      _driverPhone = mobile;
    }
    if (data.hasDriverLiveLocation) {
      final newDriverPos = LatLng(data.driverLat!, data.driverLng!);
      if (_liveDriverPosition != null && _liveDriverPosition != newDriverPos) {
        _carBearing = _calculateBearing(_liveDriverPosition!, newDriverPos);
      }
      _liveDriverPosition = newDriverPos;
      _currentCarPosition = newDriverPos;
      if (_carAnimController.isAnimating) {
        _carAnimController.stop();
      }
    }
  }

  Future<void> _showCancelledAlertAndGoHome() async {
    if (!mounted || _hasShownCancelledAlert) return;
    _hasShownCancelledAlert = true;
    _bookingPollTimer?.cancel();
    if (_carAnimController.isAnimating) {
      _carAnimController.stop();
    }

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
            onPressed: () {
              Navigator.of(dialogContext).pop();
            },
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
    RideViewModel.setCachedActiveRide(null);
    Navigator.pushNamedAndRemoveUntil(
      context,
      MainNavigationView.routeName,
      (route) => false,
    );
  }

  bool _isArrivedAtDestination(RideBookingData booking) {
    final st = booking.status.toLowerCase().trim();
    final display = (booking.statusDisplay ?? '').toLowerCase().trim();
    return st == 'arrived_at_destination' ||
        st == 'arrived at destination' ||
        st == 'reached_destination' ||
        st == 'reached destination' ||
        st == 'destination_arrived' ||
        display == 'arrived at destination' ||
        (st.contains('arrived') && st.contains('destination')) ||
        (display.contains('arrived') && display.contains('destination'));
  }

  Future<void> _showCompletedAlertAndGoHome(RideBookingData latest) async {
    if (!mounted || _hasShownCompletedAlert) return;
    _hasShownCompletedAlert = true;
    _bookingPollTimer?.cancel();
    if (_carAnimController.isAnimating) {
      _carAnimController.stop();
    }

    final amount = latest.finalFare ?? latest.estimatedFare ?? _fare;
    final amountText = amount != null ? _formatFareText(amount) : null;
    final message = amountText != null
        ? 'You have arrived at your destination. Please pay $amountText.'
        : 'You have arrived at your destination. Please pay the fare amount.';

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.check_circle_rounded,
                color: Color(0xFF10B981), size: 26),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Arrived at Destination',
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
            onPressed: () {
              Navigator.of(dialogContext).pop();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Payment Done',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (!mounted) return;
    RideViewModel.setCachedActiveRide(null);
    final effectiveUserId = latest.user > 0 ? latest.user : _viewModel.userId;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (_) => RideRatingView(
          bookingId: latest.id,
          userId: effectiveUserId,
          driverId: latest.driverId,
          driverName: latest.driverName,
          driverPhoto: latest.driverPhoto,
          vehicleNumber: latest.vehicleNumber,
          rideRepo: _repo,
        ),
      ),
      (route) => false,
    );
  }

  Future<void> _refreshBookingDetails() async {
    final bookingId = _bookingId;
    if (!mounted ||
        _isRefreshingBooking ||
        bookingId == null ||
        bookingId <= 0) {
      return;
    }
    _isRefreshingBooking = true;
    try {
      final latest = await _repo.fetchRideStatus(bookingId) ??
          await _repo.fetchRideBookingDetails(bookingId);
      if (!mounted || latest == null) return;
      setState(() {
        _applyBookingData(latest);
      });
      final st = latest.status.toLowerCase().trim();
      if (st == 'cancelled' || st == 'canceled') {
        _bookingPollTimer?.cancel();
        await _showCancelledAlertAndGoHome();
      } else if (_isArrivedAtDestination(latest)) {
        _bookingPollTimer?.cancel();
        await _showCompletedAlertAndGoHome(latest);
      }
    } finally {
      _isRefreshingBooking = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _viewModel = context.read<RideViewModel>();
    if (!_initializedArgs) {
      _initializedArgs = true;
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Map) {
        _pickupTitle = args['pickup']?.toString() ?? 'Pickup Location';
        _dropTitle = args['drop']?.toString() ?? 'Destination';
        _pickupLat = (args['pickupLat'] as num?)?.toDouble();
        _pickupLng = (args['pickupLng'] as num?)?.toDouble();
        _dropLat = (args['dropLat'] as num?)?.toDouble();
        _dropLng = (args['dropLng'] as num?)?.toDouble();
        _fare = (args['fare'] as num?)?.toDouble();
        _paymentMethod = args['paymentMethod']?.toString() ?? 'Cash';
        _selectedOption = args['selectedOption'] as RideOption?;
        final argBookingId = args['bookingId'];
        if (argBookingId is int) {
          _bookingId = argBookingId;
        } else if (argBookingId != null) {
          _bookingId = int.tryParse(argBookingId.toString());
        }
        final bookingData = args['bookingData'];
        if (bookingData is RideBookingData) {
          _applyBookingData(bookingData);
        }
        final argPhone = args['driverPhone']?.toString().trim();
        if (argPhone != null && argPhone.isNotEmpty) {
          _driverPhone = argPhone;
        }
      }

      _pickupLat ??= _viewModel.pickupLat ?? 9.9816;
      _pickupLng ??= _viewModel.pickupLng ?? 76.2763;
      _dropLat ??= _viewModel.dropLat ?? 10.0159;
      _dropLng ??= _viewModel.dropLng ?? 76.3419;

      _loadRouteAndInitTracking();

      if (_bookingId != null && _bookingId! > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _refreshBookingDetails();
        });
        _bookingPollTimer = Timer.periodic(widget.pollInterval, (_) {
          _refreshBookingDetails();
        });
      }
    }
  }

  Future<void> _cancelRide() async {
    if (_isCancellingRide) return;
    final bookingId = _bookingId;
    if (bookingId == null || bookingId <= 0) {
      Navigator.pushNamedAndRemoveUntil(
        context,
        MainNavigationView.routeName,
        (route) => false,
      );
      return;
    }

    setState(() => _isCancellingRide = true);
    final userId = (_bookingData != null && _bookingData!.user > 0)
        ? _bookingData!.user
        : (_viewModel.userId != null && _viewModel.userId! > 0
            ? _viewModel.userId
            : null);
    final result = await _repo.cancelRideBooking(
      bookingId,
      userId: userId,
      reason: 'Change of plan',
    );
    if (!mounted) return;

    if (result.success) {
      _bookingPollTimer?.cancel();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          duration: const Duration(seconds: 2),
        ),
      );
      Navigator.pushNamedAndRemoveUntil(
        context,
        MainNavigationView.routeName,
        (route) => false,
      );
    } else {
      setState(() => _isCancellingRide = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: const Color(0xFFEF4444),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _callDriver() async {
    final sanitized = _driverPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (sanitized.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Driver phone number is not available'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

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

  // Future<void> _editLocation({required bool isPickup}) async {
  //   final result = await Navigator.push<Object?>(
  //     context,
  //     MaterialPageRoute(
  //       builder: (_) => RideMapPickerView(
  //         isPickup: isPickup,
  //         singleLocationOnly: false,
  //         initialPickupAddress: _pickupTitle,
  //         initialDropAddress: _dropTitle,
  //         initialPickupLat: _pickupLat,
  //         initialPickupLng: _pickupLng,
  //         initialDropLat: _dropLat,
  //         initialDropLng: _dropLng,
  //       ),
  //     ),
  //   );
  //   if (!mounted || result == null) return;

  //   bool updated = false;
  //   if (result is RideMapSelectionResult) {
  //     if (result.pickup.title.trim().isNotEmpty) {
  //       _pickupTitle = result.pickup.fullAddress;
  //       _pickupLat = result.pickup.latitude;
  //       _pickupLng = result.pickup.longitude;
  //       _viewModel.setPickup(_pickupTitle, lat: _pickupLat, lng: _pickupLng);
  //       updated = true;
  //     }
  //     if (result.drop.title.trim().isNotEmpty) {
  //       _dropTitle = result.drop.fullAddress;
  //       _dropLat = result.drop.latitude;
  //       _dropLng = result.drop.longitude;
  //       _viewModel.setDrop(_dropTitle, lat: _dropLat, lng: _dropLng);
  //       updated = true;
  //     }
  //   } else if (result is LocationResult && result.title.trim().isNotEmpty) {
  //     if (isPickup) {
  //       _pickupTitle = result.fullAddress;
  //       _pickupLat = result.latitude;
  //       _pickupLng = result.longitude;
  //       _viewModel.setPickup(_pickupTitle, lat: _pickupLat, lng: _pickupLng);
  //     } else {
  //       _dropTitle = result.fullAddress;
  //       _dropLat = result.latitude;
  //       _dropLng = result.longitude;
  //       _viewModel.setDrop(_dropTitle, lat: _dropLat, lng: _dropLng);
  //     }
  //     updated = true;
  //   }

  //   if (!updated) return;

  //   setState(() {});
  //   await _loadRouteAndInitTracking();
  //   if (!mounted) return;
  //   ScaffoldMessenger.of(context).showSnackBar(
  //     SnackBar(
  //       content: Text(
  //         isPickup ? 'Pickup point updated' : 'Drop-off location updated',
  //       ),
  //       duration: const Duration(seconds: 2),
  //     ),
  //   );
  // }

  Future<void> _loadRouteAndInitTracking() async {
    final start = LatLng(_pickupLat!, _pickupLng!);
    final end = LatLng(_dropLat!, _dropLng!);

    final points = await _locationService.getRouteCoordinates(start, end);
    if (!mounted) return;

    setState(() {
      _routePoints = points.isNotEmpty ? points : [start, end];
      _currentCarPosition = _liveDriverPosition ?? _routePoints.first;
    });

    _fitMapToBounds(start, end, _routePoints);
  }

  void _updateCarPosition() {
    if (_liveDriverPosition != null ||
        _bookingData?.otpVerified == true ||
        _routePoints.length < 2 ||
        !mounted) {
      return;
    }
    final progress = _carProgress.value;
    // Throttle map marker updates (~5 Hz instead of 60 Hz) to avoid JNI/GL-Map contention and ANRs.
    if ((progress - _lastCarProgress).abs() < 0.015) return;
    _lastCarProgress = progress;

    final totalSegments = _routePoints.length - 1;
    final floatIndex = progress.clamp(0.0, 1.0) * totalSegments;
    final index = floatIndex.floor().clamp(0, totalSegments - 1);
    final remainder = floatIndex - index;

    final p1 = _routePoints[index];
    final p2 = _routePoints[index + 1];

    final lat = p1.latitude + (p2.latitude - p1.latitude) * remainder;
    final lng = p1.longitude + (p2.longitude - p1.longitude) * remainder;
    final pos = LatLng(lat, lng);
    final bearing = _calculateBearing(p1, p2);

    setState(() {
      _currentCarPosition = pos;
      _carBearing = bearing;
    });
  }

  double _calculateBearing(LatLng start, LatLng end) {
    final lat1 = start.latitude * (pi / 180.0);
    final lon1 = start.longitude * (pi / 180.0);
    final lat2 = end.latitude * (pi / 180.0);
    final lon2 = end.longitude * (pi / 180.0);

    final dLon = lon2 - lon1;
    final y = sin(dLon) * cos(lat2);
    final x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon);
    final radians = atan2(y, x);
    return (radians * (180.0 / pi) + 360.0) % 360.0;
  }

  void _fitMapToBounds(LatLng start, LatLng end, List<LatLng> points) {
    if (_mapController == null) return;
    double south = min(start.latitude, end.latitude);
    double north = max(start.latitude, end.latitude);
    double west = min(start.longitude, end.longitude);
    double east = max(start.longitude, end.longitude);

    for (final p in points) {
      if (p.latitude < south) south = p.latitude;
      if (p.latitude > north) north = p.latitude;
      if (p.longitude < west) west = p.longitude;
      if (p.longitude > east) east = p.longitude;
    }

    final bounds = LatLngBounds(
      southwest: LatLng(south, west),
      northeast: LatLng(north, east),
    );
    _mapController?.animateCamera(
      CameraUpdate.newLatLngBounds(bounds, 50),
    );
  }

  void _recenterOnDriver() {
    if (_currentCarPosition != null) {
      _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(_currentCarPosition!, 16.0),
      );
    } else if (_pickupLat != null && _dropLat != null) {
      _fitMapToBounds(
        LatLng(_pickupLat!, _pickupLng!),
        LatLng(_dropLat!, _dropLng!),
        _routePoints,
      );
    }
  }

  Set<Marker> _buildMarkers() {
    final markers = <Marker>{};

    final start = LatLng(_pickupLat ?? 9.9816, _pickupLng ?? 76.2763);
    final end = LatLng(_dropLat ?? 10.0159, _dropLng ?? 76.3419);

    // Pickup Marker
    markers.add(
      Marker(
        markerId: const MarkerId('pickup_pin'),
        position: start,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        infoWindow: InfoWindow(title: 'Pickup', snippet: _pickupTitle),
      ),
    );

    // Drop Marker
    markers.add(
      Marker(
        markerId: const MarkerId('drop_pin'),
        position: end,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
        infoWindow: InfoWindow(title: 'Destination', snippet: _dropTitle),
      ),
    );

    // Driver Live Marker (uses driver_live coordinates from API when available)
    final driverMarkerPos = _liveDriverPosition ?? _currentCarPosition;
    if (driverMarkerPos != null) {
      final dName = _resolvedDriverName();
      final vLabel = _resolvedVehicleLabel();
      final isOtpVerified = _bookingData?.otpVerified == true;
      markers.add(
        Marker(
          markerId: const MarkerId('driver_car'),
          position: driverMarkerPos,
          rotation: _carBearing,
          flat: true,
          anchor: const Offset(0.5, 0.5),
          icon:
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
          infoWindow: InfoWindow(
            title: '$dName ($vLabel)',
            snippet: _liveDriverPosition != null
                ? (isOtpVerified
                    ? 'Live location • On trip'
                    : 'Live driver location')
                : null,
          ),
        ),
      );
    }

    return markers;
  }

  Set<Polyline> _buildPolylines() {
    if (_routePoints.isEmpty) return {};
    return {
      Polyline(
        polylineId: const PolylineId('tracking_road_route'),
        points: _routePoints,
        color: const Color(0xFF38BDF8),
        width: 6,
        geodesic: false,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      ),
    };
  }

  @override
  void dispose() {
    _bookingPollTimer?.cancel();
    _carProgress.removeListener(_updateCarPosition);
    _carAnimController.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  String _resolvedDriverName() {
    final name = _bookingData?.driverName?.trim() ?? '';
    return name.isNotEmpty ? name : 'Assigned Driver';
  }

  String _resolvedVehicleLabel() {
    final vName = _bookingData?.vehicleTypeName?.trim() ?? '';
    if (vName.isNotEmpty) return vName;
    return _selectedOption?.name ?? 'Vehicle';
  }

  String _resolvedStatusLabel() {
    final display = _bookingData?.statusDisplay?.trim() ?? '';
    if (display.isNotEmpty) return display;
    final status = _bookingData?.status.trim() ?? '';
    if (status.isEmpty) return 'On the way';
    return status
        .split('_')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  bool get _isTravelling {
    final st = _bookingData?.status.toLowerCase().trim() ?? '';
    return st == 'traveling' || st == 'travelling';
  }

  String _formatFareText(double fare) {
    return fare % 1 == 0
        ? '₹${fare.toStringAsFixed(0)}'
        : '₹${fare.toStringAsFixed(2)}';
  }

  void _navigateToRideHome() {
    if (!mounted) return;
    _bookingPollTimer?.cancel();
    if (_carAnimController.isAnimating) {
      _carAnimController.stop();
    }
    RideViewModel.setCachedActiveRide(_bookingData);
    final navigator = Navigator.of(context);
    navigator.pushNamedAndRemoveUntil(
      MainNavigationView.routeName,
      (route) => false,
    );
    navigator.pushNamed(RideVehicleSelectionView.routeName);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _navigateToRideHome();
        }
      },
      child: Scaffold(
      backgroundColor: const Color(0xFF090F1D),
      body: Column(
        children: [
          // 1. TOP HALF: GoogleMap from google_maps_flutter with road route, moving car & floating controls
          Expanded(
            flex: 11,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Real GoogleMap Widget
                GoogleMap(
                  initialCameraPosition: CameraPosition(
                    target: LatLng(_pickupLat ?? 9.9816, _pickupLng ?? 76.2763),
                    zoom: 14.5,
                  ),
                  style: _darkMapStyleJson,
                  onMapCreated: (controller) {
                    _mapController = controller;
                    if (_routePoints.isNotEmpty &&
                        _pickupLat != null &&
                        _dropLat != null) {
                      _fitMapToBounds(
                        LatLng(_pickupLat!, _pickupLng!),
                        LatLng(_dropLat!, _dropLng!),
                        _routePoints,
                      );
                    }
                  },
                  markers: _buildMarkers(),
                  polylines: _buildPolylines(),
                  myLocationEnabled: false,
                  myLocationButtonEnabled: false,
                  zoomControlsEnabled: false,
                  compassEnabled: true,
                  mapToolbarEnabled: false,
                  rotateGesturesEnabled: true,
                  scrollGesturesEnabled: true,
                  tiltGesturesEnabled: true,
                  zoomGesturesEnabled: true,
                ),

                // Top Floating Header: Back Button + "On the way" + Recenter Action
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16.0, vertical: 10.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // Back Button Pill
                          GestureDetector(
                            onTap: _navigateToRideHome,
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E293B)
                                    .withValues(alpha: 0.9),
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: Colors.white24, width: 1.2),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.4),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: const Center(
                                child: Icon(
                                  Icons.arrow_back_rounded,
                                  size: 20,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),

                          // "On the way" Green Status Badge
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF064E3B)
                                  .withValues(alpha: 0.95),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                  color: const Color(0xFF10B981), width: 1.3),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF10B981)
                                      .withValues(alpha: 0.35),
                                  blurRadius: 12,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF34D399),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _resolvedStatusLabel(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Map Center on Driver Action Button
                          GestureDetector(
                            onTap: _recenterOnDriver,
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E293B)
                                    .withValues(alpha: 0.9),
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: Colors.white24, width: 1.2),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.4),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: const Center(
                                child: Icon(
                                  Icons.my_location_rounded,
                                  size: 20,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 2. BOTTOM HALF: Floating White Driver Details Card
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(30),
                topRight: Radius.circular(30),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 24,
                  offset: Offset(0, -6),
                ),
              ],
            ),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Handle Bar Indicator
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Driver Profile Row
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Driver Avatar
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: const Color(0xFFE2E8F0), width: 1.5),
                        ),
                        child: ClipOval(
                          child: (_bookingData?.driverPhoto?.isNotEmpty == true)
                              ? Image.network(
                                  _bookingData!.driverPhoto!,
                                  width: 52,
                                  height: 52,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Image.asset(
                                    'assets/images/ride_driver_avatar.png',
                                    fit: BoxFit.cover,
                                    filterQuality: FilterQuality.high,
                                    errorBuilder: (_, __, ___) => const Icon(
                                      Icons.person_rounded,
                                      size: 30,
                                      color: Color(0xFF4F46E5),
                                    ),
                                  ),
                                )
                              : Image.asset(
                                  'assets/images/ride_driver_avatar.png',
                                  fit: BoxFit.cover,
                                  filterQuality: FilterQuality.high,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.person_rounded,
                                    size: 30,
                                    color: Color(0xFF4F46E5),
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      // Driver Name, Status & Vehicle
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    _resolvedDriverName(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF0F172A),
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFECFDF5),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                        color: const Color(0xFFA7F3D0)),
                                  ),
                                  child: Text(
                                    _resolvedStatusLabel(),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF047857),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Builder(
                              builder: (context) {
                                final vehicleLabel = _resolvedVehicleLabel();
                                final vehicleNumber =
                                    _bookingData?.vehicleNumber?.trim() ?? '';

                                //  final driverMobile = _driverPhone.trim();
                                final parts = <String>[
                                  vehicleLabel,
                                  if (vehicleNumber.isNotEmpty) vehicleNumber,
                                  // if (driverMobile.isNotEmpty) driverMobile,
                                ];
                                return Text(
                                  parts.join('  •  '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: Color(0xFF64748B),
                                    fontWeight: FontWeight.w500,
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // ETA / Distance / Fare Banner
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        vertical: 10, horizontal: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEF2FF),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Center(
                      child: Builder(
                        builder: (context) {
                          final travelMin = _bookingData?.estimatedTravelTime;
                          final distKm = _bookingData?.distanceKm;
                          final effectiveFare = _bookingData?.finalFare ??
                              _bookingData?.estimatedFare ??
                              _fare;

                          return RichText(
                            textAlign: TextAlign.center,
                            text: TextSpan(
                              style: const TextStyle(
                                fontSize: 14,
                                color: Color(0xFF1E1B4B),
                                fontWeight: FontWeight.w600,
                              ),
                              children: [
                                if (travelMin != null && travelMin > 0) ...[
                                  const TextSpan(text: 'Arriving in '),
                                  TextSpan(
                                    text: '$travelMin min',
                                    style: const TextStyle(
                                      color: Color(0xFF4F46E5),
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ] else
                                // TextSpan(
                                //   text: _resolvedStatusLabel(),
                                //   style: const TextStyle(
                                //     color: Color(0xFF4F46E5),
                                //     fontWeight: FontWeight.w800,
                                //   ),
                                // ),
                                if (distKm != null && distKm > 0) ...[
                                  const TextSpan(text: 'Distance : '),
                                  TextSpan(
                                    text: '${distKm.toStringAsFixed(2)} km',
                                  ),
                                ],
                                if (effectiveFare != null) ...[
                                  const TextSpan(text: '  Amount : '),
                                  TextSpan(
                                    text: _formatFareText(effectiveFare),
                                    style: const TextStyle(
                                      color: Color(0xFF059669),
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                                // const TextSpan(text: '  •  '),
                                // TextSpan(
                                //   text: _paymentMethod,
                                //   style: TextStyle(
                                //     color: _paymentMethod == 'Coolie Wallet'
                                //         ? Colors.purple
                                //         : (_paymentMethod == 'UPI'
                                //             ? const Color(0xFF2563EB)
                                //             : const Color(0xFF16A34A)),
                                //     fontWeight: FontWeight.w800,
                                //   ),
                                // ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Pickup Point & Drop-off Location Card with Edit option
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      children: [
                        if (!_isTravelling) ...[
                          Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF10B981),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Pickup point',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF64748B),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      _pickupTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Divider(height: 1, color: Color(0xFFE2E8F0)),
                          ),
                        ],
                        Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF4444),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Drop-off location',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF64748B),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    _dropTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  if (!_isTravelling) ...[
                    const SizedBox(height: 12),

                    // 3 Action Buttons: Call, OTP, Chat
                    Row(
                      children: [
                        Expanded(
                          child: _buildActionTile(
                            icon: Icons.phone_rounded,
                            label: 'Call',
                            onTap: _callDriver,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildActionTile(
                            icon: Icons.message_rounded,
                            label: _bookingData?.otpVerified == true
                                ? 'OTP Verified'
                                : ((_bookingData?.startOtp?.trim().isNotEmpty ==
                                        true)
                                    ? 'OTP: ${_bookingData!.startOtp!.trim()}'
                                    : 'OTP: Pending'),
                            isHighlighted: true,
                            onTap: () {},
                          ),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 6),

                  // Cancel Ride Button
                  TextButton(
                    onPressed: () async {
                      final id = _bookingId;
                      if (id != null && id > 0) {
                        _bookingPollTimer?.cancel();
                        await _repo.cancelRideBooking(id);
                      }
                      RideViewModel.setCachedActiveRide(null);
                      if (context.mounted) {
                        Navigator.pushNamedAndRemoveUntil(
                          context,
                          MainNavigationView.routeName,
                          (route) => false,
                        );
                      }
                    },
                    child: const Text(
                      'Cancel Ride',
                      style: TextStyle(
                        color: Color(0xFFEF4444),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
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
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isHighlighted = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color:
              isHighlighted ? const Color(0xFFF1F5F9) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isHighlighted
                ? const Color(0xFFCBD5E1)
                : const Color(0xFFE2E8F0),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 25,
              color: isHighlighted
                  ? const Color(0xFF4F46E5)
                  : const Color(0xFF475569),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: isHighlighted ? FontWeight.w400 : FontWeight.w400,
                color: isHighlighted
                    ? const Color(0xFF0F172A)
                    : const Color(0xFF475569),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
