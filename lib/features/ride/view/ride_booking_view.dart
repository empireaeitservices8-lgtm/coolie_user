import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cooli/features/ride/view_model/ride_view_model.dart';
import 'package:cooli/features/ride/view/ride_selection_view.dart';
import 'package:cooli/features/ride/view/ride_searching_driver_view.dart';
import 'package:cooli/features/ride/service/ride_location_service.dart';
import 'package:cooli/features/ride/view/ride_map_picker_view.dart';
import 'package:cooli/features/ride/model/ride_model.dart';
import 'package:cooli/features/ride/repo/ride_repo.dart';
import 'package:cooli/services/session_manager.dart';
import 'package:cooli/utils/app_palette.dart';
import 'package:cooli/utils/colors.dart';
import 'package:cooli/utils/cooli_theme.dart';
import 'package:intl/intl.dart';

class RideBookingView extends StatefulWidget {
  static const String routeName = '/ride-booking';
  static const String bikeRouteName = '/ride-booking/bike';
  static const String autoRouteName = '/ride-booking/auto';
  static const String carRouteName = '/ride-booking/car';
  static const String premiumCarRouteName = '/ride-booking/premium-car';
  static const String rentalRouteName = '/ride-booking/rental';

  final String? selectedVehicleType;
  final String? initialDropAddress;
  final double? initialDropLat;
  final double? initialDropLng;
  final DateTime? scheduledTime;

  const RideBookingView({
    super.key,
    this.selectedVehicleType,
    this.initialDropAddress,
    this.initialDropLat,
    this.initialDropLng,
    this.scheduledTime,
  });

  @override
  State<RideBookingView> createState() => _RideBookingViewState();
}

class _RideBookingViewState extends State<RideBookingView> {
  late RideViewModel _viewModel;
  late TextEditingController _pickupController;
  late TextEditingController _dropController;
  final RideLocationService _locationService = RideLocationService();

  // Coordinates state: null by default (empty search)
  double? _pickupLat;
  double? _pickupLng;
  double? _dropLat;
  double? _dropLng;

  GoogleMapController? _mapController;
  List<LatLng> _routePoints = [];
  String _routeEstimateText = '';
  bool _isFetchingRoute = false;

  // Active map tap mode: true = Setting Pickup, false = Setting Drop-off
  bool _isSettingPickupOnMap = false;

  // Live device location state
  LatLng? _currentDeviceLocation;
  bool _isLoadingCurrentLocation = false;

  // Default coordinate: Kochi fallback
  static const LatLng _defaultCurrentLocation = LatLng(9.9816, 76.2763);

  List<LocationResult> _pickupSuggestions = [];
  List<LocationResult> _dropSuggestions = [];
  Timer? _pickupSearchDebounce;
  Timer? _dropSearchDebounce;
  int _pickupSearchSeq = 0;
  int _dropSearchSeq = 0;

  int? _loggedInUserId;
  bool _isLoadingRecentRides = false;
  List<RideBookingData> _recentRides = [];

  Future<void> _loadRecentDestinations() async {
    await _loadRecentRides();
  }

  Future<void> _loadRecentRides() async {
    final userId = await SessionManager().getLoggedInUserId();
    if (!mounted) return;

    if (userId == null || userId <= 0) {
      setState(() {
        _loggedInUserId = null;
        _recentRides = [];
        _isLoadingRecentRides = false;
      });
      return;
    }

    setState(() {
      _loggedInUserId = userId;
      _isLoadingRecentRides = true;
    });

    // 1. Load user-specific cached rides for instant presentation
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString('recent_rides_user_$userId');
      if (cached != null && cached.isNotEmpty && mounted) {
        final list = (jsonDecode(cached) as List)
            .map((item) => RideBookingData.fromJson(Map<String, dynamic>.from(item as Map)))
            .where((b) => b.user == userId)
            .toList();
        if (list.isNotEmpty && mounted) {
          setState(() {
            _recentRides = list;
          });
        }
      }
    } catch (_) {}

