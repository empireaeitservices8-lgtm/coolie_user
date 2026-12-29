import 'package:flutter/foundation.dart';
import 'package:cooli/features/ride/model/ride_model.dart';
import 'package:cooli/features/ride/repo/ride_repo.dart';
import 'package:cooli/providers/view_model.dart';
import 'package:cooli/services/session_manager.dart';

class RideViewModel extends ViewModel {
  final RideRepo _repo;

  RideViewModel({RideRepo? repo}) : _repo = repo ?? RideRepo() {
    _loadLoggedInUser();
    loadRideOptions();
  }

  int? _userId;
  int? get userId => _userId;

  void _loadLoggedInUser() async {
    _userId = await SessionManager().getLoggedInUserId();
    notifyListeners();
  }

  String _pickupLocation = '';
  String get pickupLocation => _pickupLocation;

  String _dropLocation = '';
  String get dropLocation => _dropLocation;

  double? _pickupLat;
  double? get pickupLat => _pickupLat;
  double? _pickupLng;
  double? get pickupLng => _pickupLng;

  double? _dropLat;
  double? get dropLat => _dropLat;
  double? _dropLng;
  double? get dropLng => _dropLng;

  List<RideOption> _rideOptions = [];
  List<RideOption> get rideOptions => _rideOptions;

  RideOption? _selectedOption;
  RideOption? get selectedOption => _selectedOption;

  DriverModel? _driver;
  DriverModel? get driver => _driver;

  int _userRating = 5;
  int get userRating => _userRating;

