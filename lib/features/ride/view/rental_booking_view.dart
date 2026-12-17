import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import 'package:cooli/features/ride/model/ride_model.dart';
import 'package:cooli/features/ride/repo/ride_repo.dart';
import 'package:cooli/features/ride/service/ride_location_service.dart';
import 'package:cooli/features/ride/view/ride_map_picker_view.dart';
import 'package:cooli/services/session_manager.dart';
import 'package:cooli/utils/colors.dart';

class RentalBookingView extends StatefulWidget {
  static const String routeName = '/ride-booking/rental';

  const RentalBookingView({super.key});

  @override
  State<RentalBookingView> createState() => _RentalBookingViewState();
}

class _RentalBookingViewState extends State<RentalBookingView> {
  final AppColors _colors = AppColors();
  final RideRepo _rideRepo = RideRepo();
  final RideLocationService _locationService = RideLocationService();

  int _step = 0;
  int _days = 1;
  bool _leaveLater = false;
  bool _loadingOptions = true;
  bool _booking = false;
  bool _locatingPickup = false;
  bool _routeArgumentsRead = false;
  DateTime? _scheduledAt;
  List<RideOption> _rentalOptions = [];
  RideOption? _selectedOption;
  String? _optionsError;
  String? _bookingError;
  RideBookingResponse? _bookingResponse;
  String _pickupAddress = '';
  double? _pickupLat;
  double? _pickupLng;
  GoogleMapController? _optionsMapController;
  Timer? _ownerAcceptTimer;
  int _waitingSecondsLeft = 5;

  static const int _maximumDays = 12;
  static const double _dailyRate = 500.0;
  static const int _includedKmPerDay = 100;
  static const String _fallbackOwnerPhone = '+91 98765 43210';

  @override
  void initState() {
    super.initState();
    _loadRentalOptions();
  }

  @override
  void dispose() {
    _ownerAcceptTimer?.cancel();
    _optionsMapController?.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_routeArgumentsRead) return;
    _routeArgumentsRead = true;