    // 2. Fetch live recent rides strictly for logged-in user: GET /ride/bookings/list/?user_id=$userId
    try {
      final repo = RideRepo();
      final bookings = await repo.fetchRideBookings(userId: userId);

      if (mounted) {
        // Strictly based on logged-in user id
        final userRides = bookings.where((b) => b.user == userId).toList();
        setState(() {
          _recentRides = userRides;
          _isLoadingRecentRides = false;
        });

        // Cache for this user
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            'recent_rides_user_$userId',
            jsonEncode(userRides.take(20).map((b) => b.toJson()).toList()),
          );
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('[RideBookingView] _loadRecentRides error: $e');
      if (mounted) {
        setState(() => _isLoadingRecentRides = false);
      }
    }
  }

  void _selectRecentRide(RideBookingData ride) {
    String cleanDrop = ride.dropAddress.trim();
    while (cleanDrop.startsWith(',') || cleanDrop.startsWith(' ')) {
      cleanDrop = cleanDrop.substring(1).trim();
    }
    String cleanPickup = ride.pickupAddress.trim();
    while (cleanPickup.startsWith(',') || cleanPickup.startsWith(' ')) {
      cleanPickup = cleanPickup.substring(1).trim();
    }

    _setPickupLocation(
      cleanPickup.isNotEmpty ? cleanPickup : 'Pickup Spot',
      ride.pickupLatitude,
      ride.pickupLongitude,
    );
    _setDropLocation(
      cleanDrop.isNotEmpty ? cleanDrop : 'Destination',
      ride.dropLatitude,
      ride.dropLongitude,
      subtitle: cleanPickup,
    );

    // Auto-select matching vehicle type if available
    final vId = ride.vehicleType.toString();
    final matchingOpt = _viewModel.rideOptions.where((o) => o.id == vId).toList();
    if (matchingOpt.isNotEmpty) {
      _viewModel.selectOption(matchingOpt.first);
    }

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Ride selected: $cleanPickup -> $cleanDrop',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF0F172A),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  void _applyBookingRoute(RideBookingData booking) => _selectRecentRide(booking);

  Future<void> _saveRecentDestination({
    required String title,
    required String subtitle,
    required double lat,
    required double lng,
  }) async {
    // Rides are persisted in the backend database
  }


  Future<void> _handleHomeTap() async {
    final prefs = await SharedPreferences.getInstance();
    final homeTitle = prefs.getString('saved_home_title');
    final homeLat = prefs.getDouble('saved_home_lat');
    final homeLng = prefs.getDouble('saved_home_lng');
    if (homeTitle != null && homeLat != null && homeLng != null) {
      _setDropLocation(homeTitle, homeLat, homeLng, subtitle: 'Home');
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Pick your Home location on the map'),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
      _openMapPicker(isPickup: false, saveAsType: 'home');
    }
  }

  Future<void> _handleWorkTap() async {
    final prefs = await SharedPreferences.getInstance();
    final workTitle = prefs.getString('saved_work_title');
    final workLat = prefs.getDouble('saved_work_lat');
    final workLng = prefs.getDouble('saved_work_lng');
    if (workTitle != null && workLat != null && workLng != null) {
      _setDropLocation(workTitle, workLat, workLng, subtitle: 'Work');
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Pick your Work location on the map'),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
      _openMapPicker(isPickup: false, saveAsType: 'work');
    }
  }

  Future<void> _saveHomeLocation(String title, double lat, double lng) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_home_title', title);
      await prefs.setDouble('saved_home_lat', lat);
      await prefs.setDouble('saved_home_lng', lng);
    } catch (_) {}
  }

  Future<void> _saveWorkLocation(String title, double lat, double lng) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_work_title', title);
      await prefs.setDouble('saved_work_lat', lat);
      await prefs.setDouble('saved_work_lng', lng);
    } catch (_) {}
  }

  bool _initializedRouteArgs = false;
  bool _hasCustomPickupArg = false;
  bool _hasPickedDestination = false;
  String? _selectedVehicleType;
  DateTime? _scheduledTime;
  String _selectedPaymentMethod = 'Cash';
  bool _isSubmittingVehicleBooking = false;
  double? _routeDistanceKm;
  int? _routeDurationMinutes;
  double? _currentVehicleLat;
  double? _currentVehicleLng;
  String? _destinationModeRouteError;
  final AppColors _appColors = AppColors();

  @override
  void initState() {
    super.initState();
    _selectedVehicleType = widget.selectedVehicleType;
    _scheduledTime = widget.scheduledTime;
    _hasPickedDestination =
        widget.initialDropAddress != null && widget.initialDropAddress!.trim().isNotEmpty;

    // Start clean with live locating indicator while device GPS acquires location
    _pickupController = TextEditingController();
    _dropController = TextEditingController(
      text: widget.initialDropAddress ?? '',
    );
    _pickupLat = null;
    _pickupLng = null;
    _dropLat = widget.initialDropLat;
    _dropLng = widget.initialDropLng;
    _isLoadingCurrentLocation = true;

    _loadRecentDestinations();
    // Always detect and set pickup location to user's live current location
    _detectCurrentLocation(setAsPickup: true, showFeedback: false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _viewModel = context.read<RideViewModel>();

    if (!_initializedRouteArgs) {
      _initializedRouteArgs = true;
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Map) {
        final argVehicleType = args['vehicleType']?.toString();
        if (argVehicleType != null && argVehicleType.trim().isNotEmpty) {
          _selectedVehicleType = argVehicleType.trim();
        }
        final argScheduledTime = args['scheduledTime'];
        if (argScheduledTime is DateTime) {
          _scheduledTime = argScheduledTime;
        }
        if (args['vehicleLat'] is num) {
          _currentVehicleLat = (args['vehicleLat'] as num).toDouble();
        }
        if (args['vehicleLng'] is num) {
          _currentVehicleLng = (args['vehicleLng'] as num).toDouble();
        }
        final argPickupAddress =
            args['pickupAddress']?.toString() ?? args['pickup']?.toString();
        final argPickupLat = args['pickupLat'] is num
            ? (args['pickupLat'] as num).toDouble()
            : null;
        final argPickupLng = args['pickupLng'] is num
            ? (args['pickupLng'] as num).toDouble()
            : null;
        if (argPickupAddress != null && argPickupAddress.trim().isNotEmpty) {
          _hasCustomPickupArg = true;
          _pickupController.text = argPickupAddress.trim();
          _pickupLat = argPickupLat;
          _pickupLng = argPickupLng;
          _isLoadingCurrentLocation = false;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _viewModel.setPickup(
              _pickupController.text,
              lat: _pickupLat,
              lng: _pickupLng,
            );
            if (!_hasPickedDestination) {
              _updateRouteAndMap();
            }
          });
        }
        final argDropAddress =
            args['dropAddress']?.toString() ?? args['drop']?.toString();
        final argDropLat = args['dropLat'] is num
            ? (args['dropLat'] as num).toDouble()
            : null;
        final argDropLng = args['dropLng'] is num
            ? (args['dropLng'] as num).toDouble()
            : null;
        if (argDropAddress != null &&
            argDropAddress.trim().isNotEmpty &&
            _dropController.text.isEmpty) {
          _hasPickedDestination = true;
          _dropController.text = argDropAddress.trim();
          _dropLat = argDropLat;
          _dropLng = argDropLng;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _viewModel.setDrop(
              _dropController.text,
              lat: _dropLat,
              lng: _dropLng,
            );
            _loadDestinationModeRouteAndFares();
          });
        } else if (_hasPickedDestination) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _loadDestinationModeRouteAndFares();
          });
        }
      } else if (_hasPickedDestination) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _loadDestinationModeRouteAndFares();
        });
      }

      if (_selectedVehicleType != null &&
          _selectedVehicleType!.isNotEmpty &&
          !_hasPickedDestination) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _preselectVehicleInViewModel(_selectedVehicleType!);
        });
      }
    }
  }

  void _preselectVehicleInViewModel(String vehicleName) {
    final target = vehicleName.toLowerCase().trim();
    final options = _viewModel.rideOptions;
    if (options.isEmpty) return;
    final exact = options.where((o) => o.name.toLowerCase().trim() == target);
    if (exact.isNotEmpty) {
      _viewModel.selectOption(exact.first);
      return;
    }
    final partial = options.where((o) {
      final n = o.name.toLowerCase();
      return n.contains(target) || target.contains(n);
    });
    if (partial.isNotEmpty) {
      _viewModel.selectOption(partial.first);
    }
  }

  @override
  void dispose() {
    _pickupSearchDebounce?.cancel();
    _dropSearchDebounce?.cancel();
    _pickupController.dispose();
    _dropController.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  void _swapLocations() {
    setState(() {
      final tempText = _pickupController.text;
      final tempLat = _pickupLat;
      final tempLng = _pickupLng;

      _pickupController.text = _dropController.text;
      _pickupLat = _dropLat;
      _pickupLng = _dropLng;

      _dropController.text = tempText;
      _dropLat = tempLat;
      _dropLng = tempLng;

      _viewModel.setPickup(_pickupController.text, lat: _pickupLat, lng: _pickupLng);
      _viewModel.setDrop(_dropController.text, lat: _dropLat, lng: _dropLng);
      _pickupSuggestions = [];
      _dropSuggestions = [];
    });
    _updateRouteAndMap();
  }

  String _formatFullAddress(String title, String subtitle, {String defaultName = 'Location'}) {
    final cleanTitle = title.trim();
    final cleanSub = subtitle.trim();

    final isTitleCoord = RegExp(r'^-?\d{1,3}\.\d+[\s,]+-?\d{1,3}\.\d+$').hasMatch(cleanTitle) ||
        cleanTitle.toLowerCase() == 'pinned location' ||
        cleanTitle.toLowerCase() == 'device location' ||
        cleanTitle.toLowerCase() == 'current spot' ||
        cleanTitle.toLowerCase() == 'map location' ||
        cleanTitle.toLowerCase() == 'selected spot';

    final isSubCoord = RegExp(r'^-?\d{1,3}\.\d+[\s,]+-?\d{1,3}\.\d+$').hasMatch(cleanSub) ||
        cleanSub.toLowerCase() == 'device location' ||
        cleanSub.toLowerCase() == 'map location' ||
        cleanSub.toLowerCase() == 'current spot' ||
        cleanSub.toLowerCase() == 'selected spot' ||
        cleanSub.toLowerCase() == 'selected address' ||
        cleanSub.toLowerCase() == 'selected destination' ||
        cleanSub.toLowerCase() == 'home' ||
        cleanSub.toLowerCase() == 'work';

    final validTitle = isTitleCoord ? '' : cleanTitle;
    final validSub = isSubCoord ? '' : cleanSub;

    if (validTitle.isNotEmpty && validSub.isNotEmpty) {
      final parts = <String>[];
      final seen = <String>{};

      for (final part in [...validTitle.split(','), ...validSub.split(',')]) {
        final trimmed = part.trim();
        if (trimmed.isNotEmpty && !seen.contains(trimmed.toLowerCase())) {
          seen.add(trimmed.toLowerCase());
          parts.add(trimmed);
        }
      }

      if (parts.isNotEmpty) {
        return parts.join(', ');
      }
    } else if (validTitle.isNotEmpty) {
      return validTitle;
    } else if (validSub.isNotEmpty) {
      return validSub;
    }
    return defaultName;
  }

  /// Detects the user's real device GPS/client location and centers the map
  Future<void> _detectCurrentLocation({bool setAsPickup = false, bool showFeedback = false}) async {
    try {
      final status = await Permission.location.request();
      if (!status.isGranted && !status.isLimited) {
        if (showFeedback && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please grant location permission to detect your current location'),
              backgroundColor: Color(0xFFDC2626),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }
    } catch (_) {}

    if (mounted) {
      setState(() => _isLoadingCurrentLocation = true);
    }

    final clientLoc = await _locationService.getCurrentClientLocation();
    if (mounted) {
      setState(() => _isLoadingCurrentLocation = false);
      if (clientLoc != null) {
        final pos = LatLng(clientLoc.latitude, clientLoc.longitude);
        _currentDeviceLocation = pos;
        _mapController?.animateCamera(
          CameraUpdate.newLatLngZoom(pos, 15.5),
        );

        if (setAsPickup && (showFeedback || !_hasCustomPickupArg)) {
          final title = _formatFullAddress(clientLoc.title, clientLoc.subtitle, defaultName: 'Current Location');
          _pickupController.text = title;
          _pickupLat = clientLoc.latitude;
          _pickupLng = clientLoc.longitude;
          _viewModel.setPickup(title, lat: _pickupLat, lng: _pickupLng);
          _pickupSuggestions = [];
          _updateRouteAndMap();

          if (showFeedback) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Pickup set to current location: $title',
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
                backgroundColor: const Color(0xFF0F172A),
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 2),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            );
          }
        }
      } else if (setAsPickup) {
        final target = _currentDeviceLocation ?? _defaultCurrentLocation;
        final res = await _locationService.reverseGeocode(target.latitude, target.longitude);
        final title = _formatFullAddress(res?.title ?? '', res?.subtitle ?? '', defaultName: 'Current Location');
        _pickupController.text = title;
        _pickupLat = target.latitude;
        _pickupLng = target.longitude;
        _viewModel.setPickup(title, lat: _pickupLat, lng: _pickupLng);
        _pickupSuggestions = [];
        _updateRouteAndMap();
      }
    }
  }

  /// Takes pickup location from current device location on the map
  void _useCurrentLocationAsPickup() {
    _detectCurrentLocation(setAsPickup: true, showFeedback: true);
  }

  /// Takes location directly from tapping on the current location map
  void _onMapTapped(LatLng position) async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            ),
            SizedBox(width: 10),
            Text('Selecting location from map...'),
          ],
        ),
        backgroundColor: Color(0xFF0F172A),
        duration: Duration(milliseconds: 800),
        behavior: SnackBarBehavior.floating,
      ),
    );

    final res = await _locationService.reverseGeocode(position.latitude, position.longitude);
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    if (_isSettingPickupOnMap || _pickupController.text.trim().isEmpty) {
      // Setting Pickup location
      final title = _formatFullAddress(res?.title ?? '', res?.subtitle ?? '', defaultName: 'Pickup Spot');
      _setPickupLocation(title, position.latitude, position.longitude, subtitle: res?.subtitle ?? '');
      // Automatically switch to setting Drop-off destination so the next tap sets destination
      setState(() {
        _isSettingPickupOnMap = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Pickup set: $title\nNow tap map to set destination',
                    maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF0F172A),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    } else {
      // Setting Drop-off destination
      final title = _formatFullAddress(res?.title ?? '', res?.subtitle ?? '', defaultName: 'Selected Destination');
      _setDropLocation(title, position.latitude, position.longitude, subtitle: res?.subtitle ?? '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Color(0xFFEF4444), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Destination set: $title',
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF0F172A),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }

    _updateRouteAndMap();
  }

  void _clearPickup() {
    setState(() {
      _pickupController.clear();
      _pickupLat = null;
      _pickupLng = null;
      _pickupSuggestions = [];
      _isSettingPickupOnMap = true;
      _viewModel.setPickup('');
    });
    _updateRouteAndMap();
  }

  void _clearDrop() {
    setState(() {
      _dropController.clear();
      _dropLat = null;
      _dropLng = null;
      _dropSuggestions = [];
      _isSettingPickupOnMap = false;
      _viewModel.setDrop('');
    });
    _updateRouteAndMap();
  }

  void _setPickupLocation(String title, double lat, double lng, {String subtitle = ''}) {
    final cleanTitle = _formatFullAddress(title, subtitle, defaultName: 'Current Location');
    final formattedLat = double.parse(lat.toStringAsFixed(6));
    final formattedLng = double.parse(lng.toStringAsFixed(6));
    setState(() {
      _pickupController.text = cleanTitle;
      _pickupLat = formattedLat;
      _pickupLng = formattedLng;
      _pickupSuggestions = [];
      _viewModel.setPickup(cleanTitle, lat: formattedLat, lng: formattedLng);
    });
    _updateRouteAndMap();
  }

  void _setDropLocation(String title, double lat, double lng, {String subtitle = ''}) {
    final cleanTitle = _formatFullAddress(title, subtitle, defaultName: 'Selected Destination');
    final formattedLat = double.parse(lat.toStringAsFixed(6));
    final formattedLng = double.parse(lng.toStringAsFixed(6));
    setState(() {
      _dropController.text = cleanTitle;
      _dropLat = formattedLat;
      _dropLng = formattedLng;
      _dropSuggestions = [];
      _viewModel.setDrop(cleanTitle, lat: formattedLat, lng: formattedLng);
    });
    _saveRecentDestination(
      title: cleanTitle,
      subtitle: subtitle.isNotEmpty ? subtitle : 'Selected Destination',
      lat: formattedLat,
      lng: formattedLng,
    );
    _updateRouteAndMap();
  }

  void _onPickupSearch(String query) {
    _viewModel.setPickup(query);
    _pickupSearchDebounce?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _pickupSearchSeq++;
      setState(() {
        _pickupSuggestions = [];
        _pickupLat = null;
        _pickupLng = null;
      });
      _updateRouteAndMap();
      return;
    }
    final seq = ++_pickupSearchSeq;
    _pickupSearchDebounce = Timer(const Duration(milliseconds: 500), () async {
      final results = await _locationService.searchPlaces(trimmed);
      if (mounted && seq == _pickupSearchSeq) {
        setState(() {
          _pickupSuggestions = results;
        });
      }
    });
  }

  void _onDropSearch(String query) {
    _viewModel.setDrop(query);
    _dropSearchDebounce?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _dropSearchSeq++;
      setState(() {
        _dropSuggestions = [];
        _dropLat = null;
        _dropLng = null;
      });
      _updateRouteAndMap();
      return;
    }
    final seq = ++_dropSearchSeq;
    _dropSearchDebounce = Timer(const Duration(milliseconds: 500), () async {
      final results = await _locationService.searchPlaces(trimmed);
      if (mounted && seq == _dropSearchSeq) {
        setState(() {
          _dropSuggestions = results;
        });
      }
    });
  }

  void _openMapPicker({required bool isPickup, String? saveAsType}) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => RideMapPickerView(
          isPickup: isPickup,
          initialPickupAddress: _pickupController.text.isNotEmpty ? _pickupController.text : null,
          initialDropAddress: _dropController.text.isNotEmpty ? _dropController.text : null,
          initialPickupLat: _pickupLat ?? _currentDeviceLocation?.latitude,
          initialPickupLng: _pickupLng ?? _currentDeviceLocation?.longitude,
          initialDropLat: _dropLat,
          initialDropLng: _dropLng,
        ),
      ),
    );
    if (result != null) {
      if (result is RideMapSelectionResult) {
        final pTitle = _formatFullAddress(result.pickup.title, result.pickup.subtitle, defaultName: 'Current Location');
        final dTitle = _formatFullAddress(result.drop.title, result.drop.subtitle, defaultName: 'Selected Destination');

        if (pTitle.isNotEmpty) {
          _pickupController.text = pTitle;
          _pickupLat = result.pickup.latitude;
          _pickupLng = result.pickup.longitude;
          _viewModel.setPickup(pTitle, lat: _pickupLat, lng: _pickupLng);
        }
        if (dTitle.isNotEmpty) {
          _setDropLocation(
            dTitle,
            result.drop.latitude,
            result.drop.longitude,
            subtitle: result.drop.subtitle,
          );
          if (saveAsType == 'home') {
            _saveHomeLocation(dTitle, result.drop.latitude, result.drop.longitude);
          } else if (saveAsType == 'work') {
            _saveWorkLocation(dTitle, result.drop.latitude, result.drop.longitude);
          }
        }
      } else if (result is LocationResult) {
        final title = _formatFullAddress(result.title, result.subtitle, defaultName: isPickup ? 'Current Location' : 'Selected Destination');
        if (isPickup) {
          _setPickupLocation(title, result.latitude, result.longitude, subtitle: result.subtitle);
        } else {
          _setDropLocation(
            title,
            result.latitude,
            result.longitude,
            subtitle: result.subtitle,
          );
          if (saveAsType == 'home') {
            _saveHomeLocation(title, result.latitude, result.longitude);
          } else if (saveAsType == 'work') {
            _saveWorkLocation(title, result.latitude, result.longitude);
          }
        }
      }
      _updateRouteAndMap();
    }
  }

  void _updateRouteAndMap() async {
    // 2 locations selected: fetch authentic road navigation route and animate bounds
    if (_pickupLat != null && _dropLat != null) {
      final start = LatLng(_pickupLat!, _pickupLng!);
      final end = LatLng(_dropLat!, _dropLng!);

      setState(() {
        _isFetchingRoute = true;
      });

      final details = await _locationService.getRouteDetails(start, end);
      if (mounted) {
        final points = details?.coordinates ?? await _locationService.getRouteCoordinates(start, end);
        final distText = details != null
            ? '${details.distanceKm.toStringAsFixed(1)} km • ${details.durationMinutes} mins'
            : RideLocationService.calculateRideEstimate(
                lat1: _pickupLat!,
                lon1: _pickupLng!,
                lat2: _dropLat!,
                lon2: _dropLng!,
              );

        setState(() {
          _routePoints = points;
          _routeEstimateText = distText;
          _isFetchingRoute = false;
        });

        // Calculate bounding box and animate camera to frame entire route
        if (points.isNotEmpty) {
          double south = points.first.latitude;
          double north = points.first.latitude;
          double west = points.first.longitude;
          double east = points.first.longitude;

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
      }
    } else {
      // 0 or 1 location selected: DO NOT draw path, only center on current or selected point
      setState(() {
        _routePoints = [];
        _routeEstimateText = '';
        _isFetchingRoute = false;
      });

      final target = _pickupLat != null
          ? LatLng(_pickupLat!, _pickupLng!)
          : (_dropLat != null
              ? LatLng(_dropLat!, _dropLng!)
              : (_currentDeviceLocation ?? _defaultCurrentLocation));

      _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(target, 15.0),
      );
    }
  }

  Set<Marker> _buildMarkers() {
    final markers = <Marker>{};

    if (_pickupLat != null && _dropLat != null) {
      // BOTH locations selected: Show Pickup and Drop pins
      markers.add(
        Marker(
          markerId: const MarkerId('pickup_marker'),
          position: LatLng(_pickupLat!, _pickupLng!),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
          infoWindow: InfoWindow(
            title: 'Pickup Location',
            snippet: _pickupController.text.isNotEmpty ? _pickupController.text : 'Pickup Point',
          ),
        ),
      );
      markers.add(
        Marker(
          markerId: const MarkerId('drop_marker'),
          position: LatLng(_dropLat!, _dropLng!),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          infoWindow: InfoWindow(
            title: 'Drop-off Destination',
            snippet: _dropController.text.isNotEmpty ? _dropController.text : 'Drop Point',
          ),
        ),
      );
    } else if (_pickupLat != null) {
      // Only Pickup selected
      markers.add(
        Marker(
          markerId: const MarkerId('pickup_marker'),
          position: LatLng(_pickupLat!, _pickupLng!),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
          infoWindow: InfoWindow(
            title: 'Pickup Location',
            snippet: _pickupController.text,
          ),
        ),
      );
    } else if (_dropLat != null) {
      // Only Drop selected
      markers.add(
        Marker(
          markerId: const MarkerId('drop_marker'),
          position: LatLng(_dropLat!, _dropLng!),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          infoWindow: InfoWindow(
            title: 'Drop-off Destination',
            snippet: _dropController.text,
          ),
        ),
      );
    }

    // In start (when neither is selected), return empty set: NO markers at start!
    return markers;
  }

  Set<Polyline> _buildPolylines() {
    // Rapido / Uber behavior: ONLY draw route path when BOTH 2 locations are selected!
    if (_pickupLat == null || _dropLat == null || _routePoints.isEmpty) {
      return {};
    }

    return {
      Polyline(
        polylineId: const PolylineId('rapido_route_path'),
        points: _routePoints,
        color: const Color(0xFF2563EB),
        width: 5,
        geodesic: false,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      ),
    };
  }

  void _proceedToAvailableRides() {
    if (_pickupController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please enter or select a pickup location'),
          backgroundColor: const Color(0xFF0F172A),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
      return;
    }

    if (_dropController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please enter or select a destination / drop location'),
          backgroundColor: const Color(0xFF0F172A),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
      return;
    }

    Navigator.pushNamed(
      context,
      RideSelectionView.routeName,
      arguments: {
        'pickup': _pickupController.text,
        'drop': _dropController.text,
        'pickupLat': _pickupLat != null ? double.parse(_pickupLat!.toStringAsFixed(6)) : null,
        'pickupLng': _pickupLng != null ? double.parse(_pickupLng!.toStringAsFixed(6)) : null,
        'dropLat': _dropLat != null ? double.parse(_dropLat!.toStringAsFixed(6)) : null,
        'dropLng': _dropLng != null ? double.parse(_dropLng!.toStringAsFixed(6)) : null,
        if (_selectedVehicleType != null) 'vehicleType': _selectedVehicleType,
        if (_scheduledTime != null) 'scheduledTime': _scheduledTime,
      },
    );
  }

  Future<void> _loadDestinationModeRouteAndFares() async {
    setState(() {
      _isFetchingRoute = true;
      _destinationModeRouteError = null;
    });

    if (_pickupLat == null || _pickupLng == null) {
      if (_pickupController.text.trim().isNotEmpty) {
        final coords = await _locationService.getPlaceCoordinates(
          query: _pickupController.text.trim(),
        );
        if (coords != null) {
          _pickupLat = coords.latitude;
          _pickupLng = coords.longitude;
        }
      }
      if (_pickupLat == null || _pickupLng == null) {
        final currentLoc = await _locationService.getCurrentClientLocation();
        if (currentLoc != null) {
          _pickupLat = currentLoc.latitude;
          _pickupLng = currentLoc.longitude;
          if (_pickupController.text.trim().isEmpty) {
            _pickupController.text = currentLoc.fullAddress;
          }
        }
      }
    }

    if ((_dropLat == null || _dropLng == null) &&
        _dropController.text.trim().isNotEmpty) {
      final coords = await _locationService.getPlaceCoordinates(
        query: _dropController.text.trim(),
      );
      if (coords != null) {
        _dropLat = coords.latitude;
        _dropLng = coords.longitude;
      }
    }

    if (!mounted) return;

    if (_pickupLat == null ||
        _pickupLng == null ||
        _dropLat == null ||
        _dropLng == null) {
      setState(() {
        _isFetchingRoute = false;
        _destinationModeRouteError =
            'Unable to resolve route coordinates for the selected pickup or destination.';
      });
      return;
    }

    final start = LatLng(_pickupLat!, _pickupLng!);
    final end = LatLng(_dropLat!, _dropLng!);

    final routeFuture = _locationService.getRouteDetails(start, end);
    final faresFuture = _viewModel.loadJourneyRidesAndFares(
      pickupAddress: _pickupController.text.trim(),
      pickupLat: _pickupLat!,
      pickupLng: _pickupLng!,
      dropAddress: _dropController.text.trim(),
      dropLat: _dropLat!,
      dropLng: _dropLng!,
      preferredVehicleName: _selectedVehicleType,
    );

    final details = await routeFuture;
    await faresFuture;

    if (!mounted) return;

    setState(() {
      _routePoints = details?.coordinates ?? [];
      _routeDistanceKm = details?.distanceKm;
      _routeDurationMinutes = details?.durationMinutes;
      _isFetchingRoute = false;
    });

    _fitDestinationRouteBounds();
  }

  void _fitDestinationRouteBounds() {
    if (_mapController == null) return;
    final points = <LatLng>[
      ..._routePoints,
      if (_pickupLat != null && _pickupLng != null)
        LatLng(_pickupLat!, _pickupLng!),
      if (_dropLat != null && _dropLng != null) LatLng(_dropLat!, _dropLng!),
      if (_currentVehicleLat != null && _currentVehicleLng != null)
        LatLng(_currentVehicleLat!, _currentVehicleLng!),
    ];
    if (points.isEmpty) return;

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

    for (final p in points) {
      if (p.latitude < south) south = p.latitude;
      if (p.latitude > north) north = p.latitude;
      if (p.longitude < west) west = p.longitude;
      if (p.longitude > east) east = p.longitude;
    }

    if ((north - south).abs() < 0.0005 && (east - west).abs() < 0.0005) {
      _mapController!.animateCamera(
        CameraUpdate.newLatLngZoom(LatLng(south, west), 15.0),
      );
      return;
    }

    _mapController!.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(south, west),
          northeast: LatLng(north, east),
        ),
        48,
      ),
    );
  }

  Set<Marker> _buildDestinationMarkers() {
    final markers = _buildMarkers();
    if (_currentVehicleLat != null && _currentVehicleLng != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('current_vehicle_marker'),
          position: LatLng(_currentVehicleLat!, _currentVehicleLng!),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueOrange,
          ),
          infoWindow: const InfoWindow(title: 'Nearby Vehicle'),
        ),
      );
    }
    return markers;
  }

  String _shortPlaceLabel(String address, {required String fallback}) {
    if (address.trim().isEmpty) return fallback;
    final parts =
        address.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty);
    return parts.isNotEmpty ? parts.first : address.trim();
  }

  String _vehicleAssetForChoose(RideOption option) {
    final lower = option.name.toLowerCase();
    if (lower.contains('bike')) return 'assets/images/ride_vehicle_bike.png';
    if (lower.contains('auto')) return 'assets/images/ride_vehicle_auto.png';
    if (lower.contains('rental')) return 'assets/images/ride_vehicle_rental.png';
    if (lower.contains('premium') || lower.contains('bmw')) {
      return 'assets/images/ride_vehicle_premium_car.png';
    }
    if (lower.contains('car')) return 'assets/images/ride_vehicle_car.png';
    return option.imageAsset;
  }

  String _formatChooseFare(double fare) {
    if (fare % 1 == 0) return '₹${fare.toInt()}';
    return '₹${fare.toStringAsFixed(2)}';
  }

  String _buildChooseEtaText(RideOption option) {
    final mins =
        option.fareEstimate?.estimatedTravelTime ?? _routeDurationMinutes;
    final baseTime = _scheduledTime ?? DateTime.now();
    if (mins != null && mins > 0) {
      final arrival = baseTime.add(Duration(minutes: mins));
      return '${DateFormat('h:mma').format(arrival).toLowerCase()} • $mins min';
    }
    return option.eta;
  }

  bool _isGoodDealOption(RideOption option, List<RideOption> options) {
    final est = option.fareEstimate;
    if (est == null) return false;
    if (option.originalFare != null && option.originalFare! > option.fare) {
      return true;
    }
    final liveOptions = options.where((o) => o.fareEstimate != null).toList();
    if (liveOptions.length > 1) {
      final minFare = liveOptions
          .map((o) => o.fare)
          .where((f) => f > 0)
          .fold<double?>(null, (m, f) => m == null || f < m ? f : m);
      if (minFare != null &&
          option.fare == minFare &&
          est.surgeMultiplier <= 1.0) {
        return true;
      }
    } else if (est.surgeMultiplier <= 1.0) {
      return true;
    }
    return false;
  }

  void _showChoosePaymentSheet(Color primaryBlue) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _appColors.colorWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: CooliColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Select Payment Method',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: CooliColors.textDark,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 14),
                _buildChoosePaymentTile(
                  sheetCtx: sheetCtx,
                  title: 'Cash',
                  subtitle: 'Pay cash directly to driver',
                  icon: Icons.payments_rounded,
                  accentColor: CooliColors.success,
                ),
                const SizedBox(height: 10),
                _buildChoosePaymentTile(
                  sheetCtx: sheetCtx,
                  title: 'UPI',
                  subtitle: 'Google Pay, PhonePe, Paytm, BHIM',
                  icon: Icons.account_balance_rounded,
                  accentColor: primaryBlue,
                ),
                const SizedBox(height: 10),
                _buildChoosePaymentTile(
                  sheetCtx: sheetCtx,
                  title: 'Card',
                  subtitle: 'Pay with Credit or Debit Card',
                  icon: Icons.credit_card_rounded,
                  accentColor: CooliColors.textDark,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildChoosePaymentTile({
    required BuildContext sheetCtx,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
  }) {
    final isSelected = _selectedPaymentMethod == title;
    return Material(
      color: isSelected ? _appColors.colorEDF2FF : _appColors.colorWhite,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () {
          setState(() => _selectedPaymentMethod = title);
          Navigator.pop(sheetCtx);
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? accentColor : CooliColors.border,
              width: isSelected ? 1.8 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: accentColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight:
                            isSelected ? FontWeight.w800 : FontWeight.w700,
                        color: CooliColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: CooliColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected ? accentColor : Colors.transparent,
                  border: Border.all(
                    color: isSelected ? accentColor : CooliColors.border,
                    width: 1.8,
                  ),
                ),
                child: isSelected
                    ? Icon(Icons.check, size: 13, color: _appColors.colorWhite)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickScheduleTimeInChoose(Color primaryBlue) async {
    final now = DateTime.now();
    final initialDate =
        _scheduledTime != null && !_scheduledTime!.isBefore(now)
            ? _scheduledTime!
            : now;

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: now,
      lastDate: now.add(const Duration(days: 30)),
      helpText: 'Schedule Ride Date',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: primaryBlue,
              onPrimary: _appColors.colorWhite,
              surface: _appColors.colorWhite,
              onSurface: CooliColors.textDark,
            ),
          ),
          child: child!,
        );
      },
    );

    if (pickedDate == null || !mounted) return;

    final initialTime = _scheduledTime != null
        ? TimeOfDay.fromDateTime(_scheduledTime!)
        : TimeOfDay.fromDateTime(now.add(const Duration(minutes: 30)));

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: initialTime,
      helpText: 'Schedule Pickup Time',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: primaryBlue,
              onPrimary: _appColors.colorWhite,
              surface: _appColors.colorWhite,
              onSurface: CooliColors.textDark,
            ),
          ),
          child: child!,
        );
      },
    );

    if (pickedTime == null || !mounted) return;

    setState(() {
      _scheduledTime = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    });
  }

  Future<void> _submitDestinationModeBooking(RideOption selectedOption) async {
    if (_isSubmittingVehicleBooking) return;
    if (_pickupLat == null ||
        _pickupLng == null ||
        _dropLat == null ||
        _dropLng == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Valid pickup and destination locations are required.'),
          backgroundColor: CooliColors.danger,
        ),
      );
      return;
    }

    setState(() => _isSubmittingVehicleBooking = true);

    try {
      final response = await _viewModel.createBooking(
        selectedOption,
        paymentMethod: _selectedPaymentMethod.toLowerCase(),
        pickupAddress: _pickupController.text.trim(),
        pickupLat: _pickupLat,
        pickupLng: _pickupLng,
        pickupInstructions: '',
        dropAddress: _dropController.text.trim(),
        dropLat: _dropLat,
        dropLng: _dropLng,
        dropInstructions: '',
        numberOfPassengers: int.tryParse(selectedOption.capacity) ?? 1,
        scheduledPickupTime: _scheduledTime,
      );

      if (!mounted) return;

      if (response != null && response.booking != null) {
        final booking = response.booking!;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              response.message.isNotEmpty
                  ? response.message
                  : 'Ride booking created successfully',
            ),
            backgroundColor: CooliColors.success,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => RideSearchingDriverView(
              selectedOption: selectedOption,
              bookingData: booking,
              bookingId: booking.id,
              pickupLocation: booking.pickupAddress.isNotEmpty
                  ? booking.pickupAddress
                  : _pickupController.text.trim(),
              dropLocation: booking.dropAddress.isNotEmpty
                  ? booking.dropAddress
                  : _dropController.text.trim(),
              pickupLat: booking.pickupLatitude != 0.0
                  ? booking.pickupLatitude
                  : _pickupLat,
              pickupLng: booking.pickupLongitude != 0.0
                  ? booking.pickupLongitude
                  : _pickupLng,
              dropLat:
                  booking.dropLatitude != 0.0 ? booking.dropLatitude : _dropLat,
              dropLng: booking.dropLongitude != 0.0
                  ? booking.dropLongitude
                  : _dropLng,
              fare: booking.estimatedFare ?? selectedOption.fare,
              paymentMethod: _selectedPaymentMethod,
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _viewModel.bookingError ??
                  'Unable to create booking. Please try again.',
            ),
            backgroundColor: CooliColors.danger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmittingVehicleBooking = false);
      }
    }
  }

  Widget _buildDestinationChooseVehicleScaffold(BuildContext context) {
    final palette = Theme.of(context).extension<AppPalette>();
    final primaryBlue = palette?.primaryBlue ?? CooliColors.rideBlue;
    final softBlueTint = _appColors.colorEDF2FF;
    final screenHeight = MediaQuery.of(context).size.height;
    final mapHeight = screenHeight * 0.30;

    final shortPickup =
        _shortPlaceLabel(_pickupController.text, fallback: 'Pickup');
    final shortDrop =
        _shortPlaceLabel(_dropController.text, fallback: 'Destination');

    final initialTarget = _pickupLat != null && _pickupLng != null
        ? LatLng(_pickupLat!, _pickupLng!)
        : (_dropLat != null && _dropLng != null
            ? LatLng(_dropLat!, _dropLng!)
            : (_currentDeviceLocation ?? _defaultCurrentLocation));

    return ChangeNotifierProvider.value(
      value: _viewModel,
      child: Scaffold(
        backgroundColor: _appColors.colorWhite,
        body: Consumer<RideViewModel>(
          builder: (context, vm, _) {
            final options = vm.journeyRideOptions;
            final selectedOption = vm.selectedOption != null &&
                    options.any((o) => o.id == vm.selectedOption!.id)
                ? vm.selectedOption
                : (options.isNotEmpty ? options.first : null);

            final routeDist = vm.calculatedDistanceKm ?? _routeDistanceKm;
            final routeMins =
                selectedOption?.fareEstimate?.estimatedTravelTime ??
                    _routeDurationMinutes;

            final paymentIcon = _selectedPaymentMethod == 'UPI'
                ? Icons.account_balance_rounded
                : (_selectedPaymentMethod == 'Card'
                    ? Icons.credit_card_rounded
                    : Icons.payments_rounded);
            final paymentColor = _selectedPaymentMethod == 'UPI'
                ? primaryBlue
                : (_selectedPaymentMethod == 'Card'
                    ? CooliColors.textDark
                    : CooliColors.success);

            final canBook = !_isSubmittingVehicleBooking &&
                !_isFetchingRoute &&
                !vm.isLoadingJourneyRides &&
                !vm.isCreatingBooking &&
                selectedOption != null;

            return Column(
              children: [
                // 1. Top 30% Interactive Google Map Section
                SizedBox(
                  height: mapHeight,
                  width: double.infinity,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: GoogleMap(
                          initialCameraPosition: CameraPosition(
                            target: initialTarget,
                            zoom: 13.5,
                          ),
                          onMapCreated: (controller) {
                            _mapController = controller;
                            _fitDestinationRouteBounds();
                          },
                          gestureRecognizers: <Factory<
                              OneSequenceGestureRecognizer>>{
                            Factory<OneSequenceGestureRecognizer>(
                              () => EagerGestureRecognizer(),
                            ),
                          },
                          markers: _buildDestinationMarkers(),
                          polylines: _buildPolylines(),
                          myLocationEnabled: true,
                          myLocationButtonEnabled: false,
                          zoomControlsEnabled: false,
                          mapToolbarEnabled: false,
                          compassEnabled: false,
                        ),
                      ),

                      // Floating Back Button + Top Journey Pill
                      SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Material(
                                color: _appColors.colorWhite,
                                shape: const CircleBorder(),
                                elevation: 4,
                                shadowColor:
                                    Colors.black.withValues(alpha: 0.16),
                                child: InkWell(
                                  onTap: () => Navigator.maybePop(context),
                                  customBorder: const CircleBorder(),
                                  child: const SizedBox(
                                    width: 42,
                                    height: 42,
                                    child: Icon(
                                      Icons.arrow_back_rounded,
                                      color: CooliColors.textDark,
                                      size: 21,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Center(
                                  child: Container(
                                    constraints:
                                        const BoxConstraints(maxWidth: 240),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _appColors.colorWhite,
                                      borderRadius: BorderRadius.circular(22),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black
                                              .withValues(alpha: 0.12),
                                          blurRadius: 10,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              width: 7,
                                              height: 7,
                                              decoration: BoxDecoration(
                                                color: primaryBlue,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Flexible(
                                              child: Text(
                                                shortPickup,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w500,
                                                  color: CooliColors.textMuted,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          shortDrop,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: CooliColors.textDark,
                                            letterSpacing: -0.2,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 42),
                            ],
                          ),
                        ),
                      ),

                      // Route Distance / Time Pill & Recenter Button on bottom edge of 30% Map
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 10,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            if (_isFetchingRoute)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: _appColors.colorWhite,
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: CooliShadows.soft,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      width: 12,
                                      height: 12,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: primaryBlue,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    const Text(
                                      'Calculating route...',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: CooliColors.textDark,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else if (routeDist != null &&
                                routeDist > 0 &&
                                routeMins != null &&
                                routeMins > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: _appColors.colorWhite,
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: CooliShadows.soft,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.route_rounded,
                                      size: 14,
                                      color: primaryBlue,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      '${routeDist.toStringAsFixed(1)} km • $routeMins min',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: CooliColors.textDark,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              const SizedBox.shrink(),
                            Material(
                              color: _appColors.colorWhite,
                              shape: const CircleBorder(),
                              elevation: 3,
                              shadowColor: Colors.black.withValues(alpha: 0.14),
                              child: InkWell(
                                onTap: _fitDestinationRouteBounds,
                                customBorder: const CircleBorder(),
                                child: SizedBox(
                                  width: 36,
                                  height: 36,
                                  child: Icon(
                                    Icons.my_location_rounded,
                                    color: primaryBlue,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // 2. Remaining 70% Screen: "Choose a ride" / Select Vehicle Sheet
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: _appColors.colorWhite,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.10),
                          blurRadius: 18,
                          offset: const Offset(0, -4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 10, bottom: 10),
                          child: Column(
                            children: [
                              Container(
                                width: 38,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: CooliColors.border,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Choose a ride',
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: CooliColors.textDark,
                                  letterSpacing: -0.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1, color: CooliColors.borderLight),

                        // Scrollable Vehicle Options
                        Expanded(
                          child: (_isFetchingRoute || vm.isLoadingJourneyRides)
                              ? Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      CircularProgressIndicator(
                                        color: primaryBlue,
                                      ),
                                      const SizedBox(height: 14),
                                      const Text(
                                        'Finding available rides and calculating fares...',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: CooliColors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : (_destinationModeRouteError != null ||
                                      vm.journeyRidesError != null ||
                                      options.isEmpty)
                                  ? Center(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 24,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              width: 52,
                                              height: 52,
                                              decoration: BoxDecoration(
                                                color: softBlueTint,
                                                shape: BoxShape.circle,
                                              ),
                                              child: Icon(
                                                Icons.directions_car_outlined,
                                                size: 26,
                                                color: primaryBlue,
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              _destinationModeRouteError ??
                                                  vm.journeyRidesError ??
                                                  'No vehicles available for this journey.',
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: CooliColors.textDark,
                                              ),
                                            ),
                                            const SizedBox(height: 14),
                                            OutlinedButton.icon(
                                              onPressed:
                                                  _loadDestinationModeRouteAndFares,
                                              icon: Icon(
                                                Icons.refresh_rounded,
                                                color: primaryBlue,
                                                size: 18,
                                              ),
                                              label: Text(
                                                'Retry',
                                                style: TextStyle(
                                                  color: primaryBlue,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              style: OutlinedButton.styleFrom(
                                                side: BorderSide(
                                                  color: primaryBlue,
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    )
                                  : ListView.separated(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        12,
                                        16,
                                        12,
                                      ),
                                      itemCount: options.length,
                                      separatorBuilder: (_, __) =>
                                          const SizedBox(height: 8),
                                      itemBuilder: (context, index) {
                                        final option = options[index];
                                        final isSelected =
                                            selectedOption?.id == option.id;
                                        final showGoodDeal =
                                            _isGoodDealOption(option, options);
                                        final etaLabel =
                                            _buildChooseEtaText(option);

                                        return Material(
                                          color: _appColors.colorWhite,
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          child: InkWell(
                                            onTap: () => vm.selectOption(option),
                                            borderRadius:
                                                BorderRadius.circular(16),
                                            child: AnimatedContainer(
                                              duration: const Duration(
                                                milliseconds: 180,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 12,
                                              ),
                                              decoration: BoxDecoration(
                                                color: isSelected
                                                    ? softBlueTint.withValues(
                                                        alpha: 0.35,
                                                      )
                                                    : _appColors.colorWhite,
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                                border: Border.all(
                                                  color: isSelected
                                                      ? primaryBlue
                                                      : Colors.transparent,
                                                  width:
                                                      isSelected ? 2.0 : 1.0,
                                                ),
                                              ),
                                              child: Row(
                                                children: [
                                                  SizedBox(
                                                    width: 68,
                                                    height: 50,
                                                    child: Image.asset(
                                                      _vehicleAssetForChoose(
                                                        option,
                                                      ),
                                                      fit: BoxFit.contain,
                                                      filterQuality:
                                                          FilterQuality.high,
                                                      errorBuilder:
                                                          (_, __, ___) => Icon(
                                                        option.icon,
                                                        size: 34,
                                                        color: primaryBlue,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 12),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        if (showGoodDeal)
                                                          Container(
                                                            margin:
                                                                const EdgeInsets
                                                                    .only(
                                                              bottom: 4,
                                                            ),
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                              horizontal: 7,
                                                              vertical: 2,
                                                            ),
                                                            decoration:
                                                                BoxDecoration(
                                                              color: CooliColors
                                                                  .success,
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                6,
                                                              ),
                                                            ),
                                                            child: Row(
                                                              mainAxisSize:
                                                                  MainAxisSize
                                                                      .min,
                                                              children: [
                                                                Icon(
                                                                  Icons
                                                                      .star_rounded,
                                                                  size: 11,
                                                                  color: _appColors
                                                                      .colorWhite,
                                                                ),
                                                                const SizedBox(
                                                                  width: 3,
                                                                ),
                                                                Text(
                                                                  'Good Deal',
                                                                  style:
                                                                      TextStyle(
                                                                    fontSize:
                                                                        10.5,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    color: _appColors
                                                                        .colorWhite,
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        Row(
                                                          children: [
                                                            Flexible(
                                                              child: Text(
                                                                option.name,
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style:
                                                                    const TextStyle(
                                                                  fontSize: 16.5,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w800,
                                                                  color: CooliColors
                                                                      .textDark,
                                                                  letterSpacing:
                                                                      -0.2,
                                                                ),
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                              width: 6,
                                                            ),
                                                            const Icon(
                                                              Icons
                                                                  .person_rounded,
                                                              size: 13,
                                                              color: CooliColors
                                                                  .textMuted,
                                                            ),
                                                            const SizedBox(
                                                              width: 2,
                                                            ),
                                                            Text(
                                                              option.capacity,
                                                              style:
                                                                  const TextStyle(
                                                                fontSize: 12,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                color: CooliColors
                                                                    .textMuted,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                        if (etaLabel.isNotEmpty)
                                                          Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .only(
                                                              top: 2,
                                                            ),
                                                            child: Text(
                                                              etaLabel,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style:
                                                                  const TextStyle(
                                                                fontSize: 13,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w500,
                                                                color: CooliColors
                                                                    .textMuted,
                                                              ),
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment.end,
                                                    children: [
                                                      Text(
                                                        _formatChooseFare(
                                                          option.fare,
                                                        ),
                                                        style: const TextStyle(
                                                          fontSize: 17,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color: CooliColors
                                                              .textDark,
                                                          letterSpacing: -0.3,
                                                        ),
                                                      ),
                                                      if (option.originalFare !=
                                                              null &&
                                                          option.originalFare! >
                                                              option.fare)
                                                        Text(
                                                          _formatChooseFare(
                                                            option
                                                                .originalFare!,
                                                          ),
                                                          style:
                                                              const TextStyle(
                                                            fontSize: 11.5,
                                                            color: CooliColors
                                                                .textLight,
                                                            decoration:
                                                                TextDecoration
                                                                    .lineThrough,
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                        ),

                        // Pinned Payment Selector + Booking Button Row
                        Container(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            10,
                            16,
                            MediaQuery.of(context).padding.bottom + 14,
                          ),
                          decoration: BoxDecoration(
                            color: _appColors.colorWhite,
                            border: const Border(
                              top: BorderSide(color: CooliColors.borderLight),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.05),
                                blurRadius: 12,
                                offset: const Offset(0, -3),
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_scheduledTime != null)
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: softBlueTint,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.schedule_rounded,
                                        size: 15,
                                        color: primaryBlue,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          'Scheduled for ${DateFormat('EEE, d MMM • h:mm a').format(_scheduledTime!)}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: primaryBlue,
                                          ),
                                        ),
                                      ),
                                      GestureDetector(
                                        onTap: () =>
                                            setState(() => _scheduledTime = null),
                                        child: Icon(
                                          Icons.close_rounded,
                                          size: 15,
                                          color: primaryBlue,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () =>
                                      _showChoosePaymentSheet(primaryBlue),
                                  borderRadius: BorderRadius.circular(12),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                      horizontal: 4,
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(7),
                                          decoration: BoxDecoration(
                                            color: paymentColor.withValues(
                                              alpha: 0.14,
                                            ),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Icon(
                                            paymentIcon,
                                            size: 18,
                                            color: paymentColor,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            _selectedPaymentMethod,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w700,
                                              color: CooliColors.textDark,
                                            ),
                                          ),
                                        ),
                                        const Icon(
                                          Icons.chevron_right_rounded,
                                          size: 22,
                                          color: CooliColors.textMuted,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),

                              const SizedBox(height: 10),

                              Row(
                                children: [
                                  Expanded(
                                    child: SizedBox(
                                      height: 52,
                                      child: ElevatedButton(
                                        onPressed: canBook
                                            ? () =>
                                                _submitDestinationModeBooking(
                                                  selectedOption,
                                                )
                                            : null,
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: primaryBlue,
                                          foregroundColor:
                                              _appColors.colorWhite,
                                          disabledBackgroundColor:
                                              CooliColors.textLight,
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(14),
                                          ),
                                        ),
                                        child: _isSubmittingVehicleBooking ||
                                                vm.isCreatingBooking
                                            ? SizedBox(
                                                width: 22,
                                                height: 22,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2.4,
                                                  color: _appColors.colorWhite,
                                                ),
                                              )
                                            : Text(
                                                selectedOption != null
                                                    ? 'Choose ${selectedOption.name}'
                                                    : 'Choose Ride',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: -0.2,
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Material(
                                    color: _scheduledTime != null
                                        ? softBlueTint
                                        : CooliColors.surfaceAlt,
                                    borderRadius: BorderRadius.circular(14),
                                    child: InkWell(
                                      onTap: () => _pickScheduleTimeInChoose(
                                        primaryBlue,
                                      ),
                                      borderRadius: BorderRadius.circular(14),
                                      child: Container(
                                        width: 52,
                                        height: 52,
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                            color: _scheduledTime != null
                                                ? primaryBlue
                                                : CooliColors.border,
                                          ),
                                        ),
                                        child: Icon(
                                          Icons.calendar_today_rounded,
                                          size: 21,
                                          color: _scheduledTime != null
                                              ? primaryBlue
                                              : CooliColors.textDark,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_hasPickedDestination) {
      return _buildDestinationChooseVehicleScaffold(context);
    }

    final bool hasBothLocations = _pickupLat != null && _dropLat != null;
    final String screenTitle = (_selectedVehicleType != null &&
            _selectedVehicleType!.trim().isNotEmpty)
        ? '${_selectedVehicleType!.trim()} Booking'
        : 'Search Ride Location';

    return ChangeNotifierProvider.value(
      value: _viewModel,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Color(0xFF0F172A),
              size: 20,
            ),
            onPressed: () => Navigator.maybePop(context),
          ),
          title: Text(
            screenTitle,
            style: const TextStyle(
              color: Color(0xFF0F172A),
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          centerTitle: true,
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(color: const Color(0xFFF1F5F9), height: 1),
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. From & To Interactive Search Card (Rapido / Uber Style)
                      Container(
                        margin: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 16,
                              offset: const Offset(0, 4),
                            ),
                          ],
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          children: [
                            // Pickup "From" Input Container
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Color(0xFF10B981),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'Pickup Location (From)',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Color(0xFF64748B),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        TextField(
                                          controller: _pickupController,
                                          onTap: () {
                                            setState(() => _isSettingPickupOnMap = true);
                                            if (_pickupLat != null && _pickupLng != null) {
                                              _mapController?.animateCamera(
                                                CameraUpdate.newLatLngZoom(LatLng(_pickupLat!, _pickupLng!), 15.5),
                                              );
                                            }
                                          },
                                          maxLines: 2,
                                          minLines: 1,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF0F172A),
                                          ),
                                          decoration: InputDecoration(
                                            hintText: _isLoadingCurrentLocation
                                                ? 'Locating your current spot...'
                                                : 'Enter pickup address',
                                            hintStyle: TextStyle(
                                              fontSize: 14,
                                              color: _isLoadingCurrentLocation
                                                  ? const Color(0xFF10B981)
                                                  : const Color(0xFF94A3B8),
                                              fontWeight: _isLoadingCurrentLocation
                                                  ? FontWeight.w600
                                                  : FontWeight.w500,
                                            ),
                                            isDense: true,
                                            filled: false,
                                            fillColor: Colors.transparent,
                                            contentPadding: const EdgeInsets.symmetric(vertical: 2),
                                            border: InputBorder.none,
                                            enabledBorder: InputBorder.none,
                                            focusedBorder: InputBorder.none,
                                            errorBorder: InputBorder.none,
                                            disabledBorder: InputBorder.none,
                                          ),
                                          onChanged: _onPickupSearch,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (_isLoadingCurrentLocation) ...[
                                        const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Color(0xFF10B981),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                      ],
                                      if (_pickupController.text.isNotEmpty && !_isLoadingCurrentLocation) ...[
                                        GestureDetector(
                                          onTap: _clearPickup,
                                          child: Container(
                                            padding: const EdgeInsets.all(4),
                                            decoration: const BoxDecoration(
                                              color: Color(0xFFF1F5F9),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              Icons.close_rounded,
                                              color: Color(0xFF64748B),
                                              size: 16,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      GestureDetector(
                                        onTap: () => _openMapPicker(isPickup: true),
                                        child: Container(
                                          padding: const EdgeInsets.all(7),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFE0F2FE),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: const Icon(
                                            Icons.map_rounded,
                                            color: Color(0xFF0284C7),
                                            size: 18,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      GestureDetector(
                                        onTap: _useCurrentLocationAsPickup,
                                        child: Container(
                                          padding: const EdgeInsets.all(7),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEEF2FF),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: const Icon(
                                            Icons.my_location_rounded,
                                            color: Color(0xFF4F46E5),
                                            size: 18,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            // Pickup Autocomplete Dropdown
                            if (_pickupSuggestions.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              _buildSuggestionsList(
                                suggestions: _pickupSuggestions,
                                isPickup: true,
                              ),
                            ],

                            // Divider Row with Centered Swap Button
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8.0),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  const Divider(color: Color(0xFFF1F5F9), height: 1),
                                  GestureDetector(
                                    onTap: _swapLocations,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(color: const Color(0xFFE2E8F0)),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.04),
                                            blurRadius: 4,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: const [
                                          Icon(
                                            Icons.swap_vert_rounded,
                                            size: 16,
                                            color: Color(0xFF4F46E5),
                                          ),
                                          SizedBox(width: 4),
                                          Text(
                                            'Swap',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: Color(0xFF4F46E5),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // Destination "To" Input Container
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Color(0xFFEF4444),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'Where to? (Destination)',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Color(0xFF64748B),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        TextField(
                                          controller: _dropController,
                                          onTap: () {
                                            setState(() => _isSettingPickupOnMap = false);
                                            if (_dropLat != null && _dropLng != null) {
                                              _mapController?.animateCamera(
                                                CameraUpdate.newLatLngZoom(LatLng(_dropLat!, _dropLng!), 15.5),
                                              );
                                            }
                                          },
                                          maxLines: 2,
                                          minLines: 1,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF0F172A),
                                          ),
                                          decoration: const InputDecoration(
                                            hintText: 'Search destination or pick on map',
                                            hintStyle: TextStyle(
                                              fontSize: 14,
                                              color: Color(0xFF94A3B8),
                                              fontWeight: FontWeight.w500,
                                            ),
                                            isDense: true,
                                            filled: false,
                                            fillColor: Colors.transparent,
                                            contentPadding: EdgeInsets.symmetric(vertical: 2),
                                            border: InputBorder.none,
                                            enabledBorder: InputBorder.none,
                                            focusedBorder: InputBorder.none,
                                            errorBorder: InputBorder.none,
                                            disabledBorder: InputBorder.none,
                                          ),
                                          onChanged: _onDropSearch,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (_dropController.text.isNotEmpty) ...[
                                        GestureDetector(
                                          onTap: _clearDrop,
                                          child: Container(
                                            padding: const EdgeInsets.all(4),
                                            decoration: const BoxDecoration(
                                              color: Color(0xFFF1F5F9),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              Icons.close_rounded,
                                              color: Color(0xFF64748B),
                                              size: 16,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      GestureDetector(
                                        onTap: () => _openMapPicker(isPickup: false),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEEF2FF),
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(color: const Color(0xFFC7D2FE)),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: const [
                                              Icon(
                                                Icons.map_rounded,
                                                color: Color(0xFF4F46E5),
                                                size: 15,
                                              ),
                                              SizedBox(width: 4),
                                              Text(
                                                'Map',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: Color(0xFF4F46E5),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            // Drop Autocomplete Dropdown
                            if (_dropSuggestions.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              _buildSuggestionsList(
                                suggestions: _dropSuggestions,
                                isPickup: false,
                              ),
                            ],
                          ],
                        ),
                      ),

                      // 2. Quick Saved Destination Chips
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          child: Row(
                            children: [
                              _buildQuickChip(
                                icon: Icons.map_rounded,
                                label: 'Pick on Map',
                                isHighlighted: true,
                                onTap: () => _openMapPicker(isPickup: false),
                              ),
                              const SizedBox(width: 8),
                              _buildQuickChip(
                                icon: Icons.home_rounded,
                                label: 'Home',
                                onTap: _handleHomeTap,
                              ),
                              const SizedBox(width: 8),
                              _buildQuickChip(
                                icon: Icons.work_rounded,
                                label: 'Work',
                                onTap: _handleWorkTap,
                              ),
                              const SizedBox(width: 8),
                              _buildQuickChip(
                                icon: Icons.my_location_rounded,
                                label: 'Current Location',
                                isHighlighted: _pickupController.text.isNotEmpty,
                                onTap: _useCurrentLocationAsPickup,
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Map Tap Selection Mode Bar (Rapido / Uber style)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: Row(
                          children: [
                            const Text(
                              'TAP MAP TO SET:',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF64748B),
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(width: 8),
                            // 1. Pickup Mode Tab
                            GestureDetector(
                              onTap: () {
                                setState(() => _isSettingPickupOnMap = true);
                                if (_pickupLat != null && _pickupLng != null) {
                                  _mapController?.animateCamera(
                                    CameraUpdate.newLatLngZoom(LatLng(_pickupLat!, _pickupLng!), 15.5),
                                  );
                                }
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: _isSettingPickupOnMap ? const Color(0xFF10B981) : Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: _isSettingPickupOnMap ? const Color(0xFF10B981) : const Color(0xFFCBD5E1),
                                    width: 1.5,
                                  ),
                                  boxShadow: _isSettingPickupOnMap
                                      ? [
                                          BoxShadow(
                                            color: const Color(0xFF10B981).withValues(alpha: 0.3),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: _isSettingPickupOnMap ? Colors.white : const Color(0xFF10B981),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      'Pickup',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: _isSettingPickupOnMap ? Colors.white : const Color(0xFF334155),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            // 2. Drop-off Mode Tab
                            GestureDetector(
                              onTap: () {
                                setState(() => _isSettingPickupOnMap = false);
                                if (_dropLat != null && _dropLng != null) {
                                  _mapController?.animateCamera(
                                    CameraUpdate.newLatLngZoom(LatLng(_dropLat!, _dropLng!), 15.5),
                                  );
                                }
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: !_isSettingPickupOnMap ? const Color(0xFFEF4444) : Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: !_isSettingPickupOnMap ? const Color(0xFFEF4444) : const Color(0xFFCBD5E1),
                                    width: 1.5,
                                  ),
                                  boxShadow: !_isSettingPickupOnMap
                                      ? [
                                          BoxShadow(
                                            color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: !_isSettingPickupOnMap ? Colors.white : const Color(0xFFEF4444),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      'Drop-off',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: !_isSettingPickupOnMap ? Colors.white : const Color(0xFF334155),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const Spacer(),
                            // 3. Full Map CTA Button
                            GestureDetector(
                              onTap: () => _openMapPicker(isPickup: _isSettingPickupOnMap),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF6FF),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: const Color(0xFFBFDBFE)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: const [
                                    Icon(Icons.fullscreen_rounded, size: 16, color: Color(0xFF2563EB)),
                                    SizedBox(width: 4),
                                    Text(
                                      'Full Map',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF2563EB),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 10),

                      // 3. Live Google Map Route Card (Rapido / Uber style)
                      Container(
                        height: 280,
                        margin: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                          border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Stack(
                            children: [
                              // Google Map widget
                              Positioned.fill(
                                child: GoogleMap(
                                  initialCameraPosition: CameraPosition(
                                    target: _currentDeviceLocation ?? _defaultCurrentLocation,
                                    zoom: 15.0,
                                  ),
                                  onMapCreated: (controller) {
                                    _mapController = controller;
                                    if (_currentDeviceLocation != null) {
                                      controller.animateCamera(
                                        CameraUpdate.newLatLngZoom(_currentDeviceLocation!, 15.5),
                                      );
                                    }
                                  },
                                  onTap: _onMapTapped,
                                  gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
                                    Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
                                  },
                                  markers: _buildMarkers(),
                                  polylines: _buildPolylines(),
                                  myLocationEnabled: true,
                                  myLocationButtonEnabled: false,
                                  zoomControlsEnabled: false,
                                  compassEnabled: true,
                                  mapToolbarEnabled: false,
                                  rotateGesturesEnabled: true,
                                  scrollGesturesEnabled: true,
                                  tiltGesturesEnabled: true,
                                  zoomGesturesEnabled: true,
                                ),
                              ),

                              // Top Route Information Badge
                              Positioned(
                                top: 12,
                                left: 12,
                                right: 12,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    if (hasBothLocations && _routeEstimateText.isNotEmpty)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(20),
                                          border: Border.all(color: const Color(0xFF2563EB).withValues(alpha: 0.4)),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.1),
                                              blurRadius: 8,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.directions_car_filled_rounded,
                                              size: 15,
                                              color: Color(0xFF2563EB),
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              '$_routeEstimateText (Road Route)',
                                              style: const TextStyle(
                                                color: Color(0xFF0F172A),
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    else
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.95),
                                          borderRadius: BorderRadius.circular(16),
                                          border: Border.all(
                                            color: _isSettingPickupOnMap
                                                ? const Color(0xFF10B981)
                                                : const Color(0xFFEF4444),
                                            width: 1.5,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.08),
                                              blurRadius: 6,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              _isSettingPickupOnMap
                                                  ? Icons.my_location_rounded
                                                  : Icons.location_on_rounded,
                                              size: 14,
                                              color: _isSettingPickupOnMap
                                                  ? const Color(0xFF10B981)
                                                  : const Color(0xFFEF4444),
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              _isSettingPickupOnMap
                                                  ? 'Tap map to set Pickup spot'
                                                  : 'Tap map to set Destination spot',
                                              style: TextStyle(
                                                color: _isSettingPickupOnMap
                                                    ? const Color(0xFF065F46)
                                                    : const Color(0xFF991B1B),
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),

                                    if (_isFetchingRoute)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(16),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.08),
                                              blurRadius: 6,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: const [
                                            SizedBox(
                                              width: 12,
                                              height: 12,
                                              child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF2563EB)),
                                            ),
                                            SizedBox(width: 6),
                                            Text(
                                              'Routing...',
                                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF2563EB)),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),

                              // Bottom Floating Map Buttons (Zoom in, Zoom out, My Location, Fullscreen)
                              Positioned(
                                bottom: 10,
                                right: 10,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    GestureDetector(
                                      onTap: () async {
                                        if (_currentDeviceLocation != null) {
                                          _mapController?.animateCamera(
                                            CameraUpdate.newLatLngZoom(_currentDeviceLocation!, 15.5),
                                          );
                                        } else {
                                          await _detectCurrentLocation(setAsPickup: false);
                                        }
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.14),
                                              blurRadius: 8,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: _isLoadingCurrentLocation
                                            ? const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child: CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: Color(0xFF2563EB),
                                                ),
                                              )
                                            : const Icon(
                                                Icons.my_location_rounded,
                                                color: Color(0xFF2563EB),
                                                size: 18,
                                              ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    GestureDetector(
                                      onTap: () => _mapController?.animateCamera(CameraUpdate.zoomIn()),
                                      child: Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.14),
                                              blurRadius: 8,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: const Icon(
                                          Icons.add_rounded,
                                          color: Color(0xFF0F172A),
                                          size: 18,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    GestureDetector(
                                      onTap: () => _mapController?.animateCamera(CameraUpdate.zoomOut()),
                                      child: Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.14),
                                              blurRadius: 8,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: const Icon(
                                          Icons.remove_rounded,
                                          color: Color(0xFF0F172A),
                                          size: 18,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    GestureDetector(
                                      onTap: () => _openMapPicker(isPickup: _isSettingPickupOnMap),
                                      child: Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.14),
                                              blurRadius: 8,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: const Icon(
                                          Icons.fullscreen_rounded,
                                          color: Color(0xFF2563EB),
                                          size: 18,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              // Bottom-left hint / mode switcher pill
                              Positioned(
                                bottom: 10,
                                left: 10,
                                child: GestureDetector(
                                  onTap: () {
                                    setState(() => _isSettingPickupOnMap = !_isSettingPickupOnMap);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.95),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: _isSettingPickupOnMap
                                            ? const Color(0xFF10B981)
                                            : const Color(0xFFEF4444),
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.08),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          _isSettingPickupOnMap
                                              ? Icons.my_location_rounded
                                              : Icons.location_on_rounded,
                                          size: 13,
                                          color: _isSettingPickupOnMap
                                              ? const Color(0xFF10B981)
                                              : const Color(0xFFEF4444),
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          _isSettingPickupOnMap
                                              ? 'Setting Pickup (Switch)'
                                              : 'Setting Drop (Switch)',
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF1E293B),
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
                      ),

                      const SizedBox(height: 20),

                      // 4. Recent Rides Section (Based on logged-in user ID)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const Text(
                                  'Recent Rides',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF0F172A),
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                if (_recentRides.isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEEF2FF),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '${_recentRides.length}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF4F46E5),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (_isLoadingRecentRides)
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF4F46E5),
                                ),
                              )
                            else
                              GestureDetector(
                                onTap: _loadRecentRides,
                                child: const Icon(
                                  Icons.refresh_rounded,
                                  size: 18,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      if (_isLoadingRecentRides && _recentRides.isEmpty)
                        _buildDestinationSkeleton()
                      else if (_loggedInUserId == null)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: const Color(0xFFF1F5F9)),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Icon(
                                    Icons.person_outline_rounded,
                                    color: Color(0xFF94A3B8),
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                const Text(
                                  'Log in to view recent rides',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Sign in to see rides booked on your account',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF64748B),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else if (_recentRides.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: const Color(0xFFF1F5F9)),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Icon(
                                    Icons.directions_car_outlined,
                                    color: Color(0xFF94A3B8),
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                const Text(
                                  'No recent rides yet',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Your recent rides for this account will appear here',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF64748B),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: min(8, _recentRides.length),
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final ride = _recentRides[index];
                            return _buildBookingCard(ride);
                          },
                        ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),

              // Bottom Confirm & See Vehicles Button
              Container(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 12,
                      offset: const Offset(0, -3),
                    ),
                  ],
                  border: const Border(top: BorderSide(color: Color(0xFFF1F5F9))),
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _proceedToAvailableRides,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26),
                      ),
                      shadowColor: const Color(0xFF2563EB).withValues(alpha: 0.4),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Text(
                          'See Available Rides',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                        SizedBox(width: 8),
                        Icon(Icons.arrow_forward_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSuggestionsList({
    required List<LocationResult> suggestions,
    required bool isPickup,
  }) {
    return Container(
      constraints: const BoxConstraints(maxHeight: 200),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: suggestions.length,
        separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
        itemBuilder: (context, index) {
          final loc = suggestions[index];
          return Material(
            color: Colors.transparent,
            child: ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              leading: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: isPickup ? const Color(0xFFECFDF5) : const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.location_on_rounded,
                  color: isPickup ? const Color(0xFF10B981) : const Color(0xFF2563EB),
                  size: 18,
                ),
              ),
              title: Text(
                loc.title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: Color(0xFF0F172A),
                ),
              ),
              subtitle: Text(
                loc.subtitle,
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF64748B),
                ),
              ),
              onTap: () async {
                double lat = loc.latitude;
                double lng = loc.longitude;
                if (lat == 0.0 || lng == 0.0) {
                  final coords = await _locationService.getPlaceCoordinates(
                    placeId: loc.placeId,
                    query: loc.title,
                  );
                  if (coords != null) {
                    lat = coords.latitude;
                    lng = coords.longitude;
                  }
                }
                if (isPickup) {
                  _setPickupLocation(loc.title, lat, lng, subtitle: loc.subtitle);
                } else {
                  _setDropLocation(loc.title, lat, lng, subtitle: loc.subtitle);
                }
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildQuickChip({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isHighlighted = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isHighlighted ? const Color(0xFFEEF2FF) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isHighlighted ? const Color(0xFF6366F1) : const Color(0xFFE2E8F0),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: const Color(0xFF4F46E5)),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isHighlighted ? const Color(0xFF4F46E5) : const Color(0xFF0F172A),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDestinationSkeleton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: List.generate(
          3,
          (index) => Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFF1F5F9)),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.history_rounded,
                    color: Color(0xFFCBD5E1),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 140,
                        height: 12,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: 90,
                        height: 10,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBookingCard(RideBookingData b) {
    String cleanDrop = b.dropAddress.trim();
    while (cleanDrop.startsWith(',') || cleanDrop.startsWith(' ')) {
      cleanDrop = cleanDrop.substring(1).trim();
    }
    String cleanPickup = b.pickupAddress.trim();
    while (cleanPickup.startsWith(',') || cleanPickup.startsWith(' ')) {
      cleanPickup = cleanPickup.substring(1).trim();
    }

    final vehicleName = b.vehicleTypeName ??
        (b.vehicleType == 10
            ? 'Bike'
            : b.vehicleType == 11
                ? 'Auto'
                : 'Car');

    IconData vehicleIcon = Icons.directions_car_filled_rounded;
    Color vehicleColor = const Color(0xFF2563EB);
    if (vehicleName.toLowerCase().contains('bike') || b.vehicleType == 10) {
      vehicleIcon = Icons.two_wheeler_rounded;
      vehicleColor = const Color(0xFF10B981);
    } else if (vehicleName.toLowerCase().contains('auto') || b.vehicleType == 11) {
      vehicleIcon = Icons.electric_rickshaw_rounded;
      vehicleColor = const Color(0xFF059669);
    }

    Color statusBg = const Color(0xFFFEF3C7);
    Color statusText = const Color(0xFFD97706);
    final sLower = b.status.toLowerCase();
    if (sLower.contains('driver') || sLower.contains('assigned')) {
      statusBg = const Color(0xFFDBEAFE);
      statusText = const Color(0xFF2563EB);
    } else if (sLower.contains('completed') || sLower.contains('finished')) {
      statusBg = const Color(0xFFD1FAE5);
      statusText = const Color(0xFF059669);
    } else if (sLower.contains('cancelled')) {
      statusBg = const Color(0xFFFEE2E2);
      statusText = const Color(0xFFDC2626);
    }

    String formattedDate = '';
    if (b.createdAt != null && b.createdAt!.isNotEmpty) {
      try {
        final dt = DateTime.parse(b.createdAt!).toLocal();
        formattedDate = DateFormat('dd MMM, hh:mm a').format(dt);
      } catch (_) {
        formattedDate = b.createdAt!;
      }
    }

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: () => _applyBookingRoute(b),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Row: Vehicle Icon, Vehicle Name, Booking ID, Date & Status Pill
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: vehicleColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(vehicleIcon, color: vehicleColor, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$vehicleName • #${b.id}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      if (formattedDate.isNotEmpty)
                        Text(
                          formattedDate,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF64748B),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      b.status.replaceAll('_', ' ').toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: statusText,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Route timeline: Pickup -> Drop
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: [
                      Container(
                        width: 9,
                        height: 9,
                        decoration: const BoxDecoration(
                          color: Color(0xFF10B981),
                          shape: BoxShape.circle,
                        ),
                      ),
                      Container(
                        width: 1.5,
                        height: 22,
                        color: const Color(0xFFCBD5E1),
                      ),
                      Container(
                        width: 9,
                        height: 9,
                        decoration: const BoxDecoration(
                          color: Color(0xFFEF4444),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          cleanPickup.isNotEmpty ? cleanPickup : 'Pickup Spot',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF334155),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          cleanDrop.isNotEmpty ? cleanDrop : 'Destination',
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
              const SizedBox(height: 12),
              const Divider(height: 1, color: Color(0xFFF1F5F9)),
              const SizedBox(height: 10),
              // Bottom action row: passengers / fare & Re-book button
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.people_outline_rounded, size: 14, color: Color(0xFF64748B)),
                      const SizedBox(width: 4),
                      Text(
                        '${b.numberOfPassengers} ${b.numberOfPassengers == 1 ? 'passenger' : 'passengers'}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (b.finalFare != null || b.estimatedFare != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          '•  ₹${(b.finalFare ?? b.estimatedFare)!.toStringAsFixed(0)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ],
                  ),
                  InkWell(
                    onTap: () => _applyBookingRoute(b),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF2FF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFC7D2FE)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(Icons.replay_rounded, size: 13, color: Color(0xFF4F46E5)),
                          SizedBox(width: 4),
                          Text(
                            'Use Route',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF4F46E5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}