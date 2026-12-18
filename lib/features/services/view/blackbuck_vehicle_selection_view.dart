import 'package:flutter/material.dart';
import 'package:cooli/features/ride/service/ride_location_service.dart';
import 'package:cooli/features/ride/view/ride_map_picker_view.dart';
import 'package:cooli/features/services/model/blackbuck_load_model.dart';
import 'package:cooli/features/services/repo/services_repo.dart';
import 'package:cooli/features/services/view/blackbuck_load_details_view.dart';
import 'package:cooli/features/services/view/blackbuck_track_truck_view.dart';
import 'package:cooli/features/services/view/my_bookings_view.dart';
import 'package:cooli/features/services/view/my_shipments_view.dart';
import 'package:cooli/features/services/view/post_truck_requirement_view.dart';
import 'package:cooli/services/session_manager.dart';

class BlackbuckVehicleSelectionView extends StatefulWidget {
  static const String routeName = '/blackbuck-vehicle-selection';

  final String? initialVehicleName;
  final String? pickupLocation;
  final String? dropLocation;
  final double? pickupLat;
  final double? pickupLng;
  final double? dropLat;
  final double? dropLng;

  const BlackbuckVehicleSelectionView({
    super.key,
    this.initialVehicleName,
    this.pickupLocation,
    this.dropLocation,
    this.pickupLat,
    this.pickupLng,
    this.dropLat,
    this.dropLng,
  });

  @override
  State<BlackbuckVehicleSelectionView> createState() =>
      _BlackbuckVehicleSelectionViewState();
}

