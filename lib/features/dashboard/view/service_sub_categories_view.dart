import 'package:cooli/utils/cooli_theme.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cooli/features/dashboard/model/dashboard_model.dart';
import 'package:cooli/features/porter/view/book_porter_view.dart';
import 'package:cooli/features/porter/view/my_porter_bookings_view.dart';
import 'package:cooli/features/porter/view/track_porter_view.dart';
import 'package:cooli/features/porter/view_model/porter_view_model.dart';
import 'package:cooli/features/ride/view/plan_your_ride_view.dart';
import 'package:cooli/features/services/view/blackbuck_find_loads_view.dart';
import 'package:cooli/features/services/view/my_shipments_view.dart';
import 'package:cooli/features/services/view/post_truck_requirement_view.dart';

class ServiceSubCategoriesView extends StatelessWidget {
  final HomeServiceItem service;

  const ServiceSubCategoriesView({
    super.key,
    required this.service,
  });

  @override
  Widget build(BuildContext context) {
    final activeVehicles =
        service.vehicleTypes.where((v) => v.isActive).toList();
    final theme = _resolveTheme(service);
    final serviceTitle = service.displayName.trim().isNotEmpty
        ? service.displayName.trim()
        : service.name;
    final lowerName = service.name.toLowerCase();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Color(0xFF0F172A),
            size: 20,
          ),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Text(
          serviceTitle,
          style: CooliTextStyles.pageTitle,
        ),
        centerTitle: true,
        actions: [
          if (lowerName == 'goods')
            _ConsignmentTrackingActionButton(color: theme.accentColor)
          else if (lowerName == 'transport')
            IconButton(
              icon: Icon(
                Icons.local_shipping_outlined,
                color: theme.accentColor,
                size: 22,
              ),
              tooltip: 'My Shipments',
              onPressed: () =>
                  Navigator.pushNamed(context, MyShipmentsView.routeName),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Service Overview Header Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: theme.gradientColors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: theme.accentColor.withValues(alpha: 0.22),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${activeVehicles.length} ${activeVehicles.length == 1 ? 'OPTION' : 'OPTIONS'} AVAILABLE',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            serviceTitle,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.4,
                            ),
                          ),
                          if (service.description.trim().isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              service.description,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.9),
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 64,
                      height: 64,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Image.asset(
                        theme.headerImagePath,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Icon(
                          theme.headerIcon,
                          color: Colors.white,
                          size: 32,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 22),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Choose Category',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                      letterSpacing: -0.3,
                    ),
                  ),
                  if (lowerName == 'transport')
                    TextButton.icon(
                      onPressed: () => Navigator.pushNamed(
                        context,
                        BlackbuckFindLoadsView.routeName,
                      ),
                      icon: Icon(
                        Icons.search_rounded,
                        size: 16,
                        color: theme.accentColor,
                      ),
                      label: Text(
                        'Find Loads',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: theme.accentColor,
                        ),
                      ),
                    ),
                ],
              ),

              const SizedBox(height: 12),

              if (activeVehicles.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: const Center(
                    child: Text(
                      'No sub-categories available right now',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: activeVehicles.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    childAspectRatio: 0.90,
                  ),
                  itemBuilder: (context, index) {
                    final vehicle = activeVehicles[index];
                    return _SubCategoryCard(
                      vehicle: vehicle,
                      theme: theme,
                      imagePath: _resolveVehicleImagePath(vehicle),
                      fallbackIcon: _resolveVehicleFallbackIcon(vehicle),
                      onTap: () => _onVehicleSelected(context, vehicle),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _onVehicleSelected(BuildContext context, HomeVehicleTypeItem vehicle) {
    final lowerService = service.name.toLowerCase();
    if (lowerService == 'ride') {
      Navigator.pushNamed(
        context,
        PlanYourRideView.routeName,
        arguments: <String, dynamic>{
          'vehicleType': vehicle.name,
          'vehicleTypeId': vehicle.id,
        },
      );
      return;
    }

    if (lowerService == 'goods') {
      Navigator.pushNamed(
        context,
        BookPorterView.routeName,
        arguments: <String, dynamic>{
          'vehicleId': vehicle.id.toString(),
          'vehicleName': vehicle.name,
          'vehicleDescription': vehicle.description,
        },
      );
      return;
    }

    if (lowerService == 'transport') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PostTruckRequirementView(
            initialTruckType: vehicle.name,
          ),
        ),
      );
      return;
    }

    Navigator.pushNamed(
      context,
      BookPorterView.routeName,
      arguments: <String, dynamic>{
        'vehicleId': vehicle.id.toString(),
        'vehicleName': vehicle.name,
        'vehicleDescription': vehicle.description,
      },
    );
  }

  _ServiceSubCategoryTheme _resolveTheme(HomeServiceItem service) {
    final lower = service.name.toLowerCase();
    if (lower == 'goods') {
      return const _ServiceSubCategoryTheme(
        accentColor: Color(0xFF1D4ED8),
        softBgColor: Color(0xFFEFF6FF),
        borderColor: Color(0xFFDBEAFE),
        gradientColors: [Color(0xFF1E40AF), Color(0xFF2563EB)],
        headerImagePath: 'assets/images/dash_courier_van_clean.png',
        headerIcon: Icons.local_shipping_rounded,
      );
    }
    if (lower == 'transport') {
      return const _ServiceSubCategoryTheme(
        accentColor: Color(0xFF0F766E),
        softBgColor: Color(0xFFF0FDFA),
        borderColor: Color(0xFFCCFBF1),
        gradientColors: [Color(0xFF115E59), Color(0xFF0D9488)],
        headerImagePath: 'assets/images/dash_blackbuck_clean.png',
        headerIcon: Icons.local_shipping_rounded,
      );
    }
    if (lower == 'ride') {
      return const _ServiceSubCategoryTheme(
        accentColor: Color(0xFF15803D),
        softBgColor: Color(0xFFF0FDF4),
        borderColor: Color(0xFFDCFCE7),
        gradientColors: [Color(0xFF166534), Color(0xFF16A34A)],
        headerImagePath: 'assets/images/dash_ride_car_clean.png',
        headerIcon: Icons.directions_car_filled_rounded,
      );
    }
    return const _ServiceSubCategoryTheme(
      accentColor: Color(0xFF4F46E5),
      softBgColor: Color(0xFFEEF2FF),
      borderColor: Color(0xFFE0E7FF),
      gradientColors: [Color(0xFF3730A3), Color(0xFF4F46E5)],
      headerImagePath: 'assets/images/cooli_truck_exact.png',
      headerIcon: Icons.category_rounded,
    );
  }

  String _resolveVehicleImagePath(HomeVehicleTypeItem vehicle) {
    final iconKey = vehicle.icon.toLowerCase();
    final nameKey = vehicle.name.toLowerCase();

    if (iconKey == 'delivery_bike' ||
        nameKey.contains('bike delivery') ||
        nameKey.contains('bike')) {
      return 'assets/images/ride_vehicle_type_bike.png';
    }
    if (iconKey == 'auto' || nameKey.contains('auto')) {
      return 'assets/images/ride_vehicle_type_auto.png';
    }
    if (iconKey == 'premium_car' || nameKey.contains('premium')) {
      return 'assets/images/ride_vehicle_type_premium_car.png';
    }
    if (iconKey == 'car' || nameKey == 'car') {
      return 'assets/images/ride_vehicle_type_car.png';
    }
    if (iconKey == 'mini_truck' || nameKey.contains('mini')) {
      return 'assets/images/dash_courier_van_clean.png';
    }
    if (iconKey == 'pickup_truck' || nameKey.contains('pickup')) {
      return 'assets/images/pickup_3d.png';
    }
    if (iconKey == 'tata_ace' || nameKey.contains('tata')) {
      return 'assets/images/lorry_3d.png';
    }
    if (iconKey == 'small_truck' || nameKey.contains('small')) {
      return 'assets/images/truck_3d.png';
    }
    if (iconKey == 'medium_truck' || nameKey.contains('medium')) {
      return 'assets/images/cooli_truck_exact.png';
    }
    if (iconKey == 'large_truck' || nameKey.contains('large')) {
      return 'assets/images/splash_truck_clean.png';
    }
    if (iconKey == 'container' || nameKey.contains('container')) {
      return 'assets/images/dash_blackbuck_clean.png';
    }
    if (iconKey == 'trailer' || nameKey.contains('trailer')) {
      return 'assets/images/cooli_truck_splash_hd.png';
    }
    return 'assets/images/truck_3d.png';
  }

  IconData _resolveVehicleFallbackIcon(HomeVehicleTypeItem vehicle) {
    final iconKey = vehicle.icon.toLowerCase();
    final nameKey = vehicle.name.toLowerCase();
    if (iconKey.contains('bike') || nameKey.contains('bike')) {
      return Icons.two_wheeler_rounded;
    }
    if (iconKey.contains('auto') || nameKey.contains('auto')) {
      return Icons.electric_rickshaw_rounded;
    }
    if (iconKey.contains('car') || nameKey.contains('car')) {
      return Icons.directions_car_filled_rounded;
    }
    if (iconKey.contains('pickup') || nameKey.contains('pickup')) {
      return Icons.airport_shuttle_rounded;
    }
    if (iconKey.contains('container') || nameKey.contains('container')) {
      return Icons.inventory_2_rounded;
    }
    if (iconKey.contains('trailer') || nameKey.contains('trailer')) {
      return Icons.rv_hookup_rounded;
    }
    return Icons.local_shipping_rounded;
  }
}

