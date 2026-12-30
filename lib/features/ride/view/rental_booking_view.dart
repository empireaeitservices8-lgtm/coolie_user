import 'dart:async';
import 'package:cooli/features/ride/model/rental_model.dart';
import 'package:cooli/features/ride/repo/rental_repo.dart';
import 'package:cooli/features/ride/service/ride_location_service.dart';
import 'package:cooli/features/ride/view/my_rental_bookings_view.dart';
import 'package:cooli/features/ride/view/rental_booking_detail_view.dart';
import 'package:cooli/features/ride/view/ride_map_picker_view.dart';
import 'package:cooli/services/session_manager.dart';
import 'package:cooli/utils/colors.dart';
import 'package:cooli/utils/cooli_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

class RentalBookingView extends StatefulWidget {
  static const String routeName = '/ride-booking/rental';

  const RentalBookingView({super.key});

  @override
  State<RentalBookingView> createState() => _RentalBookingViewState();
}

class _RentalBookingViewState extends State<RentalBookingView> {
  final AppColors _colors = AppColors();
  final RentalRepo _rentalRepo = RentalRepo();
  final RideLocationService _locationService = RideLocationService();

  final TextEditingController _pickupController = TextEditingController();
  final TextEditingController _dropController = TextEditingController();
  final FocusNode _pickupFocusNode = FocusNode();
  final FocusNode _dropFocusNode = FocusNode();

  int _step = 0;
  int _days = 1;
  bool _leaveLater = false;
  String _paymentMethod = 'cash';
  DateTime? _scheduledAt;

  // Step 1: Pickup & Drop location state
  String _pickupAddress = '';
  double? _pickupLat;
  double? _pickupLng;
  String _dropAddress = '';
  double? _dropLat;
  double? _dropLng;
  bool _editingPickup = false;
  bool _locatingPickup = false;
  bool _searchingLocations = false;
  bool _resolvingLocation = false;
  List<LocationResult> _searchResults = [];
  Timer? _searchDebounce;
  int _searchRequestSeq = 0;

  // Step 2: Rental options state
  bool _loadingOptions = false;
  RentalOptionsResponse? _rentalOptions;
  String? _optionsError;
  int _optionsRequestSeq = 0;

  // Step 3: Calculate fare & booking state
  bool _calculatingFare = false;
  RentalCalculateFareResponse? _fareResponse;
  bool _booking = false;
  String? _bookingError;
  RentalBookingModel? _createdBooking;
  String? _bookingMessage;

  bool _routeArgumentsRead = false;
  Timer? _ownerAcceptTimer;
  int _waitingSecondsLeft = 4;

  static const int _maximumDays = 12;

  @override
  void initState() {
    super.initState();
    _pickupFocusNode.addListener(() {
      if (_pickupFocusNode.hasFocus && mounted) {
        setState(() => _editingPickup = true);
      }
    });
    _dropFocusNode.addListener(() {
      if (_dropFocusNode.hasFocus && mounted) {
        setState(() => _editingPickup = false);
      }
    });
  }

