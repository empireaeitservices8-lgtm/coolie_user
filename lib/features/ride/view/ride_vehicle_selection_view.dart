import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cooli/features/address/view_model/address_view_model.dart';
import 'package:cooli/features/dashboard/model/dashboard_model.dart';
import 'package:cooli/features/dashboard/view_model/dashboard_view_model.dart';
import 'package:cooli/features/ride/model/ride_model.dart';
import 'package:cooli/features/ride/view/plan_your_ride_view.dart';
import 'package:cooli/features/ride/view/ride_booking_view.dart';
import 'package:cooli/features/ride/view/rental_booking_view.dart';
import 'package:cooli/features/ride/view/ride_searching_driver_view.dart';
import 'package:cooli/features/ride/view/ride_tracking_view.dart';
import 'package:cooli/features/ride/view_model/ride_view_model.dart';
import 'package:cooli/utils/app_palette.dart';
import 'package:cooli/utils/colors.dart';
import 'package:cooli/utils/cooli_theme.dart';

class _RideVehicleCategory {
  final int? id;
  final String name;
  final String description;
  final String bookingRouteName;
  final String imageAsset;
  final IconData fallbackIcon;

  const _RideVehicleCategory({
    this.id,
    required this.name,
    this.description = '',
    required this.bookingRouteName,
    required this.imageAsset,
    required this.fallbackIcon,
  });
}

class _SavedRideLocation {
  final String name;
  final String address;
  final double? latitude;
  final double? longitude;
  final IconData icon;

  const _SavedRideLocation({
    required this.name,
    required this.address,
    this.latitude,
    this.longitude,
    this.icon = Icons.home_rounded,
  });
}

class RideVehicleSelectionView extends StatefulWidget {
  static const String routeName = '/ride-vehicle-selection';

  final HomeServiceItem? service;

  const RideVehicleSelectionView({super.key, this.service});

  @override
  State<RideVehicleSelectionView> createState() =>
      _RideVehicleSelectionViewState();
}

class _RideVehicleSelectionViewState extends State<RideVehicleSelectionView> {
  final AppColors _appColors = AppColors();

  DateTime? _scheduledDateTime;
  _SavedRideLocation? _prefSavedLocation;
  RideBookingData? _activeRide;

  _RideVehicleCategory _mapHomeVehicle(HomeVehicleTypeItem item) {
    final lowerName = item.name.toLowerCase();
    final lowerIcon = item.icon.toLowerCase();
    if (lowerName.contains('bike') || lowerIcon == 'bike') {
      return _RideVehicleCategory(
        id: item.id,
        name: item.name,
        description: item.description,
        bookingRouteName: RideBookingView.bikeRouteName,
        imageAsset: 'assets/images/ride_vehicle_type_bike.png',
        fallbackIcon: Icons.two_wheeler_rounded,
      );
    }
    if (lowerName.contains('auto') || lowerIcon == 'auto') {
      return _RideVehicleCategory(
        id: item.id,
        name: item.name,
        description: item.description,
        bookingRouteName: RideBookingView.autoRouteName,
        imageAsset: 'assets/images/ride_vehicle_type_auto.png',
        fallbackIcon: Icons.electric_rickshaw_rounded,
      );
    }
    if (lowerName.contains('premium') || lowerIcon == 'premium_car') {
      return _RideVehicleCategory(
        id: item.id,
        name: item.name,
        description: item.description,
        bookingRouteName: RideBookingView.premiumCarRouteName,
        imageAsset: 'assets/images/ride_vehicle_type_premium_car.png',
        fallbackIcon: Icons.directions_car_rounded,
      );
    }
    if (lowerName.contains('rental') || lowerIcon == 'rental') {
      return _RideVehicleCategory(
        id: item.id,
        name: item.name,
        description: item.description,
        bookingRouteName: RentalBookingView.routeName,
        imageAsset: 'assets/images/ride_vehicle_type_rental.png',
        fallbackIcon: Icons.car_rental_rounded,
      );
    }
    return _RideVehicleCategory(
      id: item.id,
      name: item.name,
      description: item.description,
      bookingRouteName: RideBookingView.carRouteName,
      imageAsset: 'assets/images/ride_vehicle_type_car.png',
      fallbackIcon: Icons.directions_car_filled_rounded,
    );
  }

