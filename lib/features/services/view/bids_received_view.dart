import 'package:cooli/features/services/view/my_bookings_view.dart';
import 'package:cooli/utils/cooli_theme.dart';
import 'package:flutter/material.dart';
import 'package:cooli/features/services/model/blackbuck_bid_model.dart';
import 'package:cooli/features/services/repo/services_repo.dart';
import 'package:cooli/features/services/view/service_confirmed_view.dart';

class BidsReceivedView extends StatefulWidget {
  static const String routeName = '/bids-received';

  final String? loadId;
  final String? pickupLocation;
  final String? dropLocation;
  final String? materialType;
  final String? truckType;

  const BidsReceivedView({
    super.key,
    this.loadId,
    this.pickupLocation,
    this.dropLocation,
    this.materialType,
    this.truckType,
  });

  @override
  State<BidsReceivedView> createState() => _BidsReceivedViewState();
}

class _BidsReceivedViewState extends State<BidsReceivedView> {
  final ServicesRepo _repo = ServicesRepo();
  List<BlackbuckBidModel> _bids = [];
  bool _isLoading = true;
  bool _initializedArgs = false;
  String? _effectiveLoadId;
  String? _acceptedBidId;
  String? _processingBidId;
  String? _processingAction; // 'accept' | 'reject'

