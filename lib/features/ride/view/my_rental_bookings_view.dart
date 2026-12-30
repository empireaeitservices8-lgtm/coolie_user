import 'package:cooli/features/ride/model/rental_model.dart';
import 'package:cooli/features/ride/repo/rental_repo.dart';
import 'package:cooli/features/ride/view/rental_booking_detail_view.dart';
import 'package:cooli/services/session_manager.dart';
import 'package:cooli/utils/colors.dart';
import 'package:cooli/utils/cooli_theme.dart';
import 'package:flutter/material.dart';

class MyRentalBookingsView extends StatefulWidget {
  static const String routeName = '/my-rental-bookings';

  const MyRentalBookingsView({super.key});

  @override
  State<MyRentalBookingsView> createState() => _MyRentalBookingsViewState();
}

class _MyRentalBookingsViewState extends State<MyRentalBookingsView> {
  final RentalRepo _repo = RentalRepo();
  final AppColors _colors = AppColors();

  List<RentalBookingModel> _bookings = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadBookings();
  }

  Future<void> _loadBookings() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final userId = await SessionManager().getLoggedInUserId();
    if (!mounted) return;
    if (userId == null || userId <= 0) {
      setState(() {
        _loading = false;
        _error = 'Please sign in to view your rental bookings.';
      });
      return;
    }

    final res = await _repo.fetchRentalBookingsList(userId: userId);
    if (!mounted) return;

    setState(() {
      _bookings = res.bookings;
      _error = res.error;
      _loading = false;
    });
  }

  Future<void> _openBookingDetail(RentalBookingModel item) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => RentalBookingDetailView(
          bookingId: item.id,
          initialBooking: item,
        ),
      ),
    );
    if (changed == true && mounted) {
      _loadBookings();
    }
  }

  Color _statusBg(RentalBookingModel b) {
    final s = b.status.toLowerCase();
    if (s == 'cancelled' || s == 'canceled' || s == 'rejected') {
      return const Color(0xFFFEE2E2);
    }
    if (s == 'completed') return const Color(0xFFDCFCE7);
    if (s == 'driver_assigned' ||
        s == 'driver_arriving' ||
        s == 'driver_arrived' ||
        s == 'in_progress' ||
        s == 'started') {
      return const Color(0xFFDBEAFE);
    }
    return const Color(0xFFFEF3C7);
  }

  Color _statusFg(RentalBookingModel b) {
    final s = b.status.toLowerCase();
    if (s == 'cancelled' || s == 'canceled' || s == 'rejected') {
      return const Color(0xFFB91C1C);
    }
    if (s == 'completed') return const Color(0xFF15803D);
    if (s == 'driver_assigned' ||
        s == 'driver_arriving' ||
        s == 'driver_arrived' ||
        s == 'in_progress' ||
        s == 'started') {
      return const Color(0xFF1D4ED8);
    }
    return const Color(0xFFB45309);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: CooliColors.textDark,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'My Rental Bookings',
          style: CooliTextStyles.pageTitle,
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _loadBookings,
            icon: const Icon(
              Icons.refresh_rounded,
              color: CooliColors.textDark,
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: CooliColors.rideBlue,
        onRefresh: _loadBookings,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null && _bookings.isEmpty
                ? _buildErrorState()
                : _bookings.isEmpty
                    ? _buildEmptyState()
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                        itemCount: _bookings.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final item = _bookings[index];
                          return _buildBookingCard(item);
                        },
                      ),
      ),
    );
  }

  Widget _buildBookingCard(RentalBookingModel item) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: () => _openBookingDetail(item),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: CooliColors.borderLight),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: _colors.colorEDF2FF,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: (item.driverPhoto != null &&
                            item.driverPhoto!.trim().isNotEmpty)
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(
                              item.driverPhoto!,
                              width: 42,
                              height: 42,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.car_rental_rounded,
                                color: CooliColors.rideBlue,
                                size: 22,
                              ),
                            ),
                          )
                        : const Icon(
                            Icons.car_rental_rounded,
                            color: CooliColors.rideBlue,
                            size: 22,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Booking #${item.id} • ${item.durationLabel}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: CooliColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.formattedCreatedAt,
                          style: const TextStyle(
                            fontSize: 12,
                            color: CooliColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: _statusBg(item),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      item.displayStatus,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _statusFg(item),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 3),
                    child: Icon(
                      Icons.circle,
                      size: 9,
                      color: Color(0xFF10B981),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      item.pickupAddress.isNotEmpty
                          ? item.pickupAddress
                          : 'Pickup location',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: CooliColors.textDark,
                      ),
                    ),
                  ),
                ],
              ),
              if (item.dropAddress.isNotEmpty &&
                  item.dropAddress != item.pickupAddress) ...[
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 3),
                      child: Icon(
                        Icons.circle,
                        size: 9,
                        color: Color(0xFFEF4444),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        item.dropAddress,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          color: CooliColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const Divider(height: 22, color: CooliColors.borderLight),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    item.includedDistanceLabel,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: CooliColors.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Row(
                    children: [
                      Text(
                        '₹${item.effectiveFare.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: CooliColors.textDark,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: CooliColors.textMuted,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 120, 28, 28),
          child: Column(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: _colors.colorEDF2FF,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.car_rental_rounded,
                  size: 36,
                  color: CooliColors.rideBlue,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'No rental bookings yet',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: CooliColors.textDark,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Your upcoming and past vehicle rental bookings will appear here.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: CooliColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildErrorState() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 120, 28, 28),
          child: Column(
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 48,
                color: Color(0xFFEF4444),
              ),
              const SizedBox(height: 12),
              Text(
                _error ?? 'Unable to load rental bookings.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  color: CooliColors.textDark,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loadBookings,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _colors.colorBlack,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Try Again'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
