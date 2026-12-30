import 'package:cooli/features/ride/model/rental_model.dart';
import 'package:cooli/features/ride/repo/rental_repo.dart';
import 'package:cooli/utils/colors.dart';
import 'package:cooli/utils/cooli_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

class RentalBookingDetailView extends StatefulWidget {
  final int bookingId;
  final RentalBookingModel? initialBooking;

  const RentalBookingDetailView({
    super.key,
    required this.bookingId,
    this.initialBooking,
  });

  @override
  State<RentalBookingDetailView> createState() =>
      _RentalBookingDetailViewState();
}

class _RentalBookingDetailViewState extends State<RentalBookingDetailView> {
  final RentalRepo _repo = RentalRepo();
  final AppColors _colors = AppColors();

  RentalBookingModel? _booking;
  bool _loading = true;
  bool _cancelling = false;
  bool _hasChanges = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _booking = widget.initialBooking;
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final res = await _repo.fetchRentalBookingDetail(
      bookingId: widget.bookingId,
    );
    if (!mounted) return;

    setState(() {
      _loading = false;
      if (res.booking != null) {
        _booking = res.booking;
      } else {
        _error = res.error ?? 'Unable to load booking details.';
      }
    });
  }

  Future<void> _confirmAndCancel() async {
    final booking = _booking;
    if (booking == null || _cancelling || !booking.isCancellable) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Cancel Rental Booking?',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        content: Text(
          'Are you sure you want to cancel rental booking #${booking.id}?',
          style: const TextStyle(fontSize: 14, color: CooliColors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Keep Booking'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Cancel Booking'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _cancelling = true);
    final res = await _repo.cancelRentalBooking(bookingId: booking.id);
    if (!mounted) return;

    setState(() => _cancelling = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.message),
        backgroundColor:
            res.success ? const Color(0xFF0F172A) : const Color(0xFFDC2626),
        behavior: SnackBarBehavior.floating,
      ),
    );

    if (res.success) {
      _hasChanges = true;
      await _loadDetail();
    }
  }

  String _money(double amount) => '₹${amount.toStringAsFixed(2)}';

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

  String _formatScheduled(String? iso) {
    if (iso == null || iso.trim().isEmpty) return 'Leave now';
    try {
      final dt = DateTime.parse(iso).toLocal();
      return DateFormat('EEE, d MMM yyyy • h:mm a').format(dt);
    } catch (_) {
      return iso;
    }
  }

  @override
  Widget build(BuildContext context) {
    final booking = _booking;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.pop(context, _hasChanges);
        }
      },
      child: Scaffold(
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
            onPressed: () => Navigator.pop(context, _hasChanges),
          ),
          title: Text(
            'Rental #${widget.bookingId}',
            style: CooliTextStyles.pageTitle,
          ),
          centerTitle: true,
          actions: [
            IconButton(
              tooltip: 'Refresh',
              onPressed: _loading ? null : _loadDetail,
              icon: const Icon(
                Icons.refresh_rounded,
                color: CooliColors.textDark,
              ),
            ),
          ],
        ),
        body: _loading && booking == null
            ? const Center(child: CircularProgressIndicator())
            : booking == null
                ? _buildErrorState()
                : RefreshIndicator(
                    onRefresh: _loadDetail,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                      children: [
                        if (_loading)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 10),
                            child: LinearProgressIndicator(minHeight: 2),
                          ),
                        if (_error != null) ...[
                          _ErrorBanner(message: _error!),
                          const SizedBox(height: 12),
                        ],
                        _buildSummaryHeader(booking),
                        const SizedBox(height: 14),
                        _buildLocationsCard(booking),
                        const SizedBox(height: 14),
                        _buildRentalPlanCard(booking),
                        const SizedBox(height: 14),
                        _buildDriverCard(booking),
                        const SizedBox(height: 14),
                        _buildFareAndPaymentCard(booking),
                      ],
                    ),
                  ),
        bottomNavigationBar: booking != null && booking.isCancellable
            ? SafeArea(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      top: BorderSide(color: CooliColors.borderLight),
                    ),
                  ),
                  child: SizedBox(
                    height: 52,
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _cancelling ? null : _confirmAndCancel,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFDC2626),
                        side: const BorderSide(
                          color: Color(0xFFFCA5A5),
                          width: 1.5,
                        ),
                        backgroundColor: const Color(0xFFFEF2F2),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: _cancelling
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFFDC2626),
                              ),
                            )
                          : const Icon(Icons.cancel_outlined, size: 20),
                      label: Text(
                        _cancelling ? 'Cancelling…' : 'Cancel Booking',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              )
            : null,
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 48,
              color: Color(0xFFEF4444),
            ),
            const SizedBox(height: 12),
            Text(
              _error ?? 'Unable to load booking details.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                color: CooliColors.textDark,
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: _loadDetail,
              style: ElevatedButton.styleFrom(
                backgroundColor: _colors.colorBlack,
                foregroundColor: Colors.white,
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryHeader(RentalBookingModel b) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CooliColors.borderLight),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: _colors.colorEDF2FF,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.car_rental_rounded,
              color: CooliColors.rideBlue,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${b.vehicleTypeName} • ${b.durationLabel}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: CooliColors.textDark,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  b.formattedCreatedAt,
                  style: const TextStyle(
                    fontSize: 12,
                    color: CooliColors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: _statusBg(b),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              b.displayStatus,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: _statusFg(b),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocationsCard(RentalBookingModel b) {
    return _SectionCard(
      title: 'Locations',
      icon: Icons.route_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _LocationTile(
            dotColor: const Color(0xFF10B981),
            label: 'PICKUP',
            address: b.pickupAddress.isNotEmpty
                ? b.pickupAddress
                : 'Pickup address unavailable',
            instructions: b.pickupInstructions,
          ),
          const Padding(
            padding: EdgeInsets.only(left: 5, top: 4, bottom: 4),
            child: SizedBox(
              height: 18,
              child: VerticalDivider(width: 1, thickness: 1.5),
            ),
          ),
          _LocationTile(
            dotColor: const Color(0xFFEF4444),
            label: 'DROP-OFF',
            address: b.dropAddress.isNotEmpty
                ? b.dropAddress
                : b.pickupAddress,
            instructions: b.dropInstructions,
          ),
        ],
      ),
    );
  }

  Widget _buildRentalPlanCard(RentalBookingModel b) {
    final pickupModeLabel = b.pickupMode == 'leave_later'
        ? 'Scheduled (${_formatScheduled(b.scheduledPickupTime)})'
        : 'Leave now';
    return _SectionCard(
      title: 'Rental Details',
      icon: Icons.calendar_month_rounded,
      child: Column(
        children: [
          _DetailRow('Duration', b.durationLabel),
          _DetailRow('Included Distance', b.includedDistanceLabel),
          _DetailRow('Rate', b.rateLabel),
          _DetailRow('Pickup Mode', pickupModeLabel),
          _DetailRow('Passengers', '${b.numberOfPassengers}'),
          if (b.startOtp != null && b.startOtp!.trim().isNotEmpty)
            _DetailRow('Start OTP', b.startOtp!, highlight: true),
        ],
      ),
    );
  }

  Widget _buildDriverCard(RentalBookingModel b) {
    final hasDriver =
        (b.driverPhoto != null && b.driverPhoto!.trim().isNotEmpty) ||
            (b.driverName != null && b.driverName!.trim().isNotEmpty) ||
            (b.driverMobile != null && b.driverMobile!.trim().isNotEmpty) ||
            (b.vehicleNumber != null && b.vehicleNumber!.trim().isNotEmpty);

    return _SectionCard(
      title: 'Driver & Vehicle',
      icon: Icons.person_pin_rounded,
      child: hasDriver
          ? Column(
              children: [
                if (b.driverPhoto != null && b.driverPhoto!.trim().isNotEmpty) ...[
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          shape: BoxShape.circle,
                          border: Border.all(color: CooliColors.borderLight),
                        ),
                        child: ClipOval(
                          child: Image.network(
                            b.driverPhoto!,
                            width: 52,
                            height: 52,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.person_rounded,
                              size: 28,
                              color: CooliColors.textMuted,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (b.driverName != null &&
                                      b.driverName!.trim().isNotEmpty)
                                  ? b.driverName!
                                  : 'Assigned Driver',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: CooliColors.textDark,
                              ),
                            ),
                            if (b.vehicleNumber != null &&
                                b.vehicleNumber!.trim().isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                b.vehicleNumber!,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: CooliColors.textMuted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ] else ...[
                  if (b.driverName != null && b.driverName!.trim().isNotEmpty)
                    _DetailRow('Driver Name', b.driverName!),
                  if (b.vehicleNumber != null &&
                      b.vehicleNumber!.trim().isNotEmpty)
                    _DetailRow('Vehicle Number', b.vehicleNumber!),
                ],
                if (b.driverMobile != null && b.driverMobile!.trim().isNotEmpty)
                  Row(
                    children: [
                      const SizedBox(
                        width: 130,
                        child: Text(
                          'Driver Mobile',
                          style: TextStyle(
                            fontSize: 13,
                            color: CooliColors.textMuted,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          b.driverMobile!,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: CooliColors.textDark,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Copy phone',
                        constraints: const BoxConstraints(),
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.copy_rounded, size: 17),
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: b.driverMobile!),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Driver number copied'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
              ],
            )
          : Text(
              b.isCancelled
                  ? 'Booking was cancelled before a driver was assigned.'
                  : 'Waiting for a driver to accept this rental request.',
              style: const TextStyle(
                fontSize: 13,
                color: CooliColors.textMuted,
                height: 1.4,
              ),
            ),
    );
  }

  Widget _buildFareAndPaymentCard(RentalBookingModel b) {
    final breakdown = b.fareBreakdown;
    final payMethod = (b.paymentMethod ?? b.payment?.paymentMethod ?? '')
        .trim()
        .toUpperCase();
    final payStatus = b.paymentStatus.trim();

    return _SectionCard(
      title: 'Fare & Payment',
      icon: Icons.payments_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (breakdown != null && breakdown.calculation.isNotEmpty)
            _DetailRow('Calculation', breakdown.calculation),
          _DetailRow('Starting Estimate', _money(b.startingEstimate)),
          _DetailRow(
            'Total Fare',
            _money(b.effectiveFare),
            highlight: true,
          ),
          _DetailRow(
            'Payment Status',
            payStatus.isNotEmpty
                ? '${payStatus[0].toUpperCase()}${payStatus.substring(1)}'
                : 'Pending',
          ),
          if (payMethod.isNotEmpty) _DetailRow('Payment Method', payMethod),
          if (b.paymentOptions.isNotEmpty)
            _DetailRow(
              'Payment Options',
              b.paymentOptions.map((e) => e.toUpperCase()).join(', '),
            ),
          if (breakdown != null && breakdown.terms.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              breakdown.terms,
              style: const TextStyle(
                fontSize: 12,
                color: CooliColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CooliColors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 19, color: CooliColors.textDark),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: CooliColors.textDark,
                ),
              ),
            ],
          ),
          const Divider(height: 20, color: CooliColors.borderLight),
          child,
        ],
      ),
    );
  }
}

class _LocationTile extends StatelessWidget {
  final Color dotColor;
  final String label;
  final String address;
  final String instructions;

  const _LocationTile({
    required this.dotColor,
    required this.label,
    required this.address,
    this.instructions = '',
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Container(
            width: 11,
            height: 11,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: CooliColors.textMuted,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                address,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: CooliColors.textDark,
                  height: 1.35,
                ),
              ),
              if (instructions.trim().isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  'Note: $instructions',
                  style: const TextStyle(
                    fontSize: 12,
                    color: CooliColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;

  const _DetailRow(this.label, this.value, {this.highlight = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: CooliColors.textMuted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: highlight ? 14 : 13,
                fontWeight: highlight ? FontWeight.w800 : FontWeight.w700,
                color: highlight
                    ? CooliColors.rideBlue
                    : CooliColors.textDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;

  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFCA5A5)),
      ),
      child: Text(
        message,
        style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13),
      ),
    );
  }
}