class _BlackbuckVehicleSelectionViewState
    extends State<BlackbuckVehicleSelectionView> {
  int _selectedVehicleIndex = 0;
  bool _isLoadingVehicles = true;
  bool _isLoadingConsignments = true;
  String _consignmentFilter = 'all'; // 'all', 'pending', 'ongoing'
  List<Map<String, dynamic>> _vehicles = [];
  List<BlackbuckLoadModel> _activeConsignments = [];

  @override
  void initState() {
    super.initState();
    _loadLiveVehicles();
    _loadActiveConsignments();
  }

  bool _isPendingStatus(String status) {
    final s = status.toLowerCase().trim();
    return s == 'bidding' || s == 'pending' || s == 'open' || s == 'new';
  }

  bool _isOngoingStatus(String status) {
    final s = status.toLowerCase().trim();
    return s == 'bid_accepted' ||
        s == 'confirmed' ||
        s == 'in_transit' ||
        s == 'loading' ||
        s == 'dispatched' ||
        s == 'assigned' ||
        s == 'ongoing';
  }

  Future<void> _loadActiveConsignments() async {
    setState(() => _isLoadingConsignments = true);
    try {
      final userId = await SessionManager().getLoggedInUserId();
      if (userId == null || userId <= 0) {
        if (mounted) {
          setState(() {
            _activeConsignments = [];
            _isLoadingConsignments = false;
          });
        }
        return;
      }

      final results = await Future.wait([
        ServicesRepo().fetchTransportBookings(userId: userId),
        ServicesRepo().fetchTransportLoads(userId: userId),
      ]);

      final bookings = results[0];
      final loads = results[1];

      final Map<String, BlackbuckLoadModel> merged = {};
      for (final b in bookings) {
        if (_isPendingStatus(b.status) || _isOngoingStatus(b.status)) {
          final key = b.bookingId?.isNotEmpty == true ? b.bookingId! : b.id;
          merged[key] = b;
        }
      }
      for (final l in loads) {
        if (_isPendingStatus(l.status) || _isOngoingStatus(l.status)) {
          final alreadyExists = merged.values.any((existing) =>
              existing.id == l.id ||
              (l.bookingId != null &&
                  l.bookingId!.isNotEmpty &&
                  existing.bookingId == l.bookingId));
          if (!alreadyExists) {
            merged[l.id] = l;
          }
        }
      }

      final sortedList = merged.values.toList()
        ..sort((a, b) => (b.numericId ?? 0).compareTo(a.numericId ?? 0));

      if (mounted) {
        setState(() {
          _activeConsignments = sortedList;
          _isLoadingConsignments = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _activeConsignments = [];
          _isLoadingConsignments = false;
        });
      }
    }
  }

  void _openConsignment(BlackbuckLoadModel item) {
    final st = item.status.toLowerCase().trim();
    if (st == 'in_transit' && (item.bookingId?.isNotEmpty == true)) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => BlackbuckTrackTruckView(
            bookingId: item.bookingId!,
            truckNumber: item.truckNumber ?? '',
            driverName: item.contactPerson,
            driverPhone: item.phoneNumber,
            truckType: item.truckType,
          ),
        ),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BlackbuckLoadDetailsView(
          load: item,
          bookingId: item.bookingId,
        ),
      ),
    );
  }

  Future<void> _loadLiveVehicles() async {
    setState(() => _isLoadingVehicles = true);
    final apiTypes = await ServicesRepo().fetchTransportVehicleTypes();
    if (!mounted) return;

    final mapped = apiTypes.map((t) {
      final lower = t.name.toLowerCase();
      String imagePath = 'assets/images/dash_blackbuck_clean.png';
      Color badgeColor = const Color(0xFF4F46E5);
      if (lower.contains('open')) {
        imagePath = 'assets/images/cooli_truck_exact.png';
        badgeColor = const Color(0xFF0284C7);
      } else if (lower.contains('container')) {
        imagePath = 'assets/images/splash_truck_clean.png';
        badgeColor = const Color(0xFF059669);
      } else if (lower.contains('tipper')) {
        imagePath = 'assets/images/lorry_3d.png';
        badgeColor = const Color(0xFFD97706);
      } else if (lower.contains('flatbed') || lower.contains('trailer')) {
        imagePath = 'assets/images/truck_3d.png';
        badgeColor = const Color(0xFF7C3AED);
      }
      return <String, dynamic>{
        'title': t.name,
        'shortName': t.name,
        'capacity': t.capacity,
        'dimension': t.description,
        'fare': '',
        'tag': t.description.isNotEmpty ? t.description : 'Verified Fleet',
        'badgeColor': badgeColor,
        'imagePath': imagePath,
        'fallbackIcon': t.iconData,
      };
    }).toList();

    int initialIndex = 0;
    if (widget.initialVehicleName != null &&
        widget.initialVehicleName!.trim().isNotEmpty) {
      final name = widget.initialVehicleName!.toLowerCase();
      final idx = mapped.indexWhere((v) {
        final title = (v['title'] as String? ?? '').toLowerCase();
        return title.contains(name) || name.contains(title);
      });
      if (idx >= 0) initialIndex = idx;
    }

    setState(() {
      _vehicles = mapped;
      _selectedVehicleIndex = initialIndex;
      _isLoadingVehicles = false;
    });
  }

  void _openMyBookings() {
    Navigator.pushNamed(context, MyBookingsView.routeName)
        .then((_) => _loadActiveConsignments());
  }

  void _createNewBooking() {
    final selectedVehicle =
        _vehicles.isNotEmpty ? _vehicles[_selectedVehicleIndex] : null;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PostTruckRequirementView(
          initialTruckType: selectedVehicle?['shortName'] as String?,
          initialWeight: selectedVehicle?['capacity'] as String?,
          initialPickupLocation: widget.pickupLocation,
          initialDropLocation: widget.dropLocation,
          pickupLat: widget.pickupLat,
          pickupLng: widget.pickupLng,
          dropLat: widget.dropLat,
          dropLng: widget.dropLng,
        ),
      ),
    ).then((_) => _loadActiveConsignments());
  }

  Widget _buildQuickBookingActions() {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 48,
            child: OutlinedButton(
              onPressed: _openMyBookings,
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF4F46E5),
                backgroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFF4F46E5), width: 1.4),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.receipt_long_rounded, size: 18),
                    SizedBox(width: 6),
                    Text(
                      'View My Bookings',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: _createNewBooking,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4F46E5),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_circle_outline_rounded, size: 18),
                    SizedBox(width: 6),
                    Text(
                      'Create New Booking',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _proceedToRequirements() async {
    if (_vehicles.isEmpty) return;
    final vehicle = _vehicles[_selectedVehicleIndex];

    String? pickupLocation = widget.pickupLocation;
    String? dropLocation = widget.dropLocation;
    double? pickupLat = widget.pickupLat;
    double? pickupLng = widget.pickupLng;
    double? dropLat = widget.dropLat;
    double? dropLng = widget.dropLng;

    // Step 2: Open interactive Map so user picks Pickup & Drop locations
    final mapResult = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => RideMapPickerView(
          isPickup: true,
          singleLocationOnly: false,
          initialPickupAddress: pickupLocation,
          initialDropAddress: dropLocation,
          initialPickupLat: pickupLat,
          initialPickupLng: pickupLng,
          initialDropLat: dropLat,
          initialDropLng: dropLng,
          confirmLabel: 'Confirm Route & Continue',
        ),
      ),
    );

    if (!mounted || mapResult == null) return;

    if (mapResult is RideMapSelectionResult) {
      pickupLocation = mapResult.pickup.fullAddress.isNotEmpty
          ? mapResult.pickup.fullAddress
          : mapResult.pickup.title;
      pickupLat = mapResult.pickup.latitude;
      pickupLng = mapResult.pickup.longitude;
      if (mapResult.drop.title.isNotEmpty) {
        dropLocation = mapResult.drop.fullAddress.isNotEmpty
            ? mapResult.drop.fullAddress
            : mapResult.drop.title;
        dropLat = mapResult.drop.latitude;
        dropLng = mapResult.drop.longitude;
      }
    } else if (mapResult is LocationResult) {
      pickupLocation = mapResult.fullAddress.isNotEmpty
          ? mapResult.fullAddress
          : mapResult.title;
      pickupLat = mapResult.latitude;
      pickupLng = mapResult.longitude;
    }

    // Step 3: Navigate to PostTruckRequirementView with selected vehicle + map locations
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PostTruckRequirementView(
          initialTruckType: vehicle['shortName'] as String?,
          initialWeight: vehicle['capacity'] as String?,
          initialPickupLocation: pickupLocation,
          initialDropLocation: dropLocation,
          pickupLat: pickupLat,
          pickupLng: pickupLng,
          dropLat: dropLat,
          dropLng: dropLng,
        ),
      ),
    ).then((_) => _loadActiveConsignments());
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingVehicles) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF8FAFC),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded,
                color: Color(0xFF0F172A), size: 24),
            onPressed: () => Navigator.maybePop(context),
          ),
          title: const Text(
            'Select Vehicle',
            style: TextStyle(
              color: Color(0xFF0F172A),
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          centerTitle: true,
        ),
        body: const Center(
          child: CircularProgressIndicator(color: Color(0xFF2563EB)),
        ),
      );
    }

    if (_vehicles.isEmpty) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF8FAFC),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded,
                color: Color(0xFF0F172A), size: 24),
            onPressed: () => Navigator.maybePop(context),
          ),
          title: const Text(
            'Select Vehicle',
            style: TextStyle(
              color: Color(0xFF0F172A),
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          centerTitle: true,
        ),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.local_shipping_outlined,
                  size: 48, color: Color(0xFF94A3B8)),
              const SizedBox(height: 12),
              const Text(
                'No transport vehicles available',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF334155),
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _loadLiveVehicles,
                child: const Text('Retry'),
              ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _buildQuickBookingActions(),
              ),
            ],
          ),
        ),
      );
    }

    final selectedVehicle = _vehicles[_selectedVehicleIndex];

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF8FAFC),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded,
              color: Color(0xFF0F172A), size: 24),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: const Text(
          'Select  Vehicle',
          style: TextStyle(
            color: Color(0xFF0F172A),
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        centerTitle: true,
        // actions: [
        //   IconButton(
        //     tooltip: 'My Consignments',
        //     icon: const Icon(
        //       Icons.local_shipping_outlined,
        //       color: Color(0xFF2563EB),
        //       size: 22,
        //     ),
        //     onPressed: () {
        //       Navigator.pushNamed(context, MyShipmentsView.routeName)
        //           .then((_) => _loadActiveConsignments());
        //     },
        //   ),
        // ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Scrollable Content: Pending & Ongoing Consignments First, then Vehicle Selection
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  await Future.wait([
                    _loadActiveConsignments(),
                    _loadLiveVehicles(),
                  ]);
                },
                color: const Color(0xFF2563EB),
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Pending & Ongoing Consignments List (At Top)
                      /// _buildActiveConsignmentsSection(),

                      // FTL Hero Banner
                      // Container(
                      //   width: double.infinity,
                      //   padding: const EdgeInsets.all(18),
                      //   decoration: BoxDecoration(
                      //     gradient: const LinearGradient(
                      //       colors: [Color(0xFF3730A3), Color(0xFF4F46E5)],
                      //       begin: Alignment.topLeft,
                      //       end: Alignment.bottomRight,
                      //     ),
                      //     borderRadius: BorderRadius.circular(22),
                      //     boxShadow: [
                      //       BoxShadow(
                      //         color: const Color(0xFF4F46E5)
                      //             .withValues(alpha: 0.28),
                      //         blurRadius: 14,
                      //         offset: const Offset(0, 5),
                      //       ),
                      //     ],
                      //   ),
                      //   child: Row(
                      //     children: [
                      //       Expanded(
                      //         flex: 6,
                      //         child: Column(
                      //           crossAxisAlignment: CrossAxisAlignment.start,
                      //           children: [
                      //             Container(
                      //               padding: const EdgeInsets.symmetric(
                      //                   horizontal: 10, vertical: 4),
                      //               decoration: BoxDecoration(
                      //                 color:
                      //                     Colors.white.withValues(alpha: 0.2),
                      //                 borderRadius: BorderRadius.circular(10),
                      //               ),
                      //               child: const Text(
                      //                 'STEP 1 OF 2',
                      //                 style: TextStyle(
                      //                   color: Colors.white,
                      //                   fontSize: 10,
                      //                   fontWeight: FontWeight.w800,
                      //                   letterSpacing: 0.8,
                      //                 ),
                      //               ),
                      //             ),
                      //             const SizedBox(height: 8),
                      //             const Text(
                      //               'Choose Your Fleet',
                      //               style: TextStyle(
                      //                 color: Colors.white,
                      //                 fontSize: 18,
                      //                 fontWeight: FontWeight.w800,
                      //                 height: 1.2,
                      //               ),
                      //             ),
                      //             const SizedBox(height: 4),
                      //             const Text(
                      //               'Select vehicle capacity matching your cargo shipment',
                      //               style: TextStyle(
                      //                 color: Color(0xFFE0E7FF),
                      //                 fontSize: 11.5,
                      //                 fontWeight: FontWeight.w500,
                      //               ),
                      //             ),
                      //           ],
                      //         ),
                      //       ),
                      //       Expanded(
                      //         flex: 4,
                      //         child: Image.asset(
                      //           'assets/images/dash_blackbuck_clean.png',
                      //           fit: BoxFit.contain,
                      //           height: 80,
                      //         ),
                      //       ),
                      //     ],
                      //   ),
                      // ),

                      // const SizedBox(height: 16),

                      // _buildQuickBookingActions(),

                      // const SizedBox(height: 20),

                      const Text(
                        'Available Vehicles ',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Tap a vehicle to configure requirements and request bids',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.w500,
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Fleet Cards
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _vehicles.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final v = _vehicles[index];
                          final isSelected = index == _selectedVehicleIndex;

                          return GestureDetector(
                            onTap: () {
                              setState(() => _selectedVehicleIndex = index);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isSelected
                                      ? const Color(0xFF4F46E5)
                                      : const Color(0xFFE2E8F0),
                                  width: isSelected ? 2.0 : 1.0,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: isSelected
                                        ? const Color(0xFF4F46E5)
                                            .withValues(alpha: 0.12)
                                        : Colors.black.withValues(alpha: 0.02),
                                    blurRadius: isSelected ? 12 : 6,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  // Vehicle Thumbnail
                                  Container(
                                    width: 64,
                                    height: 60,
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? const Color(0xFFEEF2FF)
                                          : const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    padding: const EdgeInsets.all(6),
                                    child: Image.asset(
                                      v['imagePath'] as String,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) => Icon(
                                        v['fallbackIcon'] as IconData,
                                        color: const Color(0xFF4F46E5),
                                        size: 30,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  // Specs Column
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                v['title'] as String,
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF0F172A),
                                                  letterSpacing: -0.2,
                                                ),
                                              ),
                                            ),
                                            Icon(
                                              isSelected
                                                  ? Icons.check_circle_rounded
                                                  : Icons
                                                      .radio_button_unchecked_rounded,
                                              color: isSelected
                                                  ? const Color(0xFF4F46E5)
                                                  : const Color(0xFFCBD5E1),
                                              size: 22,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${v['capacity']}  •  ${v['dimension']}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFF64748B),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 3),
                                              decoration: BoxDecoration(
                                                color:
                                                    (v['badgeColor'] as Color)
                                                        .withValues(alpha: 0.1),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                v['tag'] as String,
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color:
                                                      v['badgeColor'] as Color,
                                                ),
                                              ),
                                            ),
                                            const Spacer(),
                                            Text(
                                              v['fare'] as String,
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w800,
                                                color: Color(0xFF4F46E5),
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
                          );
                        },
                      ),

                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ),

            // Bottom Continue CTA Button
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                border: const Border(
                  top: BorderSide(color: Color(0xFFF1F5F9)),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, -3),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Selected Fleet',
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            selectedVehicle['title'] as String,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        selectedVehicle['capacity'] as String,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF4F46E5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _proceedToRequirements,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4F46E5),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(26),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Text(
                            'Select Requirements',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                          SizedBox(width: 8),
                          Icon(Icons.arrow_forward_rounded, size: 20),
                        ],
                      ),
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

  Widget _buildActiveConsignmentsSection() {
    final pendingList =
        _activeConsignments.where((e) => _isPendingStatus(e.status)).toList();
    final ongoingList =
        _activeConsignments.where((e) => _isOngoingStatus(e.status)).toList();

    final displayed = _consignmentFilter == 'pending'
        ? pendingList
        : (_consignmentFilter == 'ongoing' ? ongoingList : _activeConsignments);

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.inventory_2_rounded,
                      color: Color(0xFF2563EB),
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Active Consignments',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
              GestureDetector(
                onTap: () {
                  Navigator.pushNamed(context, MyShipmentsView.routeName)
                      .then((_) => _loadActiveConsignments());
                },
                child: const Text(
                  'View All',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF2563EB),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Filter Chips: All / Pending / Ongoing
          Row(
            children: [
              _buildConsignmentFilterChip(
                keyName: 'all',
                label: 'All (${_activeConsignments.length})',
                activeColor: const Color(0xFF2563EB),
              ),
              const SizedBox(width: 6),
              _buildConsignmentFilterChip(
                keyName: 'pending',
                label: 'Pending (${pendingList.length})',
                activeColor: const Color(0xFFD97706),
              ),
              const SizedBox(width: 6),
              _buildConsignmentFilterChip(
                keyName: 'ongoing',
                label: 'Ongoing (${ongoingList.length})',
                activeColor: const Color(0xFF059669),
              ),
            ],
          ),

          const SizedBox(height: 12),

          if (_isLoadingConsignments)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: Color(0xFF2563EB),
                  ),
                ),
              ),
            )
          else if (displayed.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.local_shipping_outlined,
                      size: 18, color: Color(0xFF94A3B8)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _consignmentFilter == 'pending'
                          ? 'No pending bid consignments'
                          : (_consignmentFilter == 'ongoing'
                              ? 'No ongoing consignments right now'
                              : 'No pending or ongoing consignments yet'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Column(
              children: displayed.take(2).map((item) {
                final isPending = _isPendingStatus(item.status);
                final Color badgeBg = isPending
                    ? const Color(0xFFFFFBEB)
                    : const Color(0xFFECFDF5);
                final Color badgeBorder = isPending
                    ? const Color(0xFFFDE68A)
                    : const Color(0xFFA7F3D0);
                final Color badgeText = isPending
                    ? const Color(0xFFB45309)
                    : const Color(0xFF047857);
                final String badgeLabel = isPending
                    ? 'PENDING'
                    : (item.status.toLowerCase() == 'in_transit'
                        ? 'ONGOING • IN TRANSIT'
                        : 'ONGOING');

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _openConsignment(item),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: badgeBg,
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(color: badgeBorder),
                                  ),
                                  child: Text(
                                    badgeLabel,
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      color: badgeText,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                ),
                                Text(
                                  item.totalEarnings.isNotEmpty
                                      ? item.totalEarnings
                                      : (item.bookingId ?? item.id),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                const Icon(Icons.trip_origin_rounded,
                                    size: 12, color: Color(0xFF10B981)),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '${item.loadingPoint} → ${item.unloadingPoint}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                ),
                                const Icon(Icons.chevron_right_rounded,
                                    size: 18, color: Color(0xFF94A3B8)),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Row(
                              children: [
                                const Icon(Icons.local_shipping_outlined,
                                    size: 12, color: Color(0xFF64748B)),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    '${item.truckType}${item.truckNumber?.isNotEmpty == true ? ' • ${item.truckNumber}' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                                if ((item.bookingId ?? item.id).isNotEmpty)
                                  Text(
                                    item.bookingId ?? item.id,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF2563EB),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildConsignmentFilterChip({
    required String keyName,
    required String label,
    required Color activeColor,
  }) {
    final isSelected = _consignmentFilter == keyName;
    return GestureDetector(
      onTap: () => setState(() => _consignmentFilter = keyName),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? activeColor : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            color: isSelected ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }
}