class _ServiceSubCategoryTheme {
  final Color accentColor;
  final Color softBgColor;
  final Color borderColor;
  final List<Color> gradientColors;
  final String headerImagePath;
  final IconData headerIcon;

  const _ServiceSubCategoryTheme({
    required this.accentColor,
    required this.softBgColor,
    required this.borderColor,
    required this.gradientColors,
    required this.headerImagePath,
    required this.headerIcon,
  });
}

class _SubCategoryCard extends StatelessWidget {
  final HomeVehicleTypeItem vehicle;
  final _ServiceSubCategoryTheme theme;
  final String imagePath;
  final IconData fallbackIcon;
  final VoidCallback onTap;

  const _SubCategoryCard({
    required this.vehicle,
    required this.theme,
    required this.imagePath,
    required this.fallbackIcon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.borderColor, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: theme.accentColor.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          splashColor: theme.accentColor.withValues(alpha: 0.08),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Center(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: theme.softBgColor,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Image.asset(
                        imagePath,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                        errorBuilder: (_, __, ___) => Icon(
                          fallbackIcon,
                          size: 40,
                          color: theme.accentColor,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  vehicle.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  vehicle.description.isNotEmpty
                      ? vehicle.description
                      : 'Tap to book',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF64748B),
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ConsignmentTrackingActionButton extends StatefulWidget {
  final Color color;

  const _ConsignmentTrackingActionButton({required this.color});

  @override
  State<_ConsignmentTrackingActionButton> createState() =>
      _ConsignmentTrackingActionButtonState();
}

class _ConsignmentTrackingActionButtonState
    extends State<_ConsignmentTrackingActionButton> {
  static const Set<String> _terminalStatuses = {
    'delivered',
    'cancelled',
    'canceled',
    'completed',
    'failed',
    'rejected',
    'expired',
  };

  bool _isLoading = false;

  Future<void> _openLatestActiveConsignment() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);

    try {
      final vm = context.read<PorterViewModel>();
      await vm.fetchMyBookings();
      if (!mounted) return;

      final activeBookings = vm.myBookings.where((b) {
        final st = (b['status'] ?? '').toString().toLowerCase().trim();
        return !_terminalStatuses.contains(st);
      }).toList();

      activeBookings.sort((a, b) {
        final dtA = DateTime.tryParse(a['created_at']?.toString() ?? '');
        final dtB = DateTime.tryParse(b['created_at']?.toString() ?? '');
        if (dtA != null && dtB != null) {
          return dtB.compareTo(dtA);
        }
        final idA = int.tryParse(a['id']?.toString() ?? '') ?? 0;
        final idB = int.tryParse(b['id']?.toString() ?? '') ?? 0;
        return idB.compareTo(idA);
      });

      if (activeBookings.isEmpty) {
        Navigator.pushNamed(context, MyPorterBookingsView.routeName);
        return;
      }

      final latest = Map<String, dynamic>.from(activeBookings.first);
      if (latest['vehicle_name'] == null) {
        latest['vehicle_name'] = vm.getVehicleName(latest['vehicle_type']);
      }
      if (latest['estimated_fare'] == null && latest['final_fare'] == null) {
        final distRaw = latest['distance_km'];
        final dist = distRaw is num
            ? distRaw.toDouble()
            : (double.tryParse(distRaw?.toString() ?? '') ?? 5.0);
        final vId = latest['vehicle_type']?.toString();
        final vMatch = vm.vehicles.where((v) => v.id == vId).firstOrNull;
        final base = vMatch?.basePrice ?? 300.0;
        final perKm = vMatch?.perKmRate ?? 15.0;
        latest['estimated_fare'] = base + (dist * perKm);
      }

      vm.setActiveBooking(latest);
      Navigator.pushNamed(
        context,
        TrackPorterView.routeName,
        arguments: latest,
      );
    } catch (_) {
      if (mounted) {
        Navigator.pushNamed(context, MyPorterBookingsView.routeName);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Track Active Consignment',
      onPressed: _isLoading ? null : _openLatestActiveConsignment,
      icon: _isLoading
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(widget.color),
              ),
            )
          : Icon(
              Icons.receipt_long_rounded,
              color: widget.color,
              size: 22,
            ),
    );
  }
}
