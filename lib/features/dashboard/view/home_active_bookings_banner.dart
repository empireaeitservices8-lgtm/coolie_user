import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cooli/features/porter/view/track_porter_view.dart';
import 'package:cooli/features/porter/view_model/porter_view_model.dart';
import 'package:cooli/features/ride/model/ride_model.dart';
import 'package:cooli/features/ride/view/ride_searching_driver_view.dart';
import 'package:cooli/features/ride/view/ride_tracking_view.dart';
import 'package:cooli/features/ride/view_model/ride_view_model.dart';
import 'package:cooli/utils/cooli_theme.dart';

class HomeActiveBookingsBanner extends StatefulWidget {
  const HomeActiveBookingsBanner({super.key});

  @override
  State<HomeActiveBookingsBanner> createState() =>
      HomeActiveBookingsBannerState();
}

class HomeActiveBookingsBannerState extends State<HomeActiveBookingsBanner> {
  //static const Duration _autoCloseDuration = Duration(seconds: 5000);

  static const Set<String> _terminalStatuses = {
    'delivered',
    'cancelled',
    'canceled',
    'completed',
    'failed',
    'rejected',
    'expired',
  };

  RideBookingData? _activeRide;
  Map<String, dynamic>? _activeConsignment;

  bool _showRideBanner = false;
  bool _showConsignmentBanner = false;

  Timer? _rideCloseTimer;
  Timer? _consignmentCloseTimer;

  int _rideBannerKey = 0;
  int _consignmentBannerKey = 0;

  bool _isTerminalStatus(String raw, [String? display]) {
    final s = raw.toLowerCase().trim();
    if (_terminalStatuses.contains(s) ||
        s.contains('cancel') ||
        s.contains('complet') ||
        s.contains('deliver')) {
      return true;
    }
    final d = (display ?? '').toLowerCase().trim();
    if (d.isNotEmpty &&
        (_terminalStatuses.contains(d) ||
            d.contains('cancel') ||
            d.contains('complet') ||
            d.contains('deliver'))) {
      return true;
    }
    return false;
  }

  RideBookingData? _pickLatestActiveRide(List<RideBookingData> bookings) {
    if (bookings.isEmpty) return null;
    final sorted = List<RideBookingData>.from(bookings)
      ..sort((a, b) {
        final dtA = DateTime.tryParse(a.createdAt ?? '');
        final dtB = DateTime.tryParse(b.createdAt ?? '');
        if (dtA != null && dtB != null) {
          return dtB.compareTo(dtA);
        }
        return b.id.compareTo(a.id);
      });
    final newest = sorted.first;
    return !_isTerminalStatus(newest.status) ? newest : null;
  }

  Map<String, dynamic>? _pickLatestActiveConsignment(
    List<Map<String, dynamic>> bookings,
    PorterViewModel vm,
  ) {
    if (bookings.isEmpty) return null;
    final sorted = bookings.map((b) => Map<String, dynamic>.from(b)).toList()
      ..sort((a, b) {
        final dtA = DateTime.tryParse(a['created_at']?.toString() ?? '');
        final dtB = DateTime.tryParse(b['created_at']?.toString() ?? '');
        if (dtA != null && dtB != null) {
          return dtB.compareTo(dtA);
        }
        final idA = int.tryParse(a['id']?.toString() ?? '') ?? 0;
        final idB = int.tryParse(b['id']?.toString() ?? '') ?? 0;
        return idB.compareTo(idA);
      });
    final newest = sorted.first;
    final isTerminal = _isTerminalStatus(
      (newest['status'] ?? '').toString(),
      newest['status_display']?.toString(),
    );
    if (isTerminal) return null;
    if (newest['vehicle_name'] == null) {
      newest['vehicle_name'] = vm.getVehicleName(newest['vehicle_type']);
    }
    if (newest['estimated_fare'] == null && newest['final_fare'] == null) {
      final distRaw = newest['distance_km'];
      final dist = distRaw is num
          ? distRaw.toDouble()
          : (double.tryParse(distRaw?.toString() ?? '') ?? 5.0);
      final vId = newest['vehicle_type']?.toString();
      final vMatch = vm.vehicles.where((v) => v.id == vId).firstOrNull;
      final base = vMatch?.basePrice ?? 300.0;
      final perKm = vMatch?.perKmRate ?? 15.0;
      newest['estimated_fare'] = base + (dist * perKm);
    }
    return newest;
  }