  @override
  void dispose() {
    _ownerAcceptTimer?.cancel();
    _searchDebounce?.cancel();
    _pickupController.dispose();
    _dropController.dispose();
    _pickupFocusNode.dispose();
    _dropFocusNode.dispose();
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

  // ── Location Helpers ──────────────────────────────────────────────────────

  Future<void> _loadCurrentPickup({bool force = false}) async {
    if (!force && _pickupLat != null && _pickupLng != null) return;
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
        _pickupController.text = location.fullAddress;
        _bookingError = null;
      } else if (force) {
        _bookingError =
            'Current location unavailable. Search or choose on map.';
      }
    });
  }

  void _onLocationQueryChanged(String value, {required bool isPickup}) {
    setState(() {
      _editingPickup = isPickup;
      _bookingError = null;
      if (isPickup) {
        _pickupAddress = '';
        _pickupLat = null;
        _pickupLng = null;
      } else {
        _dropAddress = '';
        _dropLat = null;
        _dropLng = null;
      }
    });

    _searchDebounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      _searchRequestSeq++;
      setState(() {
        _searchResults = [];
        _searchingLocations = false;
      });
      return;
    }

    _searchDebounce = Timer(const Duration(milliseconds: 400), () async {
      final seq = ++_searchRequestSeq;
      if (mounted) setState(() => _searchingLocations = true);
      final results = await _locationService.searchPlaces(
        trimmed,
        originLat: _pickupLat,
        originLng: _pickupLng,
      );
      if (!mounted || seq != _searchRequestSeq) return;
      setState(() {
        _searchResults = results;
        _searchingLocations = false;
      });
    });
  }

  Future<void> _selectSearchResult(LocationResult result) async {
    if (_resolvingLocation) return;
    setState(() => _resolvingLocation = true);

    double lat = result.latitude;
    double lng = result.longitude;
    if (lat == 0.0 || lng == 0.0) {
      final coords = await _locationService.getPlaceCoordinates(
        placeId: result.placeId,
        query: result.fullAddress,
      );
      if (coords != null) {
        lat = coords.latitude;
        lng = coords.longitude;
      }
    }

    if (!mounted) return;
    setState(() {
      _resolvingLocation = false;
      _searchResults = [];
      _bookingError = null;
      if (_editingPickup) {
        _pickupAddress = result.fullAddress;
        _pickupLat = lat != 0.0 ? lat : null;
        _pickupLng = lng != 0.0 ? lng : null;
        _pickupController.text = result.fullAddress;
      } else {
        _dropAddress = result.fullAddress;
        _dropLat = lat != 0.0 ? lat : null;
        _dropLng = lng != 0.0 ? lng : null;
        _dropController.text = result.fullAddress;
      }
    });

    if (_editingPickup && _dropAddress.isEmpty) {
      _dropFocusNode.requestFocus();
    } else {
      FocusScope.of(context).unfocus();
    }
  }

  Future<void> _openMapPicker({bool isPickup = true}) async {
    final result = await Navigator.push<Object?>(
      context,
      MaterialPageRoute(
        builder: (_) => RideMapPickerView(
          isPickup: isPickup,
          singleLocationOnly: false,
          initialPickupAddress: _pickupAddress.isEmpty ? null : _pickupAddress,
          initialPickupLat: _pickupLat,
          initialPickupLng: _pickupLng,
          initialDropAddress: _dropAddress.isEmpty ? null : _dropAddress,
          initialDropLat: _dropLat,
          initialDropLng: _dropLng,
          confirmLabel: 'Confirm Locations',
        ),
      ),
    );
    if (!mounted || result == null) return;

    if (result is RideMapSelectionResult) {
      setState(() {
        if (result.pickup.title.trim().isNotEmpty &&
            result.pickup.latitude != 0 &&
            result.pickup.longitude != 0) {
          _pickupAddress = result.pickup.fullAddress;
          _pickupLat = result.pickup.latitude;
          _pickupLng = result.pickup.longitude;
          _pickupController.text = result.pickup.fullAddress;
        }
        if (result.drop.title.trim().isNotEmpty &&
            result.drop.latitude != 0 &&
            result.drop.longitude != 0) {
          _dropAddress = result.drop.fullAddress;
          _dropLat = result.drop.latitude;
          _dropLng = result.drop.longitude;
          _dropController.text = result.drop.fullAddress;
        }
        _searchResults = [];
        _bookingError = null;
      });
    } else if (result is LocationResult &&
        result.title.trim().isNotEmpty &&
        result.latitude != 0 &&
        result.longitude != 0) {
      setState(() {
        if (isPickup) {
          _pickupAddress = result.fullAddress;
          _pickupLat = result.latitude;
          _pickupLng = result.longitude;
          _pickupController.text = result.fullAddress;
        } else {
          _dropAddress = result.fullAddress;
          _dropLat = result.latitude;
          _dropLng = result.longitude;
          _dropController.text = result.fullAddress;
        }
        _searchResults = [];
        _bookingError = null;
      });
    }
  }

  void _copyPickupToDrop() {
    if (_pickupAddress.trim().isEmpty ||
        _pickupLat == null ||
        _pickupLng == null) {
      setState(() {
        _bookingError = 'Select a pickup location first.';
      });
      return;
    }
    setState(() {
      _dropAddress = _pickupAddress;
      _dropLat = _pickupLat;
      _dropLng = _pickupLng;
      _dropController.text = _pickupAddress;
      _searchResults = [];
      _bookingError = null;
    });
    FocusScope.of(context).unfocus();
  }

  // ── Rental Options & Fare APIs ────────────────────────────────────────────

  Future<void> _loadRentalOptions({int? days}) async {
    final targetDays = days ?? _days;
    final seq = ++_optionsRequestSeq;
    setState(() {
      _loadingOptions = true;
      _optionsError = null;
    });

    final res = await _rentalRepo.fetchRentalOptions(days: targetDays);
    if (!mounted || seq != _optionsRequestSeq) return;

    setState(() {
      _loadingOptions = false;
      if (res.data != null) {
        _rentalOptions = res.data;
        final methods = res.data!.paymentMethods;
        if (methods.isNotEmpty && !methods.contains(_paymentMethod)) {
          _paymentMethod = methods.first;
        }
      } else {
        _optionsError = res.error ?? 'Unable to load rental options.';
      }
    });
  }

  Future<void> _changeDays(int newDays) async {
    if (newDays < 1 || newDays > _maximumDays || newDays == _days) return;
    setState(() {
      _days = newDays;
      _bookingError = null;
    });
    await _loadRentalOptions(days: newDays);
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
      _bookingError = null;
    });
  }

  Future<void> _calculateFareAndProceed({bool stayOnReview = false}) async {
    if (_pickupAddress.trim().isEmpty ||
        _pickupLat == null ||
        _pickupLng == null) {
      setState(() {
        _bookingError = 'Choose a valid pickup location to continue.';
      });
      return;
    }
    if (_leaveLater &&
        (_scheduledAt == null || !_scheduledAt!.isAfter(DateTime.now()))) {
      setState(() {
        _bookingError = 'Please select a future pickup date and time.';
      });
      return;
    }

    setState(() {
      _calculatingFare = true;
      _bookingError = null;
    });

    final res = await _rentalRepo.calculateRentalFare(
      days: _days,
      pickupAddress: _pickupAddress.trim(),
      pickupLatitude: _pickupLat!,
      pickupLongitude: _pickupLng!,
      dropAddress: _dropAddress.trim().isNotEmpty ? _dropAddress.trim() : null,
      dropLatitude: _dropLat,
      dropLongitude: _dropLng,
      pickupMode: _leaveLater ? 'leave_later' : 'leave_now',
      scheduledPickupTime: _leaveLater ? _scheduledAt : null,
      paymentMethod: _paymentMethod,
    );

    if (!mounted) return;

    if (res.data == null) {
      setState(() {
        _calculatingFare = false;
        _bookingError =
            res.error ?? 'Unable to calculate fare. Please try again.';
      });
      return;
    }

    setState(() {
      _calculatingFare = false;
      _fareResponse = res.data;
      _bookingError = null;
      if (!stayOnReview) {
        _step = 3;
      }
    });
  }

  Future<void> _confirmBooking() async {
    if (_pickupAddress.trim().isEmpty ||
        _pickupLat == null ||
        _pickupLng == null) {
      setState(() => _bookingError = 'Choose a pickup location to continue.');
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

      final res = await _rentalRepo.createRentalBooking(
        userId: userId,
        days: _days,
        pickupAddress: _pickupAddress.trim(),
        pickupLatitude: _pickupLat!,
        pickupLongitude: _pickupLng!,
        dropAddress:
            _dropAddress.trim().isNotEmpty ? _dropAddress.trim() : null,
        dropLatitude: _dropLat,
        dropLongitude: _dropLng,
        pickupMode: _leaveLater ? 'leave_later' : 'leave_now',
        scheduledPickupTime: _leaveLater ? _scheduledAt : null,
        paymentMethod: _paymentMethod,
      );

      if (!mounted) return;
      if (res.booking == null) {
        setState(() {
          _booking = false;
          _bookingError =
              res.error ?? 'Unable to confirm your rental. Please try again.';
        });
        return;
      }

      setState(() {
        _createdBooking = res.booking;
        _bookingMessage = res.message;
        _booking = false;
        _waitingSecondsLeft = 4;
        _step = 4;
      });
      _startOwnerAcceptTimer();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _bookingError = error.toString().replaceFirst('Exception: ', '').trim();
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
        setState(() => _waitingSecondsLeft--);
      }
    });
  }

  // ── Navigation Actions ────────────────────────────────────────────────────

  void _openMyBookings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const MyRentalBookingsView()),
    );
  }

  void _continue() {
    if (_step == 0) {
      setState(() {
        _bookingError = null;
        _step = 1;
      });
      _loadCurrentPickup();
      return;
    }

    if (_step == 1) {
      if (_pickupAddress.trim().isEmpty ||
          _pickupLat == null ||
          _pickupLng == null) {
        setState(() {
          _bookingError = 'Please select a valid pickup location.';
        });
        return;
      }
      if (_dropAddress.trim().isEmpty || _dropLat == null || _dropLng == null) {
        setState(() {
          _bookingError = 'Please select a valid drop-off location.';
        });
        return;
      }
      FocusScope.of(context).unfocus();
      setState(() {
        _bookingError = null;
        _searchResults = [];
        _step = 2;
      });
      _loadRentalOptions(days: _days);
      return;
    }

    if (_step == 2) {
      _calculateFareAndProceed();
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

  // ── Formatting Helpers ────────────────────────────────────────────────────

  String _money(double amount) => '₹${amount.toStringAsFixed(2)}';

  String _paymentLabel(String method) {
    switch (method.toLowerCase()) {
      case 'upi':
        return 'UPI';
      case 'wallet':
        return 'Wallet';
      case 'cash':
      default:
        return 'Cash';
    }
  }

  IconData _paymentIcon(String method) {
    switch (method.toLowerCase()) {
      case 'upi':
        return Icons.qr_code_2_rounded;
      case 'wallet':
        return Icons.account_balance_wallet_outlined;
      case 'cash':
      default:
        return Icons.payments_outlined;
    }
  }

  double get _currentDailyRate => _rentalOptions?.perDayRate ?? 500.0;

  double get _currentEstimate =>
      _rentalOptions?.estimatedFare ??
      _rentalOptions?.startingEstimate ??
      (_currentDailyRate * _days);

  int get _currentIncludedKm => _rentalOptions?.includedKm ?? (100 * _days);

  String get _currentDurationLabel =>
      _rentalOptions?.durationLabel ?? '$_days ${_days == 1 ? 'day' : 'days'}';

  String get _currentRateLabel =>
      _rentalOptions?.rateLabel ?? '${_money(_currentDailyRate)}/day';

  String get _currentTerms =>
      _rentalOptions?.terms ??
      'Final charges may vary based on the rental terms.';

  @override
  Widget build(BuildContext context) {
    final appBarTitle = switch (_step) {
      1 => 'Select Locations',
      2 => 'Select Dates',
      3 => 'Review your rental',
      _ => null,
    };

    return Scaffold(
      backgroundColor: _colors.colorWhite,
      appBar: appBarTitle != null
          ? AppBar(
              backgroundColor: _colors.colorWhite,
              elevation: 0,
              surfaceTintColor: Colors.transparent,
              leading: IconButton(
                onPressed: _goBack,
                icon: const Icon(Icons.arrow_back, color: Colors.black),
              ),
              title: Text(
                appBarTitle,
                style: CooliTextStyles.pageTitle,
              ),
              centerTitle: true,
            )
          : null,
      body: SafeArea(
        top: _step == 0 || _step >= 4,
        child: Column(
          children: [
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: switch (_step) {
                  0 => _buildIntro(),
                  1 => _buildLocations(),
                  2 => _buildDuration(),
                  3 => _buildReview(),
                  4 => _buildWaitingForOwner(),
                  _ => _buildConfirmation(),
                },
              ),
            ),
            if (_step < 4) _buildBottomAction(),
          ],
        ),
      ),
    );
  }

  // ── Step 0: Coolie Rentals Intro ──────────────────────────────────────────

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
          child: SingleChildScrollView(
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
                const SizedBox(height: 18),
                const _BenefitRow(
                  icon: Icons.hourglass_bottom_rounded,
                  text: 'Keep a car and driver for up to 12 days',
                ),
                const Divider(height: 1, indent: 50),
                const _BenefitRow(
                  icon: Icons.business_center_rounded,
                  text: 'Ideal for meetings, travel and multiple stops',
                ),
                const Divider(height: 1, indent: 50),
                const _BenefitRow(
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

  // ── Step 1: Pickup & Drop Location Page ───────────────────────────────────

  Widget _buildLocations() {
    return Column(
      key: const ValueKey('rental-locations'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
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
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _pickupController,
                        focusNode: _pickupFocusNode,
                        onChanged: (v) =>
                            _onLocationQueryChanged(v, isPickup: true),
                        decoration: InputDecoration(
                          labelText: 'Pickup location',
                          hintText: _locatingPickup
                              ? 'Detecting current location…'
                              : 'Search pickup address',
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                    if (_locatingPickup)
                      const Padding(
                        padding: EdgeInsets.only(right: 8),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else
                      IconButton(
                        tooltip: 'Use current location',
                        onPressed: () => _loadCurrentPickup(force: true),
                        icon: const Icon(Icons.my_location_rounded, size: 20),
                      ),
                    if (_pickupController.text.isNotEmpty)
                      IconButton(
                        tooltip: 'Clear pickup',
                        onPressed: () {
                          _pickupController.clear();
                          _onLocationQueryChanged('', isPickup: true);
                        },
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                  ],
                ),
                const Divider(height: 12, indent: 22),
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: Color(0xFFEF4444),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _dropController,
                        focusNode: _dropFocusNode,
                        onChanged: (v) =>
                            _onLocationQueryChanged(v, isPickup: false),
                        decoration: const InputDecoration(
                          labelText: 'Drop-off location',
                          hintText: 'Search drop-off address',
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                    if (_dropController.text.isNotEmpty)
                      IconButton(
                        tooltip: 'Clear drop-off',
                        onPressed: () {
                          _dropController.clear();
                          _onLocationQueryChanged('', isPickup: false);
                        },
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              ActionChip(
                avatar: const Icon(Icons.map_outlined, size: 18),
                label: const Text('Choose on map'),
                onPressed: () => _openMapPicker(isPickup: _editingPickup),
                backgroundColor: _colors.colorEDF2FF,
                side: BorderSide.none,
                labelStyle: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Colors.black,
                ),
              ),
              if (_pickupAddress.isNotEmpty)
                ActionChip(
                  avatar: const Icon(Icons.repeat_rounded, size: 18),
                  label: const Text('Drop same as pickup'),
                  onPressed: _copyPickupToDrop,
                  backgroundColor: const Color(0xFFF5F5F5),
                  side: BorderSide.none,
                  labelStyle: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.black,
                  ),
                ),
            ],
          ),
        ),
        if (_bookingError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: _InlineError(message: _bookingError!),
          ),
        if (_searchingLocations || _resolvingLocation)
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 10, 20, 4),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        Expanded(
          child: _searchResults.isEmpty
              ? ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  children: [
                    if (_pickupAddress.isNotEmpty && _dropAddress.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFBBF7D0)),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              color: Color(0xFF16A34A),
                              size: 20,
                            ),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Pickup and drop-off locations selected. Tap Continue to pick your rental dates.',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF166534),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Text(
                        'Search for your pickup and drop-off locations above, or tap "Choose on map" to pin them directly.',
                        style: TextStyle(
                          color: _colors.color666666,
                          fontSize: 13.5,
                          height: 1.45,
                        ),
                      ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                  itemCount: _searchResults.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = _searchResults[index];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: _colors.colorEDF2FF,
                        child: const Icon(
                          Icons.place_rounded,
                          color: Colors.black,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        item.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: item.subtitle.isNotEmpty
                          ? Text(
                              item.subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: _colors.color666666,
                                fontSize: 12.5,
                              ),
                            )
                          : null,
                      onTap: () => _selectSearchResult(item),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ── Step 2: Dates Page (calls GET /rentals/options/?days=...) ──────────────

  Widget _buildDuration() {
    final pickupOptions =
        _rentalOptions?.pickupOptions ?? const ['leave_now', 'leave_later'];
    final paymentMethods =
        _rentalOptions?.paymentMethods ?? const ['cash', 'upi', 'wallet'];

    return Column(
      key: const ValueKey('rental-duration'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(28, 12, 28, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'How many days do you need?',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: _colors.colorBlack,
                      ),
                ),
                if (_loadingOptions) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(minHeight: 2),
                ],
                const SizedBox(height: 36),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _RoundControl(
                      icon: Icons.remove,
                      enabled: _days > 1,
                      onPressed: () => _changeDays(_days - 1),
                    ),
                    Column(
                      children: [
                        Text(
                          _currentDurationLabel,
                          style: const TextStyle(
                            fontSize: 42,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1.4,
                          ),
                        ),
                        Text(
                          _rentalOptions?.includedDistanceLabel ??
                              '$_currentIncludedKm km included',
                          style: TextStyle(
                            fontSize: 17,
                            color: _colors.color666666,
                          ),
                        ),
                      ],
                    ),
                    _RoundControl(
                      icon: Icons.add,
                      enabled: _days < _maximumDays,
                      onPressed: () => _changeDays(_days + 1),
                    ),
                  ],
                ),
                const SizedBox(height: 36),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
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
                const SizedBox(height: 36),
                const Text(
                  'Pickup time',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    if (pickupOptions.contains('leave_now'))
                      _ChoicePill(
                        label: 'Leave now',
                        selected: !_leaveLater,
                        onTap: () => setState(() {
                          _leaveLater = false;
                          _scheduledAt = null;
                          _bookingError = null;
                        }),
                      ),
                    if (pickupOptions.contains('leave_later'))
                      _ChoicePill(
                        label: _leaveLater && _scheduledAt != null
                            ? DateFormat('MMM d, h:mm a').format(_scheduledAt!)
                            : 'Leave later',
                        selected: _leaveLater,
                        onTap: _selectSchedule,
                      ),
                  ],
                ),
                const SizedBox(height: 28),
                const Text(
                  'Payment method',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: paymentMethods.map((method) {
                    final selected =
                        _paymentMethod.toLowerCase() == method.toLowerCase();
                    return ChoiceChip(
                      avatar: Icon(
                        _paymentIcon(method),
                        size: 18,
                        color: selected ? Colors.white : Colors.black,
                      ),
                      label: Text(_paymentLabel(method)),
                      selected: selected,
                      onSelected: (_) => setState(() {
                        _paymentMethod = method;
                        _bookingError = null;
                      }),
                      selectedColor: Colors.black,
                      backgroundColor: const Color(0xFFF5F5F5),
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : Colors.black,
                        fontWeight: FontWeight.w600,
                      ),
                      showCheckmark: false,
                      side: BorderSide.none,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    );
                  }).toList(),
                ),
                if (_optionsError != null) ...[
                  const SizedBox(height: 16),
                  _InlineError(message: _optionsError!),
                ],
                if (_bookingError != null) ...[
                  const SizedBox(height: 16),
                  _InlineError(message: _bookingError!),
                ],
              ],
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: _colors.colorD4D4D4, width: 1.5),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(28, 14, 28, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Starting at', style: TextStyle(fontSize: 19)),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        _money(_currentEstimate),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        _currentRateLabel,
                        style: TextStyle(
                          color: _colors.color666666,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                _currentTerms,
                style: TextStyle(
                  color: _colors.color666666,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Step 3: Review & Confirm (after POST /rentals/calculate-fare/) ────────

  Widget _buildReview() {
    final fare = _fareResponse;
    final breakdown = fare?.fareBreakdown;
    final vehicleName = fare?.vehicleType?.name ??
        _rentalOptions?.vehicleType?.name ??
        'Rental';
    final durationText = fare?.durationLabel ?? _currentDurationLabel;
    final distanceText =
        fare?.includedDistanceLabel ?? '$_currentIncludedKm km';
    final rateText = fare?.rateLabel ?? _currentRateLabel;
    final estFare = fare?.estimatedFare ?? _currentEstimate;
    final paymentMethods =
        _rentalOptions?.paymentMethods ?? const ['cash', 'upi', 'wallet'];

    return ListView(
      key: const ValueKey('rental-review'),
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      children: [
        if (_calculatingFare)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        _ReviewCard(
          title: vehicleName,
          icon: Icons.directions_car_filled_rounded,
          rows: [
            _ReviewRow('Duration', durationText),
            _ReviewRow('Included distance', distanceText),
            _ReviewRow('Rate', rateText),
            _ReviewRow(
              'Pickup time',
              _leaveLater && _scheduledAt != null
                  ? DateFormat('EEE, d MMM • h:mm a').format(_scheduledAt!)
                  : 'Leave now',
            ),
          ],
          trailing: TextButton(
            onPressed: () => setState(() => _step = 2),
            child: const Text('Edit'),
          ),
        ),
        const SizedBox(height: 14),
        _ReviewCard(
          title: 'Locations',
          icon: Icons.place_outlined,
          rows: [
            _ReviewRow('Pickup', _pickupAddress),
            _ReviewRow(
              'Drop-off',
              _dropAddress.isNotEmpty ? _dropAddress : _pickupAddress,
            ),
          ],
          trailing: TextButton(
            onPressed: () => setState(() => _step = 1),
            child: const Text('Change'),
          ),
        ),
        const SizedBox(height: 14),
        _ReviewCard(
          title: 'Payment',
          icon: _paymentIcon(_paymentMethod),
          rows: [
            _ReviewRow('Method', _paymentLabel(_paymentMethod)),
          ],
          trailing: TextButton(
            onPressed: () => _showPaymentSelector(paymentMethods),
            child: const Text('Change'),
          ),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _colors.colorF5F5F5,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _PriceRow(
                label: (breakdown != null && breakdown.calculation.isNotEmpty)
                    ? breakdown.calculation
                    : '$rateText × $durationText',
                value: _money(fare?.startingEstimate ?? estFare),
              ),
              const Divider(height: 24),
              _PriceRow(
                label: 'Estimated fare',
                value: _money(estFare),
                bold: true,
              ),
              const SizedBox(height: 8),
              Text(
                breakdown?.terms ?? _currentTerms,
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

  // ── Step 4: Waiting for Owner ─────────────────────────────────────────────

  Widget _buildWaitingForOwner() {
    final booking = _createdBooking;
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
              'Confirming your rental',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Text(
              'Your rental request has been placed and drivers are being notified…',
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
                'Updating in $_waitingSecondsLeft ${_waitingSecondsLeft == 1 ? 'second' : 'seconds'}…',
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
                    '${booking?.vehicleTypeName ?? 'Rental'} • ${booking?.durationLabel ?? _currentDurationLabel} • ${_money(booking?.effectiveFare ?? (_fareResponse?.estimatedFare ?? _currentEstimate))}',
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

  // ── Step 5: Confirmation ──────────────────────────────────────────────────

  Widget _buildConfirmation() {
    final booking = _createdBooking;
    final hasDriver = booking?.driverMobile != null &&
        booking!.driverMobile!.trim().isNotEmpty;
    final ownerName =
        (booking?.driverName != null && booking!.driverName!.trim().isNotEmpty)
            ? booking.driverName!.trim()
            : 'Rental Owner';
    final ownerPhone = hasDriver ? booking.driverMobile!.trim() : null;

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
              'Rental booked!',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Text(
              (_bookingMessage != null && _bookingMessage!.trim().isNotEmpty)
                  ? _bookingMessage!
                  : 'Your rental booking has been submitted (${booking?.displayStatus ?? 'Confirmed'}).',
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
            const SizedBox(height: 16),
            Text(
              '${booking?.vehicleTypeName ?? 'Rental'} • ${booking?.durationLabel ?? _currentDurationLabel} • ${_money(booking?.effectiveFare ?? (_fareResponse?.estimatedFare ?? _currentEstimate))}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              _pickupAddress,
              textAlign: TextAlign.center,
              style: TextStyle(color: _colors.color666666),
            ),
            if (ownerPhone != null) ...[
              const SizedBox(height: 22),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
                      child: (booking?.driverPhoto?.isNotEmpty == true)
                          ? ClipOval(
                              child: Image.network(
                                booking?.driverPhoto ?? '',
                                width: 42,
                                height: 42,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const Icon(
                                  Icons.phone_in_talk_rounded,
                                  color: Color(0xFF53802C),
                                  size: 20,
                                ),
                              ),
                            )
                          : const Icon(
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
                            content: Text('Driver phone number copied'),
                            duration: Duration(seconds: 2),
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 19),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 28),
            if (booking != null && booking.id > 0) ...[
              _SecondaryButton(
                label: 'View Booking Details',
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RentalBookingDetailView(
                        bookingId: booking.id,
                        initialBooking: booking,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
            ],
            _ActionButton(
              label: 'Done',
              onPressed: () => Navigator.popUntil(
                context,
                (route) =>
                    route.settings.name == '/ride-vehicle-selection' ||
                    route.isFirst,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Bottom Actions & Payment Sheet ────────────────────────────────────────

  Widget _buildBottomAction() {
    if (_step == 0) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ActionButton(
              label: 'Book Now',
              onPressed: _continue,
            ),
            const SizedBox(height: 10),
            _SecondaryButton(
              label: 'View My Booking',
              onPressed: _openMyBookings,
            ),
          ],
        ),
      );
    }

    final isBusy = _booking ||
        _calculatingFare ||
        (_step == 2 && _loadingOptions) ||
        _resolvingLocation;

    final label = switch (_step) {
      1 => 'Continue',
      2 => _calculatingFare ? 'Calculating fare…' : 'Continue',
      _ => _booking ? 'Confirming…' : 'Confirm rental',
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
      child: _ActionButton(
        label: label,
        loading: isBusy,
        onPressed: isBusy ? null : _continue,
      ),
    );
  }

  void _showPaymentSelector(List<String> paymentMethods) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _colors.colorWhite,
      builder: (sheetCtx) => SafeArea(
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
              for (final method in paymentMethods)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(_paymentIcon(method)),
                  title: Text(
                    _paymentLabel(method),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  trailing: _paymentMethod.toLowerCase() == method.toLowerCase()
                      ? const Icon(Icons.check_circle, color: Colors.black)
                      : null,
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    if (_paymentMethod.toLowerCase() != method.toLowerCase()) {
                      setState(() => _paymentMethod = method);
                      _calculateFareAndProceed(stayOnReview: true);
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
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
        height: 54,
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
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
      );
}

class _SecondaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const _SecondaryButton({
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        height: 52,
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.black,
            side: const BorderSide(color: Colors.black, width: 1.5),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
}