  static const _SavedRideLocation _fallbackSavedLocation = _SavedRideLocation(
    name: '',
    address: '',
    latitude: null,
    longitude: null,
    icon: Icons.home_rounded,
  );

  @override
  void initState() {
    super.initState();
    _activeRide = RideViewModel.cachedActiveRide;
    _loadSavedLocationFromPrefs();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final rideVm = context.read<RideViewModel>();
        if (rideVm.rideOptions.isEmpty && !rideVm.isLoading) {
          rideVm.loadRideOptions();
        }
      } catch (_) {}
      _loadActiveRide();
    });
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

  Future<void> _loadActiveRide() async {
    try {
      final rideVm = context.read<RideViewModel>();
      final bookings = await rideVm.fetchUserRideBookings();
      if (!mounted) return;
      final active = bookings.where((b) {
        final st = b.status.toLowerCase().trim();
        return !_terminalRideStatuses.contains(st);
      }).toList()
        ..sort((a, b) => b.id.compareTo(a.id));
      setState(() {
        _activeRide = active.isNotEmpty ? active.first : null;
      });
      RideViewModel.setCachedActiveRide(_activeRide);
    } catch (_) {}
  }

  void _openActiveRide(RideBookingData booking) {
    if (booking.hasDriverAccepted) {
      Navigator.pushNamed(
        context,
        RideTrackingView.routeName,
        arguments: {
          'pickup': booking.pickupAddress,
          'drop': booking.dropAddress,
          'pickupLat': booking.pickupLatitude != 0.0
              ? booking.pickupLatitude
              : null,
          'pickupLng': booking.pickupLongitude != 0.0
              ? booking.pickupLongitude
              : null,
          'dropLat':
              booking.dropLatitude != 0.0 ? booking.dropLatitude : null,
          'dropLng':
              booking.dropLongitude != 0.0 ? booking.dropLongitude : null,
          'fare': booking.finalFare ?? booking.estimatedFare,
          'bookingId': booking.id,
          'bookingData': booking,
          'driverPhone': booking.driverMobile,
          'paymentMethod': 'Cash',
        },
      ).then((_) {
        if (mounted) _loadActiveRide();
      });
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RideSearchingDriverView(
          bookingData: booking,
          bookingId: booking.id,
          pickupLocation: booking.pickupAddress,
          dropLocation: booking.dropAddress,
          pickupLat: booking.pickupLatitude != 0.0
              ? booking.pickupLatitude
              : null,
          pickupLng: booking.pickupLongitude != 0.0
              ? booking.pickupLongitude
              : null,
          dropLat:
              booking.dropLatitude != 0.0 ? booking.dropLatitude : null,
          dropLng:
              booking.dropLongitude != 0.0 ? booking.dropLongitude : null,
          fare: booking.estimatedFare,
          paymentMethod: 'Cash',
        ),
      ),
    ).then((_) {
      if (mounted) _loadActiveRide();
    });
  }

  Future<void> _loadSavedLocationFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final homeTitle = prefs.getString('saved_home_title');
      final homeLat = prefs.getDouble('saved_home_lat');
      final homeLng = prefs.getDouble('saved_home_lng');
      if (homeTitle != null && homeTitle.trim().isNotEmpty && mounted) {
        final parts = homeTitle
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        final name = parts.isNotEmpty ? parts.first : 'Home';
        final address =
            parts.length > 1 ? parts.sublist(1).join(', ') : homeTitle;
        setState(() {
          _prefSavedLocation = _SavedRideLocation(
            name: name,
            address: address,
            latitude: homeLat,
            longitude: homeLng,
            icon: Icons.home_rounded,
          );
        });
      }
    } catch (_) {}
  }

  _SavedRideLocation _resolveSavedLocation(AddressViewModel? addressVm) {
    final savedAddress = addressVm?.defaultAddress;
    if (savedAddress != null) {
      final title = savedAddress.addressLine1.trim().isNotEmpty
          ? savedAddress.addressLine1.trim()
          : savedAddress.typeDisplay;
      final subtitle = savedAddress.formattedAddress.isNotEmpty
          ? savedAddress.formattedAddress
          : '${savedAddress.city}, ${savedAddress.state}';
      return _SavedRideLocation(
        name: title,
        address: subtitle,
        latitude: savedAddress.latitude,
        longitude: savedAddress.longitude,
        icon: savedAddress.typeIcon,
      );
    }
    if (_prefSavedLocation != null) {
      return _prefSavedLocation!;
    }
    return _fallbackSavedLocation;
  }

  Future<void> _pickScheduleDateTime(Color primaryBlue) async {
    final now = DateTime.now();
    final initialDate = _scheduledDateTime ?? now;

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate.isBefore(now) ? now : initialDate,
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

    final initialTime = _scheduledDateTime != null
        ? TimeOfDay.fromDateTime(_scheduledDateTime!)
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

    final combined = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );

    setState(() {
      _scheduledDateTime = combined;
    });

    if (!mounted) return;
    final formatted = DateFormat('EEE, d MMM • h:mm a').format(combined);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Ride scheduled for $formatted'),
        backgroundColor: CooliColors.textDark,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _navigateToSearchDestination() {
    Navigator.pushNamed(
      context,
      PlanYourRideView.routeName,
      arguments: <String, dynamic>{
        if (_scheduledDateTime != null) 'scheduledTime': _scheduledDateTime,
      },
    );
  }

  void _navigateWithSavedLocation(_SavedRideLocation location) {
    final fullAddress = location.address.isNotEmpty
        ? '${location.name}, ${location.address}'
        : location.name;
    try {
      context.read<RideViewModel>().setDrop(
            fullAddress,
            lat: location.latitude,
            lng: location.longitude,
          );
    } catch (_) {}

    Navigator.pushNamed(
      context,
      RideBookingView.routeName,
      arguments: <String, dynamic>{
        'dropAddress': fullAddress,
        'dropLat': location.latitude,
        'dropLng': location.longitude,
        if (_scheduledDateTime != null) 'scheduledTime': _scheduledDateTime,
      },
    );
  }

  void _navigateToVehicleBooking(_RideVehicleCategory vehicle) {
    final usePlanYourRide = !vehicle.name.toLowerCase().contains('rental');
    Navigator.pushNamed(
      context,
      usePlanYourRide ? PlanYourRideView.routeName : vehicle.bookingRouteName,
      arguments: <String, dynamic>{
        'vehicleType': vehicle.name,
        if (vehicle.id != null) 'vehicleTypeId': vehicle.id,
        'bookingRouteName': vehicle.bookingRouteName,
        if (_scheduledDateTime != null) 'scheduledTime': _scheduledDateTime,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<AppPalette>();
    final primaryBlue = palette?.primaryBlue ?? CooliColors.rideBlue;
    final softBlueTint = _appColors.colorEDF2FF;
    final softBlueHighlight = _appColors.colorE8EFFF;

    AddressViewModel? addressVm;
    try {
      addressVm = context.watch<AddressViewModel>();
    } catch (_) {}

    HomeServiceItem? rideService = widget.service;
    if (rideService == null) {
      try {
        final dashboardServices =
            context.watch<DashboardViewModel>().homeData.services;
        final matches = dashboardServices
            .where((s) => s.name.toLowerCase() == 'ride' && s.isActive);
        if (matches.isNotEmpty) {
          rideService = matches.first;
        }
      } catch (_) {}
    }

    final headerTitle =
        (rideService != null && rideService.displayName.trim().isNotEmpty)
            ? rideService.displayName.trim()
            : 'Ride';

    final activeHomeVehicles = rideService?.vehicleTypes
            .where((v) => v.isActive)
            .map(_mapHomeVehicle)
            .toList() ??
        [];
    List<_RideVehicleCategory> apiRideVehicles = [];
    if (activeHomeVehicles.isEmpty) {
      try {
        final rideOptions = context.watch<RideViewModel>().rideOptions;
        apiRideVehicles = rideOptions
            .where((opt) => opt.isActive)
            .map(
              (opt) => _mapHomeVehicle(
                HomeVehicleTypeItem(
                  id: int.tryParse(opt.id) ?? 0,
                  serviceId: opt.service ?? rideService?.id ?? 0,
                  name: opt.name,
                  description: opt.description,
                  icon: opt.iconName,
                  isActive: opt.isActive,
                ),
              ),
            )
            .toList();
      } catch (_) {}
    }
    final vehicles =
        activeHomeVehicles.isNotEmpty ? activeHomeVehicles : apiRideVehicles;

    final savedLocation = _resolveSavedLocation(addressVm);

    return Scaffold(
      backgroundColor: CooliColors.background,
      body: Stack(
        children: [
          // Subtle top ambient Cooli blue header tint (no purple)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 185,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    softBlueTint.withValues(alpha: 0.72),
                    CooliColors.background,
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ),

          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final horizontalPadding =
                    constraints.maxWidth < 360 ? 16.0 : 20.0;
                final topGridAspectRatio =
                    constraints.maxWidth < 360 ? 0.76 : 0.80;
                final bottomGridAspectRatio =
                    constraints.maxWidth < 360 ? 1.12 : 1.18;

                return SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    12,
                    horizontalPadding,
                    28,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Header: Back navigation, Coolie Logo & Name, Notification Bell
                      _buildHeader(primaryBlue, headerTitle),

                      const SizedBox(height: 20),

                      // 2. Destination Search Bar ("Where to?" + "Later")
                      _buildDestinationSearchBar(
                        primaryBlue: primaryBlue,
                        softBlueTint: softBlueTint,
                      ),

                      if (_scheduledDateTime != null) ...[
                        const SizedBox(height: 10),
                        _buildScheduledPill(primaryBlue, softBlueTint),
                      ],

                      const SizedBox(height: 14),

                      // 3. Saved / Recent Location Card
                      // _buildSavedLocationCard(
                      //   location: savedLocation,
                      //   primaryBlue: primaryBlue,
                      //   softBlueTint: softBlueTint,
                      // ),

                      const SizedBox(height: 26),

                      // 4. Vehicle Selection Section Title
                      const Text(
                        'Select Vehicle Type',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: CooliColors.textDark,
                          letterSpacing: -0.4,
                        ),
                      ),

                      const SizedBox(height: 14),

                      // 5. Dynamic Vehicle Categories Grid from /home/ API
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: vehicles.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: vehicles.length == 3 ? 3 : 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: vehicles.length == 3
                              ? topGridAspectRatio
                              : (constraints.maxWidth < 360 ? 0.96 : 1.04),
                        ),
                        itemBuilder: (context, index) {
                          return _buildVehicleCard(
                            vehicle: vehicles[index],
                            primaryBlue: primaryBlue,
                            haloColor: softBlueHighlight,
                            isLargeCard: vehicles.length != 3,
                          );
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(Color primaryBlue, String title) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Back Button to return to Coolie Home Screen
        Material(
          color: _appColors.colorWhite,
          shape: const CircleBorder(),
          child: InkWell(
            onTap: () => Navigator.maybePop(context),
            customBorder: const CircleBorder(),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: CooliColors.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: CooliColors.textDark,
                size: 18,
              ),
            ),
          ),
        ),
        Expanded(
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: CooliTextStyles.pageTitle,
          ),
        ),
        if (_activeRide != null)
          Tooltip(
            message: 'Active Ride',
            child: Material(
              color: const Color(0xFFEFF6FF),
              shape: const CircleBorder(),
              child: InkWell(
                onTap: () => _openActiveRide(_activeRide!),
                customBorder: const CircleBorder(),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: CooliColors.rideBlue.withValues(alpha: 0.35),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: CooliColors.rideBlue.withValues(alpha: 0.14),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const Icon(
                        Icons.directions_car_rounded,
                        color: CooliColors.rideBlue,
                        size: 20,
                      ),
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
        else
          const SizedBox(width: 40),
      ],
    );
  }

  Widget _buildDestinationSearchBar({
    required Color primaryBlue,
    required Color softBlueTint,
  }) {
    return Container(
      height: 58,
      decoration: BoxDecoration(
        color: _appColors.colorWhite,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: CooliColors.border),
        boxShadow: [
          BoxShadow(
            color: primaryBlue.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          // Clickable "Where to?" search area
          Expanded(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _navigateToSearchDestination,
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(30),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Icon(
                        Icons.location_on_rounded,
                        color: primaryBlue,
                        size: 24,
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Where to?',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w500,
                            color: CooliColors.textMuted,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Subtle vertical divider
          Container(
            width: 1,
            height: 26,
            color: CooliColors.border,
          ),

          // "Later" scheduled ride button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            child: Material(
              color: softBlueTint,
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                onTap: () => _pickScheduleDateTime(primaryBlue),
                borderRadius: BorderRadius.circular(22),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.calendar_today_rounded,
                        size: 16,
                        color: primaryBlue,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        'Later',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: primaryBlue,
                          letterSpacing: -0.1,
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
    );
  }

  Widget _buildScheduledPill(Color primaryBlue, Color softBlueTint) {
    final formatted =
        DateFormat('EEE, d MMM • h:mm a').format(_scheduledDateTime!);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: softBlueTint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: primaryBlue.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schedule_rounded, size: 15, color: primaryBlue),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              'Scheduled: $formatted',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: primaryBlue,
              ),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () => setState(() => _scheduledDateTime = null),
            child: Icon(Icons.close_rounded, size: 15, color: primaryBlue),
          ),
        ],
      ),
    );
  }

  Widget _buildSavedLocationCard({
    required _SavedRideLocation location,
    required Color primaryBlue,
    required Color softBlueTint,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _appColors.colorWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CooliColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: () => _navigateWithSavedLocation(location),
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: softBlueTint,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    location.icon,
                    color: primaryBlue,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        location.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: CooliColors.textDark,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        location.address,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: CooliColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: CooliColors.textDark,
                  size: 24,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVehicleCard({
    required _RideVehicleCategory vehicle,
    required Color primaryBlue,
    required Color haloColor,
    required bool isLargeCard,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _appColors.colorWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CooliColors.border),
        boxShadow: [
          BoxShadow(
            color: primaryBlue.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: () => _navigateToVehicleBooking(vehicle),
          borderRadius: BorderRadius.circular(18),
          splashColor: primaryBlue.withValues(alpha: 0.08),
          highlightColor: primaryBlue.withValues(alpha: 0.04),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isLargeCard ? 12 : 8,
              vertical: isLargeCard ? 12 : 10,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final haloSize =
                          (box.maxHeight * (isLargeCard ? 0.92 : 0.86))
                              .clamp(54.0, isLargeCard ? 94.0 : 76.0);
                      return Stack(
                        alignment: Alignment.center,
                        children: [
                          // Soft Coolie blue circular backdrop halo
                          Container(
                            width: isLargeCard ? haloSize * 1.18 : haloSize,
                            height: haloSize,
                            decoration: BoxDecoration(
                              color: haloColor.withValues(alpha: 0.85),
                              shape: BoxShape.circle,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(2),
                            child: Image.asset(
                              vehicle.imageAsset,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                              errorBuilder: (_, __, ___) => Icon(
                                vehicle.fallbackIcon,
                                size: isLargeCard ? 46 : 38,
                                color: primaryBlue,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    vehicle.name,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: isLargeCard ? 15.5 : 14.5,
                      fontWeight: FontWeight.w700,
                      color: CooliColors.textDark,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                if (vehicle.description.isNotEmpty && isLargeCard) ...[
                  const SizedBox(height: 2),
                  Text(
                    vehicle.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: CooliColors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