  @override
  void initState() {
    super.initState();
    final cachedRide = RideViewModel.cachedActiveRide;
    if (cachedRide != null && !_isTerminalStatus(cachedRide.status)) {
      _activeRide = cachedRide;
      _showRideBanner = true;
      _startRideAutoCloseTimer();
    } else {
      try {
        final rideVm = context.read<RideViewModel>();
        final latestRide = _pickLatestActiveRide(rideVm.rideBookings);
        if (latestRide != null) {
          _activeRide = latestRide;
          _showRideBanner = true;
          _startRideAutoCloseTimer();
        }
      } catch (_) {}
    }

    try {
      final porterVm = context.read<PorterViewModel>();
      final candidates = <Map<String, dynamic>>[
        ...porterVm.myBookings,
        if (porterVm.activeBooking != null) porterVm.activeBooking!,
      ];
      final latestConsignment =
          _pickLatestActiveConsignment(candidates, porterVm);
      if (latestConsignment != null) {
        _activeConsignment = latestConsignment;
        _showConsignmentBanner = true;
        _startConsignmentAutoCloseTimer();
      }
    } catch (_) {}

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        refresh();
      }
    });
  }

  @override
  void dispose() {
    _rideCloseTimer?.cancel();
    _consignmentCloseTimer?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    await Future.wait([
      _loadActiveRide(),
      _loadActiveConsignment(),
    ]);
  }

  void _startRideAutoCloseTimer() {
    _rideCloseTimer?.cancel();
    _rideBannerKey++;
    // _rideCloseTimer = Timer(_autoCloseDuration, () {
    //   if (!mounted) return;
    //   setState(() => _showRideBanner = false);
    // });
  }

  void _startConsignmentAutoCloseTimer() {
    _consignmentCloseTimer?.cancel();
    _consignmentBannerKey++;
    // _consignmentCloseTimer = Timer(_autoCloseDuration, () {
    //   if (!mounted) return;
    //   setState(() => _showConsignmentBanner = false);
    // });
  }

  void _dismissRideBanner() {
    _rideCloseTimer?.cancel();
    setState(() => _showRideBanner = false);
  }

  void _dismissConsignmentBanner() {
    _consignmentCloseTimer?.cancel();
    setState(() => _showConsignmentBanner = false);
  }

  Future<void> _loadActiveRide() async {
    try {
      final rideVm = context.read<RideViewModel>();
      final bookings = await rideVm.fetchUserRideBookings();
      if (!mounted) return;

      final latest = _pickLatestActiveRide(bookings);
      RideViewModel.setCachedActiveRide(latest);

      final hadVisible = _showRideBanner && _activeRide != null;
      setState(() {
        _activeRide = latest;
        if (latest == null) {
          _rideCloseTimer?.cancel();
          _showRideBanner = false;
        } else if (!hadVisible) {
          _showRideBanner = true;
          _startRideAutoCloseTimer();
        }
      });
    } catch (_) {
      // Provider unavailable or network error — keep UI unaffected.
    }
  }

  Future<void> _loadActiveConsignment() async {
    try {
      final vm = context.read<PorterViewModel>();
      await vm.fetchMyBookings();
      if (!mounted) return;

      final latest = _pickLatestActiveConsignment(vm.myBookings, vm);

      final hadVisible = _showConsignmentBanner && _activeConsignment != null;
      setState(() {
        _activeConsignment = latest;
        if (latest == null) {
          _consignmentCloseTimer?.cancel();
          _showConsignmentBanner = false;
        } else if (!hadVisible) {
          _showConsignmentBanner = true;
          _startConsignmentAutoCloseTimer();
        }
      });
    } catch (_) {
      // Provider unavailable or network error — keep UI unaffected.
    }
  }

  void _openActiveRide(RideBookingData booking) {
    if (booking.hasDriverAccepted) {
      Navigator.pushNamed(
        context,
        RideTrackingView.routeName,
        arguments: {
          'pickup': booking.pickupAddress,
          'drop': booking.dropAddress,
          'pickupLat':
              booking.pickupLatitude != 0.0 ? booking.pickupLatitude : null,
          'pickupLng':
              booking.pickupLongitude != 0.0 ? booking.pickupLongitude : null,
          'dropLat': booking.dropLatitude != 0.0 ? booking.dropLatitude : null,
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
          pickupLat:
              booking.pickupLatitude != 0.0 ? booking.pickupLatitude : null,
          pickupLng:
              booking.pickupLongitude != 0.0 ? booking.pickupLongitude : null,
          dropLat: booking.dropLatitude != 0.0 ? booking.dropLatitude : null,
          dropLng: booking.dropLongitude != 0.0 ? booking.dropLongitude : null,
          fare: booking.estimatedFare,
          paymentMethod: 'Cash',
        ),
      ),
    ).then((_) {
      if (mounted) _loadActiveRide();
    });
  }

  void _openActiveConsignment(Map<String, dynamic> consignment) {
    try {
      context.read<PorterViewModel>().setActiveBooking(consignment);
    } catch (_) {}
    Navigator.pushNamed(
      context,
      TrackPorterView.routeName,
      arguments: consignment,
    ).then((_) {
      if (mounted) _loadActiveConsignment();
    });
  }

  String _formatStatus(String raw) {
    final cleaned = raw.trim().replaceAll('_', ' ');
    if (cleaned.isEmpty) return 'Active';
    return cleaned
        .split(RegExp(r'\s+'))
        .map((w) => w.isEmpty
            ? ''
            : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  String _formatRoute(String from, String to, {required String fallback}) {
    final f = from.trim();
    final t = to.trim();
    if (f.isNotEmpty && t.isNotEmpty) return '$f → $t';
    if (f.isNotEmpty) return f;
    if (t.isNotEmpty) return t;
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final showRide = _showRideBanner &&
        _activeRide != null &&
        !_isTerminalStatus(_activeRide!.status);
    final showConsignment = _showConsignmentBanner &&
        _activeConsignment != null &&
        !_isTerminalStatus(
          (_activeConsignment!['status'] ?? '').toString(),
          _activeConsignment!['status_display']?.toString(),
        );

    return AnimatedSize(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeInOut,
      alignment: Alignment.topCenter,
      child: (!showRide && !showConsignment)
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showRide)
                    _buildBannerCard(
                      key: ValueKey('ride_banner_$_rideBannerKey'),
                      title: 'Active Ride',
                      statusLabel: _formatStatus(_activeRide!.status),
                      subtitle: _formatRoute(
                        _activeRide!.pickupAddress,
                        _activeRide!.dropAddress,
                        fallback: 'Ride #${_activeRide!.id}',
                      ),
                      icon: Icons.directions_car_rounded,
                      accentColor: CooliColors.rideBlue,
                      bgColor: const Color(0xFFEFF6FF),
                      borderColor: const Color(0xFFBFDBFE),
                      onTap: () => _openActiveRide(_activeRide!),
                      onClose: _dismissRideBanner,
                    ),
                  if (showRide && showConsignment) const SizedBox(height: 10),
                  if (showConsignment)
                    _buildBannerCard(
                      key:
                          ValueKey('consignment_banner_$_consignmentBannerKey'),
                      title: 'Active Consignment',
                      statusLabel: _formatStatus(
                        () {
                          final route = _activeConsignment!['route'];
                          if (route is Map) {
                            final stage = route['stage']?.toString().trim();
                            if (stage != null &&
                                stage.isNotEmpty &&
                                stage.toLowerCase() != 'null') {
                              return stage;
                            }
                          }
                          return (_activeConsignment!['status'] ?? '')
                              .toString();
                        }(),
                      ),
                      subtitle: _formatRoute(
                        (_activeConsignment!['pickup_address'] ?? '')
                            .toString(),
                        (_activeConsignment!['delivery_address'] ?? '')
                            .toString(),
                        fallback: 'Booking #${_activeConsignment!['id'] ?? ''}'
                            .trim(),
                      ),
                      icon: Icons.local_shipping_rounded,
                      accentColor: const Color(0xFF0D9488),
                      bgColor: const Color(0xFFF0FDFA),
                      borderColor: const Color(0xFF99F6E4),
                      onTap: () => _openActiveConsignment(_activeConsignment!),
                      onClose: _dismissConsignmentBanner,
                    ),
                ],
              ),
            ),
    );
  }

  Widget _buildBannerCard({
    required Key key,
    required String title,
    required String statusLabel,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required Color bgColor,
    required Color borderColor,
    required VoidCallback onTap,
    required VoidCallback onClose,
  }) {
    return Container(
      key: key,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: 0.10),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 11, 8, 10),
                child: Row(
                  children: [
                    // Leading icon with live dot
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: accentColor.withValues(alpha: 0.2),
                        ),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Icon(icon, color: accentColor, size: 21),
                          Positioned(
                            top: 5,
                            right: 5,
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 11),
                    // Details
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF0F172A),
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: accentColor.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  statusLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: accentColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF475569),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Track pill
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: accentColor,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Text(
                        'Track',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    // Dismiss button
                    IconButton(
                      onPressed: onClose,
                      tooltip: 'Close',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              // Subtle 30s auto-close countdown bar
              // TweenAnimationBuilder<double>(
              //   tween: Tween<double>(begin: 1.0, end: 0.0),
              // //  duration: _autoCloseDuration,
              //   builder: (context, value, _) {
              //     return LinearProgressIndicator(
              //       value: value,
              //       minHeight: 2.5,
              //       backgroundColor: borderColor.withValues(alpha: 0.35),
              //       valueColor: AlwaysStoppedAnimation<Color>(
              //         accentColor.withValues(alpha: 0.7),
              //       ),
              //     );
              //   },
              // ),
            ],
          ),
        ),
      ),
    );
  }
}
