import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cooli/features/services/model/blackbuck_load_model.dart';
import 'package:cooli/features/services/repo/services_repo.dart';
import 'package:cooli/features/services/view/service_confirmed_view.dart';
import 'package:cooli/services/session_manager.dart';
import 'package:cooli/widgets/cooli_widgets.dart';

/// Live post-bid status screen shown immediately after a user submits a bid.
/// Polls the backend until the driver/transporter accepts the bid and a
/// TransportBooking is created, then automatically transitions to ServiceConfirmedView.
class BlackbuckBidStatusView extends StatefulWidget {
  static const String routeName = '/blackbuck-bid-status';

  final BlackbuckLoadModel load;
  final double bidAmount;
  final String estimatedDeliveryDate;
  final String? serverMessage;

  const BlackbuckBidStatusView({
    super.key,
    required this.load,
    required this.bidAmount,
    required this.estimatedDeliveryDate,
    this.serverMessage,
  });

  @override
  State<BlackbuckBidStatusView> createState() => _BlackbuckBidStatusViewState();
}

class _BlackbuckBidStatusViewState extends State<BlackbuckBidStatusView>
    with SingleTickerProviderStateMixin {
  static const Color _primaryBlue = Color(0xFF2563EB);
  static const Color _navy = Color(0xFF0F172A);

  final ServicesRepo _repo = ServicesRepo();
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnim;

  Timer? _pollTimer;
  bool _isChecking = false;
  bool _hasNavigated = false;
  bool _isDeclined = false;
  String _currentStatusLabel = 'Waiting for driver to accept your bid...';
  DateTime? _lastCheckedAt;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.92, end: 1.08).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _checkStatusOnce();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _checkStatusOnce(),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _checkStatusOnce({bool manual = false}) async {
    if (!mounted || _isChecking || _hasNavigated) return;
    setState(() => _isChecking = true);

    try {
      final loadId = widget.load.id.trim();
      BlackbuckLoadModel? latestLoad;
      if (loadId.isNotEmpty) {
        latestLoad = await _repo.fetchLoadDetail(loadId);
      }

      // Also check transport bookings for this user to find the newly created booking
      BlackbuckLoadModel? matchedBooking;
      final userId = await SessionManager().getLoggedInUserId();
      if (userId != null && userId > 0) {
        final bookings = await _repo.fetchTransportBookings(userId: userId);
        for (final b in bookings) {
          final sameLoadId = loadId.isNotEmpty &&
              (b.id == loadId ||
                  (widget.load.numericId != null &&
                      b.numericId == widget.load.numericId));
          if (sameLoadId && (b.bookingId?.isNotEmpty == true)) {
            matchedBooking = b;
            break;
          }
        }
      }

      if (!mounted || _hasNavigated) return;

      final effective = matchedBooking ?? latestLoad;
      final st = (effective?.status ?? '').toLowerCase().trim();

      setState(() {
        _lastCheckedAt = DateTime.now();
      });

      if (matchedBooking != null ||
          (effective != null &&
              (effective.isBidAccepted ||
                  st == 'confirmed' ||
                  st == 'in_transit' ||
                  st == 'delivered'))) {
        _navigateToConfirmed(effective!);
        return;
      }

      if (st == 'rejected' || st == 'cancelled') {
        _pollTimer?.cancel();
        _pulseController.stop();
        setState(() {
          _isDeclined = true;
          _currentStatusLabel = st == 'cancelled'
              ? 'This load was cancelled'
              : 'Your bid was not accepted by the driver';
        });
        return;
      }

      if (manual && mounted) {
        showCooliToast(
          context,
          message: 'Still waiting for driver confirmation',
          icon: Icons.hourglass_top_rounded,
          iconColor: _primaryBlue,
          duration: const Duration(seconds: 2),
        );
      }
    } catch (_) {
      // Keep polling on transient network errors
    } finally {
      if (mounted) {
        setState(() => _isChecking = false);
      }
    }
  }

  void _navigateToConfirmed(BlackbuckLoadModel confirmedLoad) {
    if (_hasNavigated || !mounted) return;
    _hasNavigated = true;
    _pollTimer?.cancel();

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceConfirmedView(
          bookingId: confirmedLoad.bookingId ?? confirmedLoad.id,
          truckNumber: confirmedLoad.truckNumber ?? '',
          driverName: confirmedLoad.contactPerson,
          driverPhone: confirmedLoad.phoneNumber,
          pickupTime: confirmedLoad.formattedPickupSchedule,
          truckType: confirmedLoad.truckType,
          paymentMethod: confirmedLoad.paymentTerms.isNotEmpty
              ? confirmedLoad.paymentTerms
              : 'Cash on Delivery',
          load: confirmedLoad,
        ),
      ),
    );
  }

  String _formatCurrency(double amount) {
    final whole = amount.toStringAsFixed(0);
    return '₹${whole.replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')}';
  }

  @override
  Widget build(BuildContext context) {
    final load = widget.load;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: _navy,
            size: 19,
          ),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: const Text(
          'Bid Status',
          style: TextStyle(
            color: _navy,
            fontSize: 17,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Refresh status',
            onPressed:
                _isChecking ? null : () => _checkStatusOnce(manual: true),
            icon: _isChecking
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _primaryBlue,
                    ),
                  )
                : const Icon(Icons.refresh_rounded, color: _primaryBlue),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 28),
          child: Column(
            children: [
              // Animated Hero Status Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: _isDeclined
                        ? const [Color(0xFF991B1B), Color(0xFFEF4444)]
                        : const [Color(0xFF0F172A), Color(0xFF1E3A8A), _primaryBlue],
                  ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: (_isDeclined
                              ? const Color(0xFFEF4444)
                              : _primaryBlue)
                          .withValues(alpha: 0.28),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    ScaleTransition(
                      scale: _isDeclined
                          ? const AlwaysStoppedAnimation(1.0)
                          : _pulseAnim,
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                            width: 2,
                          ),
                        ),
                        child: Icon(
                          _isDeclined
                              ? Icons.cancel_outlined
                              : Icons.local_shipping_rounded,
                          color: Colors.white,
                          size: 34,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _isDeclined ? 'Bid Not Accepted' : 'Bid Sent to Driver',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _currentStatusLabel,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFFDBEAFE),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        height: 1.4,
                      ),
                    ),
                    if (!_isDeclined) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _lastCheckedAt != null
                                  ? 'Auto-checking driver response...'
                                  : 'Connecting to driver...',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // Bid & Route Summary Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: [
                    BoxShadow(
                      color: _navy.withValues(alpha: 0.04),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Your Bid Summary',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: _navy,
                          ),
                        ),
                        if (load.id.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              load.id,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: _primaryBlue,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _buildSummaryRow(
                      Icons.trip_origin_rounded,
                      const Color(0xFF10B981),
                      'Loading Point',
                      load.loadingPoint.isNotEmpty ? load.loadingPoint : '--',
                    ),
                    const SizedBox(height: 10),
                    _buildSummaryRow(
                      Icons.location_on_rounded,
                      const Color(0xFFEF4444),
                      'Unloading Point',
                      load.unloadingPoint.isNotEmpty
                          ? load.unloadingPoint
                          : '--',
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Divider(color: Color(0xFFF1F5F9), height: 1),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: _buildMetricBox(
                            'Your Bid Amount',
                            _formatCurrency(widget.bidAmount),
                            highlight: true,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildMetricBox(
                            'Est. Delivery',
                            widget.estimatedDeliveryDate,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Live Progress Steps Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Next Steps',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _navy,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _buildStepItem(
                      title: 'Bid Submitted',
                      subtitle: 'Sent to driver with your quoted fare',
                      isCompleted: true,
                      isActive: false,
                      showLine: true,
                    ),
                    _buildStepItem(
                      title: 'Driver Confirmation',
                      subtitle: _isDeclined
                          ? 'Driver declined this bid'
                          : 'Waiting for driver to accept your bid',
                      isCompleted: false,
                      isActive: !_isDeclined,
                      isError: _isDeclined,
                      showLine: true,
                    ),
                    _buildStepItem(
                      title: 'Truck Assigned & Live Tracking',
                      subtitle:
                          'Booking confirmed with driver contact & truck number',
                      isCompleted: false,
                      isActive: false,
                      showLine: false,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 22),

              // Action Buttons
              if (!_isDeclined)
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: _isChecking
                        ? null
                        : () => _checkStatusOnce(manual: true),
                    icon: const Icon(Icons.refresh_rounded,
                        size: 18, color: Colors.white),
                    label: const Text(
                      'Check Driver Response',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primaryBlue,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton(
                  onPressed: () => Navigator.maybePop(context),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Back to Available Loads',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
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

  Widget _buildSummaryRow(
    IconData icon,
    Color iconColor,
    String label,
    String value,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: iconColor),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: _navy,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMetricBox(String label, String value, {bool highlight = false}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: highlight ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: highlight
              ? _primaryBlue.withValues(alpha: 0.25)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: highlight ? _primaryBlue : _navy,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepItem({
    required String title,
    required String subtitle,
    required bool isCompleted,
    required bool isActive,
    bool isError = false,
    required bool showLine,
  }) {
    final Color dotColor = isError
        ? const Color(0xFFEF4444)
        : (isCompleted
            ? const Color(0xFF10B981)
            : (isActive ? _primaryBlue : const Color(0xFFCBD5E1)));

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: (isCompleted || isActive || isError)
                    ? dotColor
                    : Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: dotColor, width: 2),
              ),
              child: isCompleted
                  ? const Icon(Icons.check, size: 13, color: Colors.white)
                  : isError
                      ? const Icon(Icons.close, size: 13, color: Colors.white)
                      : isActive
                          ? const Center(
                              child: SizedBox(
                                width: 8,
                                height: 8,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            )
                          : null,
            ),
            if (showLine)
              Container(
                width: 2,
                height: 30,
                color: isCompleted
                    ? const Color(0xFF10B981).withValues(alpha: 0.4)
                    : const Color(0xFFE2E8F0),
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: (isCompleted || isActive || isError)
                        ? _navy
                        : const Color(0xFF94A3B8),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