  void loadRideOptions() async {
    isLoading = true;
    _driver = null;
    notifyListeners();

    try {
      final live = await _repo.fetchVehicleTypes();
      _rideOptions = live;
      if (_rideOptions.isNotEmpty) {
        if (_selectedOption == null ||
            !_rideOptions.any((o) => o.id == _selectedOption!.id)) {
          _selectedOption = _rideOptions.firstWhere(
            (o) => o.name.toLowerCase() == 'car',
            orElse: () => _rideOptions.first,
          );
        }
      } else {
        _selectedOption = null;
      }
    } catch (_) {
      _rideOptions = [];
      _selectedOption = null;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  void setPickup(String location, {double? lat, double? lng}) {
    _pickupLocation = location;
    if (lat != null && lng != null) {
      _pickupLat = double.parse(lat.toStringAsFixed(6));
      _pickupLng = double.parse(lng.toStringAsFixed(6));
    }
    notifyListeners();
  }

  void setDrop(String location, {double? lat, double? lng}) {
    _dropLocation = location;
    if (lat != null && lng != null) {
      _dropLat = double.parse(lat.toStringAsFixed(6));
      _dropLng = double.parse(lng.toStringAsFixed(6));
    }
    notifyListeners();
  }

  bool _isCalculatingFare = false;
  bool get isCalculatingFare => _isCalculatingFare;

  RideCalculateFareResponse? _fareCalculationResponse;
  RideCalculateFareResponse? get fareCalculationResponse =>
      _fareCalculationResponse;

  double? _calculatedDistanceKm;
  double? get calculatedDistanceKm => _calculatedDistanceKm;

  void selectOption(RideOption option) {
    _selectedOption = option;
    notifyListeners();
    calculateFareForOption(option);
  }

  Future<void> calculateFareForOption(RideOption option) async {
    _isCalculatingFare = true;
    notifyListeners();

    final pAddress = _pickupLocation.isNotEmpty ? _pickupLocation : '';
    final dAddress = _dropLocation.isNotEmpty ? _dropLocation : '';
    final pLat = double.parse(_pickupLat!.toStringAsFixed(6));
    final pLng = double.parse(_pickupLng!.toStringAsFixed(6));
    final dLat = double.parse(_dropLat!.toStringAsFixed(6));
    final dLng = double.parse(_dropLng!.toStringAsFixed(6));
    final vId = int.tryParse(option.id);

    try {
      final res = await _repo.calculateFare(
        pickupAddress: pAddress,
        vehicleTypeId: vId!,
        pickupLatitude: pLat,
        pickupLongitude: pLng,
        dropAddress: dAddress,
        dropLatitude: dLat,
        dropLongitude: dLng,
      );

      if (res != null && res.estimates.isNotEmpty) {
        _fareCalculationResponse = res;
        _calculatedDistanceKm = res.distanceKm;

        final estimate = res.estimates.first;
        final updatedOption = option.copyWith(
          fare: estimate.estimatedFare,
          originalFare: (estimate.estimatedFare * 1.15).roundToDouble(),
          eta: '${estimate.estimatedTravelTime} min trip',
          fareEstimate: estimate,
        );

        final index = _rideOptions.indexWhere((o) => o.id == option.id);
        if (index != -1) {
          _rideOptions[index] = updatedOption;
        }
        if (_selectedOption?.id == option.id) {
          _selectedOption = updatedOption;
        }
      }
    } catch (e) {
      debugPrint('[RideViewModel] calculateFare error: $e');
    } finally {
      _isCalculatingFare = false;
      notifyListeners();
    }
  }

  bool _isLoadingJourneyRides = false;
  bool get isLoadingJourneyRides => _isLoadingJourneyRides;

  String? _journeyRidesError;
  String? get journeyRidesError => _journeyRidesError;

  List<RideOption> _journeyRideOptions = [];
  List<RideOption> get journeyRideOptions => _journeyRideOptions;

  /// Fetches active vehicles from GET /ride/vehicle-types/ and live fare
  /// estimates from POST /ride/calculate-fare/ for the selected journey.
  Future<void> loadJourneyRidesAndFares({
    required String pickupAddress,
    required double pickupLat,
    required double pickupLng,
    required String dropAddress,
    required double dropLat,
    required double dropLng,
    String? preferredVehicleName,
  }) async {
    _isLoadingJourneyRides = true;
    _journeyRidesError = null;
    _pickupLocation = pickupAddress;
    _pickupLat = double.parse(pickupLat.toStringAsFixed(6));
    _pickupLng = double.parse(pickupLng.toStringAsFixed(6));
    _dropLocation = dropAddress;
    _dropLat = double.parse(dropLat.toStringAsFixed(6));
    _dropLng = double.parse(dropLng.toStringAsFixed(6));
    notifyListeners();

    try {
      final vehicleResp = await _repo.fetchLiveVehicleTypes();
      if (vehicleResp.options.isEmpty) {
        _journeyRideOptions = [];
        _journeyRidesError =
            vehicleResp.error ?? 'No vehicles available for this journey.';
        return;
      }

      // Query /ride/calculate-fare/ for each active vehicle type in parallel
      final fareResponses = await Future.wait(
        vehicleResp.options.map((opt) async {
          final vId = int.tryParse(opt.id);
          if (vId == null) return null;
          return _repo.calculateFare(
            pickupAddress: pickupAddress,
            vehicleTypeId: vId,
            pickupLatitude: _pickupLat!,
            pickupLongitude: _pickupLng!,
            dropAddress: dropAddress,
            dropLatitude: _dropLat!,
            dropLongitude: _dropLng!,
          );
        }),
      );

      final Map<int, RideFareEstimate> estimateByVehicleId = {};
      double? resolvedDistanceKm;
      String? apiError;

      for (final res in fareResponses) {
        if (res == null) continue;
        if (res.error != null && res.error!.isNotEmpty) {
          apiError ??= res.error;
        }
        if (res.distanceKm > 0) {
          resolvedDistanceKm ??= res.distanceKm;
        }
        for (final est in res.estimates) {
          if (est.isActive && est.estimatedFare > 0) {
            estimateByVehicleId[est.vehicleTypeId] = est;
            if (est.distanceKm > 0) {
              resolvedDistanceKm ??= est.distanceKm;
            }
          }
        }
      }

      if (resolvedDistanceKm != null && resolvedDistanceKm > 0) {
        _calculatedDistanceKm = resolvedDistanceKm;
      }

      final List<RideOption> available = [];
      for (final opt in vehicleResp.options) {
        final vId = int.tryParse(opt.id);
        final est = vId != null ? estimateByVehicleId[vId] : null;
        if (est != null) {
          final etaText = est.estimatedTravelTime > 0
              ? '${est.estimatedTravelTime} min'
              : opt.eta;
          available.add(
            opt.copyWith(
              fare: est.estimatedFare,
              originalFare: est.surgeMultiplier > 1.0
                  ? (est.estimatedFare * est.surgeMultiplier)
                  : null,
              eta: etaText,
              fareEstimate: est,
            ),
          );
        } else {
          // Keep active vehicle types returned by GET /ride/vehicle-types/
          // even when /ride/calculate-fare/ has no pricing config for that ID.
          available.add(opt);
        }
      }

      if (available.isEmpty) {
        _journeyRideOptions = [];
        _journeyRidesError =
            apiError ?? 'No ride options are available for this route.';
        return;
      }

      _journeyRideOptions = available;
      _rideOptions = available;

      if (preferredVehicleName != null &&
          preferredVehicleName.trim().isNotEmpty) {
        final target = preferredVehicleName.trim().toLowerCase();
        final exact = available.where(
          (o) => o.name.trim().toLowerCase() == target,
        );
        if (exact.isNotEmpty) {
          _selectedOption = exact.first;
        } else {
          final partial = available.where((o) {
            final n = o.name.toLowerCase();
            return n.contains(target) || target.contains(n);
          });
          _selectedOption =
              partial.isNotEmpty ? partial.first : available.first;
        }
      } else if (_selectedOption == null ||
          !available.any((o) => o.id == _selectedOption!.id)) {
        _selectedOption = available.first;
      } else {
        _selectedOption = available.firstWhere(
          (o) => o.id == _selectedOption!.id,
          orElse: () => available.first,
        );
      }
    } catch (e) {
      debugPrint('[RideViewModel] loadJourneyRidesAndFares error: $e');
      _journeyRideOptions = [];
      _journeyRidesError =
          'Unable to fetch ride fares right now. Please try again.';
    } finally {
      _isLoadingJourneyRides = false;
      notifyListeners();
    }
  }

  void calculateFaresForAvailableOptions() {
    if (_selectedOption != null) {
      calculateFareForOption(_selectedOption!);
    } else if (_rideOptions.isNotEmpty) {
      calculateFareForOption(_rideOptions.first);
    }
  }

  void setRating(int rating) {
    _userRating = rating;
    notifyListeners();
  }

  bool _isCreatingBooking = false;
  bool get isCreatingBooking => _isCreatingBooking;

  RideBookingData? _latestBooking;
  RideBookingData? get latestBooking => _latestBooking;

  String? _bookingError;
  String? get bookingError => _bookingError;

  Future<RideBookingResponse?> createBooking(
    RideOption option, {
    int? customUserId,
    String? paymentMethod,
    String? pickupAddress,
    double? pickupLat,
    double? pickupLng,
    String? pickupInstructions,
    String? dropAddress,
    double? dropLat,
    double? dropLng,
    String? dropInstructions,
    int? numberOfPassengers,
    DateTime? scheduledPickupTime,
  }) async {
    if (_isCreatingBooking) {
      debugPrint(
          '[RideViewModel] createBooking is already in progress, avoiding duplicate call.');
      return null;
    }
    _isCreatingBooking = true;
    _bookingError = null;
    notifyListeners();

    try {
      // Get user ID from logged-in session
      final effectiveUserId = customUserId ??
          await SessionManager().getLoggedInUserId() ??
          _userId ??
          1;
      _userId = effectiveUserId;
      debugPrint(
          '[RideViewModel] Creating ride booking for logged-in User ID: $effectiveUserId');

      String formatCoord(double val) => val.toStringAsFixed(6);

      final effectivePickupAddress =
          (pickupAddress != null && pickupAddress.trim().isNotEmpty)
              ? pickupAddress.trim()
              : _pickupLocation;
      final effectiveDropAddress =
          (dropAddress != null && dropAddress.trim().isNotEmpty)
              ? dropAddress.trim()
              : _dropLocation;
      final effectivePickupLat = pickupLat ?? _pickupLat ?? 12.9716;
      final effectivePickupLng = pickupLng ?? _pickupLng ?? 77.5946;
      final effectiveDropLat = dropLat ?? _dropLat ?? 0.0;
      final effectiveDropLng = dropLng ?? _dropLng ?? 0.0;

      final payload = <String, dynamic>{
        'user': effectiveUserId,
        'vehicle_type': int.tryParse(option.id) ?? 10,
        'pickup_address': effectivePickupAddress,
        'pickup_latitude': formatCoord(effectivePickupLat),
        'pickup_longitude': formatCoord(effectivePickupLng),
        'pickup_instructions': pickupInstructions ?? '',
        'drop_address': effectiveDropAddress,
        'drop_latitude': formatCoord(effectiveDropLat),
        'drop_longitude': formatCoord(effectiveDropLng),
        'drop_instructions': dropInstructions ?? '',
        'number_of_passengers':
            numberOfPassengers ?? int.tryParse(option.capacity) ?? 1,
        if (scheduledPickupTime != null)
          'scheduled_pickup_time': scheduledPickupTime.toIso8601String(),
      };

      debugPrint(
          '[RideViewModel] Calling createRideBooking with payload: $payload');
      final response = await _repo.createRideBooking(payload);
      if (response != null && response.booking != null) {
        _latestBooking = response.booking;
        setCachedActiveRide(response.booking);
        debugPrint(
            '[RideViewModel] Booking created successfully: ID=${response.booking!.id}');
        return response;
      } else {
        _bookingError =
            response?.message ?? response?.error ?? 'Failed to create booking';
        return response;
      }
    } catch (e) {
      debugPrint('[RideViewModel] createBooking error: $e');
      _bookingError = e.toString();
      return null;
    } finally {
      _isCreatingBooking = false;
      notifyListeners();
    }
  }

  static const Set<String> _terminalRideStatuses = {
    'completed',
    'cancelled',
    'canceled',
    'rejected',
    'failed',
    'expired',
    'delivered',
  };

  static RideBookingData? _cachedActiveRide;
  static RideBookingData? get cachedActiveRide => _cachedActiveRide;

  static bool _isTerminalStatus(String raw) {
    final st = raw.toLowerCase().trim();
    return _terminalRideStatuses.contains(st) ||
        st.contains('cancel') ||
        st.contains('complet') ||
        st.contains('deliver');
  }

  static void setCachedActiveRide(RideBookingData? booking) {
    if (booking == null) {
      _cachedActiveRide = null;
      return;
    }
    _cachedActiveRide = _isTerminalStatus(booking.status) ? null : booking;
  }

  List<RideBookingData> _rideBookings = [];
  List<RideBookingData> get rideBookings => _rideBookings;

  bool _isLoadingBookings = false;
  bool get isLoadingBookings => _isLoadingBookings;

  String _rideFilter = 'All'; // 'All', 'Active', 'Assigned', 'Completed'
  String get rideFilter => _rideFilter;

  List<RideBookingData> get filteredRideBookings {
    if (_rideFilter == 'Active') {
      return _rideBookings.where((r) {
        final st = r.status.toLowerCase();
        return st == 'pending' || st == 'in_progress' || st == 'started';
      }).toList();
    } else if (_rideFilter == 'Assigned') {
      return _rideBookings.where((r) {
        final st = r.status.toLowerCase();
        return st == 'driver_assigned' ||
            (r.driverName != null && r.driverName!.isNotEmpty);
      }).toList();
    } else if (_rideFilter == 'Completed') {
      return _rideBookings
          .where((r) => r.status.toLowerCase() == 'completed')
          .toList();
    }
    return _rideBookings;
  }

  void setRideFilter(String filter) {
    _rideFilter = filter;
    notifyListeners();
  }

  Future<RideBookingData?> fetchRideBookingDetails(int bookingId) async {
    try {
      final booking = await _repo.fetchRideBookingDetails(bookingId);
      if (booking != null) {
        _latestBooking = booking;
        notifyListeners();
      }
      return booking;
    } catch (e) {
      debugPrint('[RideViewModel] fetchRideBookingDetails error: $e');
      return null;
    }
  }

  Future<List<RideBookingData>> fetchUserRideBookings({int? userId}) async {
    _isLoadingBookings = true;
    notifyListeners();

    try {
      final targetUserId =
          userId ?? await SessionManager().getLoggedInUserId() ?? 1;
      _userId = targetUserId;
      final list = await _repo.fetchRideBookings(userId: targetUserId);
      _rideBookings = list;
      final sorted = List<RideBookingData>.from(list)
        ..sort((a, b) {
          final dtA = DateTime.tryParse(a.createdAt ?? '');
          final dtB = DateTime.tryParse(b.createdAt ?? '');
          if (dtA != null && dtB != null) {
            return dtB.compareTo(dtA);
          }
          return b.id.compareTo(a.id);
        });
      final newest = sorted.isNotEmpty ? sorted.first : null;
      _cachedActiveRide =
          (newest != null && !_isTerminalStatus(newest.status)) ? newest : null;
      return list;
    } catch (e) {
      debugPrint('[RideViewModel] fetchUserRideBookings error: $e');
      return [];
    } finally {
      _isLoadingBookings = false;
      notifyListeners();
    }
  }
}