    final arguments = ModalRoute.of(context)?.settings.arguments;
    if (arguments is Map && arguments['scheduledTime'] is DateTime) {
      _scheduledAt = arguments['scheduledTime'] as DateTime;
      _leaveLater = _scheduledAt!.isAfter(DateTime.now());
    }
  }

  Future<void> _loadRentalOptions() async {
    setState(() {
      _loadingOptions = true;
      _optionsError = null;
    });

    final result = await _rideRepo.fetchLiveVehicleTypes();
    if (!mounted) return;

    final sourceOptions = result.options;

    final explicitRentals = sourceOptions
        .where(
          (option) => option.name.toLowerCase().contains('rental'),
        )
        .toList();

    final List<RideOption> rentals;
    if (explicitRentals.isNotEmpty) {
      rentals = explicitRentals;
    } else {
      // Use active backend car-tier vehicles for hourly rental packages
      // while preserving their real backend vehicle_type IDs and API fares.
      final carClass = sourceOptions.where((option) {
        final lower = option.name.toLowerCase();
        return !lower.contains('bike') && !lower.contains('auto');
      }).toList();

      rentals = carClass.isNotEmpty ? carClass : sourceOptions;
    }

    setState(() {
      _rentalOptions = rentals;
      _selectedOption = rentals.isEmpty ? null : rentals.first;
      _optionsError = rentals.isEmpty
          ? (result.error ??
              'No rental options are available in your area right now.')
          : null;
      _loadingOptions = false;
    });
  }

  Future<void> _choosePickup() async {
    final result = await Navigator.push<Object?>(
      context,
      MaterialPageRoute(
        builder: (_) => RideMapPickerView(
          isPickup: true,
          singleLocationOnly: true,
          initialAddress:
              _pickupAddress.isEmpty ? null : _pickupAddress,
          initialLat: _pickupLat,
          initialLng: _pickupLng,
        ),
      ),
    );
    if (!mounted || result == null) return;

    final LocationResult? pickup = result is RideMapSelectionResult
        ? result.pickup
        : (result is LocationResult ? result : null);
    if (pickup == null ||
        pickup.title.trim().isEmpty ||
        pickup.latitude == 0 ||
        pickup.longitude == 0) {
      setState(() => _bookingError =
          'Choose a valid pickup point before confirming your rental.');
      return;
    }
    setState(() {
      _pickupAddress = pickup.fullAddress;
      _pickupLat = pickup.latitude;
      _pickupLng = pickup.longitude;
      _bookingError = null;
    });
    _optionsMapController?.animateCamera(
      CameraUpdate.newLatLngZoom(LatLng(pickup.latitude, pickup.longitude), 15),
    );
  }

  Future<void> _loadCurrentPickup() async {
    if (_pickupLat != null && _pickupLng != null) return;
    setState(() => _locatingPickup = true);
    final location = await _locationService.getCurrentClientLocation();
    if (!mounted) return;
    setState(() {
      _locatingPickup = false;
      if (location != null &&
          location.latitude != 0 &&
          location.longitude != 0) {
        _pickupAddress = location.fullAddress;
        _pickupLat = location.latitude;
        _pickupLng = location.longitude;
        _bookingError = null;
      } else {
        _bookingError =
            'Current location unavailable. Choose a pickup point on the map.';
      }
    });
  }

  Future<void> _selectSchedule() async {
    final now = DateTime.now();
    final initial = _scheduledAt != null && _scheduledAt!.isAfter(now)
        ? _scheduledAt!
        : now.add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 1),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: _colors.colorBlack,
              ),
        ),
        child: child!,
      ),
    );
    if (!mounted || date == null) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: _colors.colorBlack,
              ),
        ),
        child: child!,
      ),
    );
    if (!mounted || time == null) return;

    final scheduled = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (!scheduled.isAfter(now)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a pickup time in the future.')),
      );
      return;
    }
    setState(() {
      _scheduledAt = scheduled;
      _leaveLater = true;
    });
  }

  Future<void> _selectPickupOnMap(LatLng position) async {
    final location = await _locationService.reverseGeocode(
      position.latitude,
      position.longitude,
    );
    if (!mounted) return;
    if (location == null || location.fullAddress.trim().isEmpty) {
      setState(() => _bookingError =
          'Unable to identify this pickup point. Please choose another spot.');
      return;
    }
    setState(() {
      _pickupAddress = location.fullAddress;
      _pickupLat = position.latitude;
      _pickupLng = position.longitude;
      _bookingError = null;
    });
  }

  Future<void> _confirmBooking() async {
    final option = _selectedOption;
    if (option == null) {
      setState(() => _bookingError = 'Select an available rental option.');
      return;
    }
    if (_pickupAddress.trim().isEmpty ||
        _pickupLat == null ||
        _pickupLng == null) {
      setState(() =>
          _bookingError = 'Choose a pickup location to continue.');
      return;
    }
    final vehicleTypeId = int.tryParse(option.id);
    if (vehicleTypeId == null) {
      setState(() => _bookingError =
          'This rental option has an invalid vehicle type. Please choose another option.');
      return;
    }

    setState(() {
      _booking = true;
      _bookingError = null;
    });
    try {
      final userId = await SessionManager().getLoggedInUserId();
      if (userId == null || userId <= 0) {
        throw Exception('Please sign in again before confirming your rental.');
      }

      final booking = await _rideRepo.createRideBooking({
        'user': userId,
        'vehicle_type': vehicleTypeId,
        'pickup_address': _pickupAddress,
        'pickup_latitude': _pickupLat,
        'pickup_longitude': _pickupLng,
        'drop_address': _pickupAddress,
        'drop_latitude': _pickupLat,
        'drop_longitude': _pickupLng,
        'number_of_passengers': int.tryParse(option.capacity) ?? 1,
        if (_leaveLater && _scheduledAt != null)
          'scheduled_pickup_time': _scheduledAt!.toIso8601String(),
      });

      if (!mounted) return;
      if (booking == null || !booking.success) {
        setState(() {
          _bookingError = booking?.error ??
              booking?.message ??
              'Unable to confirm your rental. Please try again.';
          _booking = false;
        });
        return;
      }
      setState(() {
        _bookingResponse = booking;
        _booking = false;
        _waitingSecondsLeft = 5;
        _step = 4;
      });
      _startOwnerAcceptTimer();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _bookingError =
            error.toString().replaceFirst('Exception: ', '').trim();
        _booking = false;
      });
    }
  }

  void _startOwnerAcceptTimer() {
    _ownerAcceptTimer?.cancel();
    _ownerAcceptTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_waitingSecondsLeft <= 1) {
        timer.cancel();
        setState(() {
          _waitingSecondsLeft = 0;
          _step = 5;
        });
      } else {
        setState(() {
          _waitingSecondsLeft--;
        });
      }
    });
  }

  double get _totalPrice => _dailyRate * _days;

  String _money(double amount) => '₹${amount.toStringAsFixed(2)}';

  void _continue() {
    if (_step == 0) {
      setState(() => _step = 1);
      return;
    }
    if (_step == 1) {
      if (_loadingOptions) return;
      if (_rentalOptions.isEmpty) {
        setState(() => _bookingError =
            _optionsError ?? 'No rental options are currently available.');
        return;
      }
      setState(() {
        _bookingError = null;
        _step = 2;
      });
      _loadCurrentPickup();
      return;
    }
    if (_step == 2) {
      if (_selectedOption == null) {
        setState(() => _bookingError = 'Select a rental option to continue.');
        return;
      }
      setState(() {
        _bookingError = null;
        _step = 3;
      });
      return;
    }
    if (_step == 3) {
      _confirmBooking();
    }
  }

  void _goBack() {
    if (_step > 0 && _step < 4) {
      setState(() {
        _step--;
        _bookingError = null;
      });
      return;
    }
    Navigator.maybePop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _colors.colorWhite,
      appBar: _step == 1
          ? AppBar(
              backgroundColor: _colors.colorWhite,
              elevation: 0,
              leading: IconButton(
                onPressed: _goBack,
                icon: const Icon(Icons.arrow_back, color: Colors.black),
              ),
            )
          : null,
      body: SafeArea(
        top: _step != 1 && _step != 2,
        child: Column(
          children: [
            if (_step == 3) _Header(onBack: _goBack),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: switch (_step) {
                  0 => _buildIntro(),
                  1 => _buildDuration(),
                  2 => _buildOptions(),
                  3 => _buildReview(),
                  4 => _buildWaitingForOwner(),
                  _ => _buildConfirmation(),
                },
              ),
            ),
            if (_step != 2 && _step != 4 && _step != 5) _buildBottomAction(),
          ],
        ),
      ),
    );
  }

  Widget _buildIntro() {
    return Column(
      key: const ValueKey('rental-intro'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 5,
          child: Stack(
            children: [
              Container(
                width: double.infinity,
                color: _colors.colorEDF2FF,
                child: const Center(
                  child: Icon(
                    Icons.location_city_rounded,
                    color: Color(0xFFD4E1F7),
                    size: 190,
                  ),
                ),
              ),
              Positioned(
                left: 12,
                top: 12,
                child: _BackButton(onPressed: _goBack),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Image.asset(
                    'assets/images/ride_vehicle_rental.png',
                    height: 190,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          flex: 6,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 12, 28, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Coolie Rentals',
                    style: TextStyle(
                      fontSize: 38,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.6,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                _BenefitRow(
                  icon: Icons.hourglass_bottom_rounded,
                  text: 'Keep a car and driver for up to 12 days',
                ),
                const Divider(height: 1, indent: 50),
                _BenefitRow(
                  icon: Icons.business_center_rounded,
                  text: 'Ideal for meetings, travel and multiple stops',
                ),
                const Divider(height: 1, indent: 50),
                _BenefitRow(
                  icon: Icons.back_hand_rounded,
                  text: 'Make as many stops as you need',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDuration() {
    return Column(
      key: const ValueKey('rental-duration'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 0),
          child: Text(
            'How many days do you need?',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: _colors.colorBlack,
                ),
          ),
        ),
        const SizedBox(height: 64),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _RoundControl(
                icon: Icons.remove,
                enabled: _days > 1,
                onPressed: () => setState(() => _days--),
              ),
              Column(
                children: [
                  Text(
                    '$_days ${_days == 1 ? 'day' : 'days'}',
                    style: const TextStyle(
                      fontSize: 44,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.4,
                    ),
                  ),
                  Text(
                    '${_includedKmPerDay * _days} km included',
                    style: TextStyle(
                      fontSize: 18,
                      color: _colors.color666666,
                    ),
                  ),
                ],
              ),
              _RoundControl(
                icon: Icons.add,
                enabled: _days < _maximumDays,
                onPressed: () => setState(() => _days++),
              ),
            ],
          ),
        ),
        const SizedBox(height: 58),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Row(
            children: List.generate(_maximumDays, (index) {
              return Expanded(
                child: Container(
                  height: 5,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: index < _days
                        ? _colors.colorBlack
                        : _colors.colorD4D4D4,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 54),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Wrap(
            spacing: 12,
            children: [
              _ChoicePill(
                label: 'Leave now',
                selected: !_leaveLater,
                onTap: () => setState(() {
                  _leaveLater = false;
                  _scheduledAt = null;
                }),
              ),
              _ChoicePill(
                label: _leaveLater && _scheduledAt != null
                    ? DateFormat('MMM d, h:mm a').format(_scheduledAt!)
                    : 'Leave later',
                selected: _leaveLater,
                onTap: _selectSchedule,
              ),
            ],
          ),
        ),
        const Spacer(),
        Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: _colors.colorD4D4D4, width: 2),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(28, 14, 28, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Starting at', style: TextStyle(fontSize: 20)),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _money(_dailyRate * _days),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${_money(_dailyRate)}/day',
                    style: TextStyle(
                      color: _colors.color666666,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _shortPickupTitle() {
    if (_pickupAddress.trim().isEmpty) return 'Select pickup';
    final parts = _pickupAddress
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);
    return parts.isNotEmpty ? parts.first : _pickupAddress.trim();
  }

  String _extractEtaMinutes(String? eta) {
    if (eta == null || eta.trim().isEmpty) return '6';
    final match = RegExp(r'\d+').firstMatch(eta);
    return match?.group(0) ?? '6';
  }

  Widget _buildOptions() {
    final pickupLat = _pickupLat;
    final pickupLng = _pickupLng;
    final hasPickup = pickupLat != null && pickupLng != null;
    final mapHeight = MediaQuery.of(context).size.height * 0.30;
    final etaMinutes = _extractEtaMinutes(_selectedOption?.eta);

    return Column(
      key: const ValueKey('rental-options'),
      children: [
        // 1. Top 30% Map Section
        SizedBox(
          height: mapHeight,
          width: double.infinity,
          child: Stack(
            children: [
              if (hasPickup)
                Positioned.fill(
                  child: GoogleMap(
                    initialCameraPosition: CameraPosition(
                      target: LatLng(pickupLat, pickupLng),
                      zoom: 15,
                    ),
                    onMapCreated: (controller) {
                      _optionsMapController = controller;
                    },
                    myLocationEnabled: true,
                    myLocationButtonEnabled: false,
                    zoomControlsEnabled: false,
                    mapToolbarEnabled: false,
                    markers: {
                      Marker(
                        markerId: const MarkerId('rental-pickup'),
                        position: LatLng(pickupLat, pickupLng),
                      ),
                    },
                    onTap: _selectPickupOnMap,
                  ),
                )
              else
                Container(
                  color: _colors.colorEDF2FF,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _locatingPickup
                            ? const CircularProgressIndicator()
                            : Icon(
                                Icons.location_on,
                                color: _colors.color3C3F4E,
                                size: 36,
                              ),
                        const SizedBox(height: 6),
                        Text(
                          _locatingPickup
                              ? 'Finding your pickup location…'
                              : 'Choose a pickup location',
                          style: TextStyle(color: _colors.color666666),
                        ),
                      ],
                    ),
                  ),
                ),

              // Floating Back Button at top-left
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.only(left: 14, top: 10),
                  child: _BackButton(onPressed: _goBack),
                ),
              ),

              // Pickup Callout Pill matching reference image (ETA box + Pickup address + arrow)
              Positioned(
                right: 16,
                bottom: 18,
                child: Material(
                  color: _colors.colorWhite,
                  borderRadius: BorderRadius.circular(8),
                  elevation: 4,
                  shadowColor: Colors.black.withValues(alpha: 0.18),
                  child: InkWell(
                    onTap: _choosePickup,
                    borderRadius: BorderRadius.circular(8),
                    child: IntrinsicHeight(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: _colors.colorBlack,
                              borderRadius: const BorderRadius.horizontal(
                                left: Radius.circular(8),
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  etaMinutes,
                                  style: TextStyle(
                                    color: _colors.colorWhite,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    height: 1.0,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'MIN',
                                  style: TextStyle(
                                    color: _colors.colorWhite,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 160),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    'Pickup',
                                    style: TextStyle(
                                      color: _colors.colorBlack,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    _shortPickupTitle(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: _colors.color666666,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Icon(
                              Icons.chevron_right,
                              size: 18,
                              color: _colors.colorBlack,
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

        // 2. Remaining 70% Area: Rental Vehicles & Rates Sheet
        Expanded(
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: _colors.colorWhite,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 14,
                  offset: const Offset(0, -3),
                ),
              ],
            ),
            child: Column(
              children: [
                // Drag Handle + Info Header Row
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                  child: Column(
                    children: [
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: _colors.colorD4D4D4,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.trending_up,
                            size: 18,
                            color: _colors.color666666,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Available rental rides',
                            style: TextStyle(
                              color: _colors.color666666,
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.info_outline,
                            size: 16,
                            color: _colors.color666666,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: _colors.colorEBEBEB),

                // Scrollable Rental Vehicles List
                Expanded(
                  child: _loadingOptions
                      ? const Center(child: CircularProgressIndicator())
                      : _rentalOptions.isEmpty
                          ? _EmptyRentals(
                              message: _optionsError ??
                                  'No rental options are available right now.',
                              onRetry: _loadRentalOptions,
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                              itemCount: _rentalOptions.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final option = _rentalOptions[index];
                                return _RentalOptionTile(
                                  option: option,
                                  selected: _selectedOption?.id == option.id,
                                  dailyRate: _money(_dailyRate),
                                  estimatedPrice: _money(_dailyRate * _days),
                                  arrival: option.eta,
                                  includedKm: _includedKmPerDay * _days,
                                  onTap: () => setState(() {
                                    _selectedOption = option;
                                    _bookingError = null;
                                  }),
                                );
                              },
                            ),
                ),

                if (_bookingError != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                    child: _InlineError(message: _bookingError!),
                  ),

                // Pinned Payment Row + Choose Vehicle Button
                Container(
                  decoration: BoxDecoration(
                    color: _colors.colorWhite,
                    border: Border(
                      top: BorderSide(color: _colors.colorEBEBEB),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Material(
                        color: Colors.transparent,
                        child: ListTile(
                          leading: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE7F4D6),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: const Icon(
                              Icons.payments_outlined,
                              color: Color(0xFF53802C),
                            ),
                          ),
                          title: const Text(
                            'Cash',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          trailing: Icon(
                            Icons.chevron_right,
                            color: _colors.color666666,
                          ),
                          onTap: () => _showPaymentInfo(),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                        child: _ActionButton(
                          label: _selectedOption == null
                              ? 'Choose a rental'
                              : 'Choose ${_selectedOption!.name}',
                          onPressed: _selectedOption == null
                              ? null
                              : () => setState(() {
                                    _step = 3;
                                    _bookingError = null;
                                  }),
                        ),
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
  }

  Widget _buildReview() {
    return ListView(
      key: const ValueKey('rental-review'),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      children: [
        const Text(
          'Review your rental',
          style: TextStyle(
            fontSize: 27,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 22),
        _ReviewCard(
          title: _selectedOption?.name ?? 'Rental vehicle',
          icon: Icons.directions_car_filled_rounded,
          rows: [
            _ReviewRow('Duration', '$_days ${_days == 1 ? 'day' : 'days'}'),
            _ReviewRow('Included distance', '${_includedKmPerDay * _days} km'),
            _ReviewRow(
              'Pickup time',
              _leaveLater && _scheduledAt != null
                  ? DateFormat('EEE, d MMM • h:mm a').format(_scheduledAt!)
                  : 'Leave now',
            ),
          ],
        ),
        const SizedBox(height: 14),
        _ReviewCard(
          title: 'Pickup',
          icon: Icons.place_outlined,
          rows: [
            _ReviewRow(
              'Location',
              _pickupAddress.isEmpty
                  ? 'Pickup location is required'
                  : _pickupAddress,
            ),
          ],
          trailing: TextButton(
            onPressed: _choosePickup,
            child: const Text('Change'),
          ),
        ),
        const SizedBox(height: 14),
        _ReviewCard(
          title: 'Payment',
          icon: Icons.payments_outlined,
          rows: const [_ReviewRow('Method', 'Cash')],
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _colors.colorF5F5F5,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              _PriceRow(
                label:
                    '${_money(_dailyRate)} × $_days ${_days == 1 ? 'day' : 'days'}',
                value: _money(_totalPrice),
              ),
              const Divider(height: 24),
              _PriceRow(
                label: 'Starting estimate',
                value: _money(_totalPrice),
                bold: true,
              ),
              const SizedBox(height: 8),
              Text(
                'Final charges may vary based on the rental terms.',
                style: TextStyle(
                  color: _colors.color666666,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        if (_bookingError != null) ...[
          const SizedBox(height: 12),
          _InlineError(message: _bookingError!),
        ],
      ],
    );
  }

  Widget _buildWaitingForOwner() {
    final booking = _bookingResponse?.booking;
    return Center(
      key: const ValueKey('rental-waiting-owner'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 96,
              height: 96,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 96,
                    height: 96,
                    child: CircularProgressIndicator(
                      strokeWidth: 4,
                      backgroundColor: _colors.colorEDF2FF,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        _colors.colorBlack,
                      ),
                    ),
                  ),
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: _colors.colorEDF2FF,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.car_rental_rounded,
                      color: _colors.colorBlack,
                      size: 36,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),
            const Text(
              'Waiting for rental owner',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Text(
              'Your request has been sent. Waiting for the rental owner to accept your booking…',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _colors.color666666,
                fontSize: 15,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: _colors.colorF5F5F5,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Confirming in $_waitingSecondsLeft ${_waitingSecondsLeft == 1 ? 'second' : 'seconds'}…',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _colors.colorF5F5F5,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  if (booking != null && booking.id > 0) ...[
                    Text(
                      'Booking #${booking.id}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  Text(
                    '${_selectedOption?.name ?? 'Rental'} • $_days ${_days == 1 ? 'day' : 'days'} • ${_money(_totalPrice)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _pickupAddress,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _colors.color666666,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConfirmation() {
    final booking = _bookingResponse?.booking;
    final ownerName =
        (booking?.driverName != null && booking!.driverName!.trim().isNotEmpty)
            ? booking.driverName!.trim()
            : 'Rental Owner';
    final ownerPhone = (booking?.driverMobile != null &&
            booking!.driverMobile!.trim().isNotEmpty)
        ? booking.driverMobile!.trim()
        : _fallbackOwnerPhone;

    return Center(
      key: const ValueKey('rental-confirmation'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: const BoxDecoration(
                color: Color(0xFFE7F4D6),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: Color(0xFF53802C),
                size: 52,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Rental confirmed!',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Text(
              _bookingResponse?.message.isNotEmpty == true
                  ? _bookingResponse!.message
                  : 'Your rental booking has been accepted by the owner.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _colors.color666666, fontSize: 16),
            ),
            if (booking != null && booking.id > 0) ...[
              const SizedBox(height: 16),
              Text(
                'Booking #${booking.id}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
            const SizedBox(height: 18),
            Text(
              '${_selectedOption?.name ?? 'Rental'} • $_days ${_days == 1 ? 'day' : 'days'} • ${_money(_totalPrice)}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              _pickupAddress,
              textAlign: TextAlign.center,
              style: TextStyle(color: _colors.color666666),
            ),
            const SizedBox(height: 22),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: _colors.colorF5F5F5,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(
                      color: Color(0xFFE7F4D6),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.phone_in_talk_rounded,
                      color: Color(0xFF53802C),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ownerName,
                          style: TextStyle(
                            color: _colors.color666666,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          ownerPhone,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy phone number',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: ownerPhone));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Owner phone number copied'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 19),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            _ActionButton(
              label: 'Done',
              onPressed: () => Navigator.popUntil(
                context,
                (route) => route.settings.name == '/ride-vehicle-selection' ||
                    route.isFirst,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomAction() {
    final label = switch (_step) {
      0 => 'Get started',
      1 => 'Choose a ride',
      2 => 'Continue',
      _ => _booking ? 'Confirming…' : 'Confirm rental',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
      child: _ActionButton(
        label: label,
        loading: _booking || (_step == 1 && _loadingOptions),
        onPressed: _booking || (_step == 1 && _loadingOptions)
            ? null
            : _continue,
      ),
    );
  }

  void _showPaymentInfo() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _colors.colorWhite,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Payment method',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Material(
                color: Colors.transparent,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.payments_outlined),
                  title: const Text('Cash'),
                  subtitle: const Text('Pay the driver after your ride.'),
                  trailing: const Icon(Icons.check_circle, color: Colors.black),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final VoidCallback onBack;

  const _Header({required this.onBack});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 58,
        child: Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back, color: Colors.black),
          ),
        ),
      );
}

class _BackButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _BackButton({required this.onPressed});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 2,
        child: IconButton(
          onPressed: onPressed,
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          tooltip: 'Back',
        ),
      );
}

class _BenefitRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _BenefitRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            SizedBox(width: 50, child: Icon(icon, size: 24)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(fontSize: 16, height: 1.35),
              ),
            ),
          ],
        ),
      );
}

class _RoundControl extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onPressed;

  const _RoundControl({
    required this.icon,
    required this.enabled,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => Material(
        color: enabled ? const Color(0xFFF5F5F5) : const Color(0xFFEEEEEE),
        shape: const CircleBorder(),
        child: IconButton(
          onPressed: enabled ? onPressed : null,
          icon: Icon(icon, color: enabled ? Colors.black : Colors.grey),
          iconSize: 26,
        ),
      );
}

class _ChoicePill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ChoicePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: Colors.black,
        backgroundColor: const Color(0xFFF5F5F5),
        labelStyle: TextStyle(
          color: selected ? Colors.white : Colors.black,
          fontWeight: FontWeight.w600,
        ),
        showCheckmark: false,
        side: BorderSide.none,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      );
}

class _RentalOptionTile extends StatelessWidget {
  final RideOption option;
  final bool selected;
  final String dailyRate;
  final String estimatedPrice;
  final String? arrival;
  final int includedKm;
  final VoidCallback onTap;

  const _RentalOptionTile({
    required this.option,
    required this.selected,
    required this.dailyRate,
    required this.estimatedPrice,
    required this.arrival,
    required this.includedKm,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = selected ? Colors.black : Colors.transparent;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: borderColor, width: selected ? 2 : 1),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 82,
              height: 66,
              child: Image.asset(
                option.imageAsset,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.directions_car_filled_rounded,
                  size: 48,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    option.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (arrival != null && arrival!.trim().isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(arrival!, style: const TextStyle(fontSize: 14)),
                  ],
                  const SizedBox(height: 5),
                  Text(
                    '$includedKm kilometers included',
                    style: TextStyle(
                      color: Colors.grey.shade700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  estimatedPrice,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '$dailyRate/day',
                  style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyRentals extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _EmptyRentals({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.car_rental_outlined, size: 44),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              TextButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ),
        ),
      );
}

class _ReviewCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<_ReviewRow> rows;
  final Widget? trailing;

  const _ReviewCard({
    required this.title,
    required this.icon,
    required this.rows,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE6E3E3)),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Icon(icon, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 12),
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 120,
                      child: Text(
                        row.label,
                        style: TextStyle(color: Colors.grey.shade700),
                      ),
                    ),
                    Expanded(child: Text(row.value)),
                  ],
                ),
              ),
          ],
        ),
      );
}

class _ReviewRow {
  final String label;
  final String value;

  const _ReviewRow(this.label, this.value);
}

class _PriceRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;

  const _PriceRow({
    required this.label,
    required this.value,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: bold ? FontWeight.w700 : FontWeight.normal,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: bold ? FontWeight.w700 : FontWeight.normal,
            ),
          ),
        ],
      );
}

class _InlineError extends StatelessWidget {
  final String message;

  const _InlineError({required this.message});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFEEEE),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          message,
          style: const TextStyle(color: Color(0xFFB3261E)),
        ),
      );
}

class _ActionButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  const _ActionButton({
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        height: 58,
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            disabledBackgroundColor: Colors.black,
            disabledForegroundColor: Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: loading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
      );
}