  @override
  void initState() {
    super.initState();
    _effectiveLoadId = widget.loadId?.trim();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initializedArgs) return;
    _initializedArgs = true;
    if (_effectiveLoadId == null || _effectiveLoadId!.isEmpty) {
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Map && args['loadId'] != null) {
        _effectiveLoadId = args['loadId'].toString().trim();
      }
    }
    _loadLiveBids();
  }

  Future<void> _loadLiveBids() async {
    final loadId = _effectiveLoadId ?? '';
    if (loadId.isEmpty) {
      if (mounted) {
        setState(() {
          _bids = [];
          _isLoading = false;
        });
      }
      return;
    }
    setState(() => _isLoading = true);
    final liveBids = await _repo.fetchBidsForLoad(loadId);
    if (mounted) {
      setState(() {
        _bids = liveBids;
        _isLoading = false;
      });
    }
  }

  void _showBidDetails(BlackbuckBidModel bid) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    width: 64,
                    height: 64,
                    color: const Color(0xFFF1F5F9),
                    padding: const EdgeInsets.all(6),
                    child: Image.asset(
                      bid.imagePath,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        bid.transporterName,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.star_rounded,
                              size: 18, color: Color(0xFFF59E0B)),
                          const SizedBox(width: 4),
                          Text(
                            '${bid.rating}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '(${bid.reviewsCount} reviews)',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Text(
                  bid.price,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF1E1B4B),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Divider(color: Color(0xFFF1F5F9)),
            const SizedBox(height: 16),
            _buildDetailRow(
                Icons.local_shipping_outlined, 'Truck Type', bid.vehicleType),
            const SizedBox(height: 12),
            _buildDetailRow(
                Icons.speed_rounded, 'Vehicle Number', bid.truckNumber),
            const SizedBox(height: 12),
            _buildDetailRow(Icons.person_outline_rounded, 'Assigned Driver',
                bid.driverName),
            const SizedBox(height: 12),
            _buildDetailRow(
                Icons.verified_outlined, 'Verification', bid.insuranceStatus,
                isHighlight: true),
            const SizedBox(height: 12),
            _buildDetailRow(Icons.timer_outlined, 'Estimated Arrival', bid.eta),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _processingBidId == bid.id
                        ? null
                        : () {
                            Navigator.pop(context);
                            _rejectBid(bid);
                          },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: const BorderSide(color: Color(0xFFEF4444)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text(
                      'Reject',
                      style: TextStyle(
                        color: Color(0xFFEF4444),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _processingBidId == bid.id
                        ? null
                        : () {
                            Navigator.pop(context);
                            _acceptBid(bid);
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF4F46E5),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 0,
                    ),
                    child: const Text(
                      'Accept',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value,
      {bool isHighlight = false}) {
    return Row(
      children: [
        Icon(icon, size: 18, color: const Color(0xFF64748B)),
        const SizedBox(width: 10),
        Text(label,
            style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w500)),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color:
                isHighlight ? const Color(0xFF16A34A) : const Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }

  Future<void> _acceptBid(BlackbuckBidModel bid) async {
    if (_processingBidId != null) return;
    setState(() {
      _processingBidId = bid.id;
      _processingAction = 'accept';
    });

    final result = await _repo.acceptBidWithResult(bid.id);
    if (!mounted) return;

    setState(() {
      _processingBidId = null;
      _processingAction = null;
    });

    if (!result.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      _acceptedBidId = bid.id;
    });

    final booking = result.booking;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: Color(0xFFEEF2FF),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_circle_rounded,
                  color: Color(0xFF4F46E5), size: 36),
            ),
            const SizedBox(height: 16),
            const Text(
              'Bid Accepted!',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'You have selected ${bid.transporterName} for ${bid.price}.\nThe transporter has been notified and is preparing the vehicle.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF64748B),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => MyBookingsView()),
                  );
                  // Navigator.pop(dialogCtx);
                  // Navigator.pushReplacement(
                  //   context,
                  //   MaterialPageRoute(
                  //     builder: (_) => ServiceConfirmedView(
                  //       bookingId: booking?.bookingId ?? bid.id,
                  //       truckNumber: booking?.truckNumber ?? bid.truckNumber,
                  //       driverName: booking?.contactPerson ?? bid.driverName,
                  //       driverPhone: booking?.phoneNumber ?? bid.driverPhone,
                  //       truckType: booking?.truckType ?? bid.vehicleType,
                  //       load: booking,
                  //     ),
                  //   ),
                  // );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4F46E5),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
                child: const Text('View Booking Status',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _rejectBid(BlackbuckBidModel bid) async {
    if (_processingBidId != null) return;
    setState(() {
      _processingBidId = bid.id;
      _processingAction = 'reject';
    });

    final result = await _repo.rejectBid(bid.id);
    if (!mounted) return;

    setState(() {
      _processingBidId = null;
      _processingAction = null;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.message),
        backgroundColor:
            result.success ? const Color(0xFF10B981) : const Color(0xFFEF4444),
        behavior: SnackBarBehavior.floating,
      ),
    );

    if (result.success) {
      await _loadLiveBids();
    }
  }

  @override
  Widget build(BuildContext context) {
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
          'Bids Received',
          style: CooliTextStyles.pageTitle,
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Section
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Center(
                child: Text(
                  _isLoading
                      ? 'Loading bids for your requirement...'
                      : 'You have ${_bids.length} bid${_bids.length == 1 ? '' : 's'} for your requirement',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Bids List
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF4F46E5),
                      ),
                    )
                  : _bids.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.gavel_rounded,
                                  size: 46, color: Color(0xFF94A3B8)),
                              const SizedBox(height: 10),
                              const Text(
                                'No bids received yet',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF334155),
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextButton(
                                onPressed: _loadLiveBids,
                                child: const Text('Refresh Bids'),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 6),
                          physics: const BouncingScrollPhysics(),
                          itemCount: _bids.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(height: 16),
                          itemBuilder: (context, index) {
                            final bid = _bids[index];
                            final bidStatus = bid.status.toLowerCase().trim();
                            final isAccepted = _acceptedBidId == bid.id ||
                                bidStatus == 'accepted';
                            final isRejected = bidStatus == 'rejected';
                            final isAlreadyResolved = isAccepted || isRejected;
                            final isAcceptingThis =
                                _processingBidId == bid.id &&
                                    _processingAction == 'accept';
                            final isRejectingThis =
                                _processingBidId == bid.id &&
                                    _processingAction == 'reject';

                            return Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: isAccepted
                                        ? const Color(0xFF4F46E5)
                                        : const Color(0xFFE2E8F0),
                                    width: isAccepted ? 1.8 : 1.0,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF0F172A)
                                          .withValues(alpha: 0.04),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Top Row: Vehicle Image, Details, and Price
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        // Thumbnail
                                        Container(
                                          width: 62,
                                          height: 54,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF1F5F9),
                                            borderRadius:
                                                BorderRadius.circular(14),
                                          ),
                                          padding: const EdgeInsets.all(4),
                                          child: Image.asset(
                                            bid.imagePath,
                                            fit: BoxFit.contain,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        // Transporter Name and Rating
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                "Bidder Name : ${bid.transporterName}",
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF0F172A),
                                                  letterSpacing: -0.2,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Row(
                                                children: [
                                                  const Icon(
                                                    Icons.star_rounded,
                                                    size: 16,
                                                    color: Color(0xFFF59E0B),
                                                  ),
                                                  const SizedBox(width: 3),
                                                  Text(
                                                    '${bid.rating}',
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: Color(0xFFD97706),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 3),
                                                  Text(
                                                    '(${bid.reviewsCount})',
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      color: Color(0xFF94A3B8),
                                                      fontWeight:
                                                          FontWeight.w500,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),

                                    const SizedBox(height: 12),
                                    // Price
                                    Text(
                                      "Bid Amount : ${bid.price}",
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFF0F172A),
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    // Text(
                                    //   "Phone: ${bid.driverPhone}",
                                    //   style: const TextStyle(
                                    //     fontSize: 17,
                                    //     fontWeight: FontWeight.w900,
                                    //     color: Color(0xFF0F172A),
                                    //     letterSpacing: -0.2,
                                    //   ),
                                    // ),

                                    // Middle Specs Row: Vehicle Type & ETA
                                    // Row(
                                    //   children: [
                                    //     Icon(
                                    //       Icons.local_shipping_outlined,
                                    //       size: 15,
                                    //       color: const Color(0xFF64748B),
                                    //     ),
                                    //     const SizedBox(width: 5),
                                    //     Text(
                                    //       bid.vehicleType,
                                    //       style: const TextStyle(
                                    //         fontSize: 12,
                                    //         color: Color(0xFF64748B),
                                    //         fontWeight: FontWeight.w600,
                                    //       ),
                                    //     ),
                                    //     const Spacer(),
                                    //     Icon(
                                    //       Icons.schedule_rounded,
                                    //       size: 15,
                                    //       color: const Color(0xFF4F46E5),
                                    //     ),
                                    //     const SizedBox(width: 5),
                                    //     Text(
                                    //       bid.eta,
                                    //       style: const TextStyle(
                                    //         fontSize: 12,
                                    //         color: Color(0xFF4F46E5),
                                    //         fontWeight: FontWeight.w700,
                                    //       ),
                                    //     ),
                                    //   ],
                                    // ),

                                    const SizedBox(height: 14),

                                    // Action Buttons: Reject & Accept (or Status Badge if resolved)
                                    if (isAlreadyResolved)
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 10),
                                        decoration: BoxDecoration(
                                          color: isAccepted
                                              ? const Color(0xFFEEF2FF)
                                              : const Color(0xFFFEF2F2),
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                        child: Center(
                                          child: Text(
                                            isAccepted
                                                ? 'BID ACCEPTED'
                                                : 'BID REJECTED',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              color: isAccepted
                                                  ? const Color(0xFF4F46E5)
                                                  : const Color(0xFFEF4444),
                                            ),
                                          ),
                                        ),
                                      )
                                    else
                                      Row(
                                        children: [
                                          Expanded(
                                            child: SizedBox(
                                              height: 38,
                                              child: OutlinedButton(
                                                onPressed:
                                                    _processingBidId != null
                                                        ? null
                                                        : () => _rejectBid(bid),
                                                style: OutlinedButton.styleFrom(
                                                  backgroundColor:
                                                      const Color(0xFFFEF2F2),
                                                  foregroundColor:
                                                      const Color(0xFFEF4444),
                                                  side: const BorderSide(
                                                      color: Color(0xFFFECACA)),
                                                  elevation: 0,
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            20),
                                                  ),
                                                  padding: EdgeInsets.zero,
                                                ),
                                                child: isRejectingThis
                                                    ? const SizedBox(
                                                        width: 16,
                                                        height: 16,
                                                        child:
                                                            CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                          color:
                                                              Color(0xFFEF4444),
                                                        ),
                                                      )
                                                    : const Text(
                                                        'Reject',
                                                        style: TextStyle(
                                                          fontSize: 13,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: SizedBox(
                                              height: 38,
                                              child: ElevatedButton(
                                                onPressed:
                                                    _processingBidId != null
                                                        ? null
                                                        : () => _acceptBid(bid),
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor:
                                                      const Color(0xFF4F46E5),
                                                  foregroundColor: Colors.white,
                                                  elevation: 0,
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            20),
                                                  ),
                                                  padding: EdgeInsets.zero,
                                                ),
                                                child: isAcceptingThis
                                                    ? const SizedBox(
                                                        width: 16,
                                                        height: 16,
                                                        child:
                                                            CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                          color: Colors.white,
                                                        ),
                                                      )
                                                    : const Text(
                                                        'Accept',
                                                        style: TextStyle(
                                                          fontSize: 13,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
