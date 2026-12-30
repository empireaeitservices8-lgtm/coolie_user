import 'package:cooli/features/dashboard/view/main_navigation_view.dart';
import 'package:cooli/features/ride/repo/ride_repo.dart';
import 'package:cooli/features/ride/view_model/ride_view_model.dart';
import 'package:cooli/services/session_manager.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class RideRatingView extends StatefulWidget {
  static const String routeName = '/ride-rating';

  final int? bookingId;
  final int? userId;
  final int? driverId;
  final String? driverName;
  final String? driverPhoto;
  final String? vehicleNumber;
  final RideRepo? rideRepo;

  const RideRatingView({
    super.key,
    this.bookingId,
    this.userId,
    this.driverId,
    this.driverName,
    this.driverPhoto,
    this.vehicleNumber,
    this.rideRepo,
  });

  @override
  State<RideRatingView> createState() => _RideRatingViewState();
}

class _RideRatingViewState extends State<RideRatingView> {
  static const Color _navy = Color(0xFF0B2D6C);
  static const Color _softBlue = Color(0xFFE0EBFF);
  static const Color _starGold = Color(0xFFF5B400);

  late final RideRepo _repo;
  final TextEditingController _reviewController = TextEditingController();

  int _selectedRating = 5;
  bool _isSubmitting = false;
  bool _initializedArgs = false;

  int? _bookingId;
  int? _userId;
  int? _driverId;
  String _driverName = '';
  String _driverPhoto = '';
  String _vehicleNumber = '';

  @override
  void initState() {
    super.initState();
    _repo = widget.rideRepo ?? RideRepo();
    _bookingId = widget.bookingId;
    _userId = widget.userId;
    _driverId = widget.driverId;
    _driverName = widget.driverName?.trim() ?? '';
    _driverPhoto = widget.driverPhoto?.trim() ?? '';
    _vehicleNumber = widget.vehicleNumber?.trim() ?? '';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initializedArgs) return;
    _initializedArgs = true;

    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      _bookingId ??= _parseInt(args['bookingId']);
      _userId ??= _parseInt(args['userId']);
      _driverId ??= _parseInt(args['driverId']);
      if (_driverName.isEmpty && args['driverName'] != null) {
        _driverName = args['driverName'].toString().trim();
      }
      if (_driverPhoto.isEmpty && args['driverPhoto'] != null) {
        _driverPhoto = args['driverPhoto'].toString().trim();
      }
      if (_vehicleNumber.isEmpty && args['vehicleNumber'] != null) {
        _vehicleNumber = args['vehicleNumber'].toString().trim();
      }
    }

    final latest = context.read<RideViewModel>().latestBooking;
    if (latest != null) {
      if (_bookingId == null || _bookingId! <= 0) {
        _bookingId = latest.id;
      }
      if (_userId == null || _userId! <= 0) {
        _userId = latest.user;
      }
      if (_driverId == null || _driverId! <= 0) {
        _driverId = latest.driverId;
      }
      if (_driverName.isEmpty) {
        _driverName = latest.driverName?.trim() ?? '';
      }
      if (_driverPhoto.isEmpty) {
        _driverPhoto = latest.driverPhoto?.trim() ?? '';
      }
      if (_vehicleNumber.isEmpty) {
        _vehicleNumber = latest.vehicleNumber?.trim() ?? '';
      }
    }
  }

  int? _parseInt(dynamic val) {
    if (val == null) return null;
    if (val is int) return val;
    return int.tryParse(val.toString());
  }

  @override
  void dispose() {
    _reviewController.dispose();
    super.dispose();
  }

  void _goHome() {
    Navigator.pushNamedAndRemoveUntil(
      context,
      MainNavigationView.routeName,
      (route) => false,
    );
  }

  Future<void> _submitRating() async {
    if (_isSubmitting) return;

    final bookingId = _bookingId ?? 0;
    if (bookingId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Booking details unavailable for rating.'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final effectiveUserId = (_userId != null && _userId! > 0)
        ? _userId!
        : (await SessionManager().getLoggedInUserId() ?? 1);
    final effectiveDriverId =
        (_driverId != null && _driverId! > 0) ? _driverId! : 0;

    final result = await _repo.submitRideRating(
      userId: effectiveUserId,
      ratedEntityId: effectiveDriverId,
      bookingId: bookingId,
      rating: _selectedRating,
      review: _reviewController.text,
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (result.success) {
      context.read<RideViewModel>().setRating(_selectedRating);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
      _goHome();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final resolvedDriverName =
        _driverName.isNotEmpty ? _driverName : 'Your Driver';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _navy, size: 24),
          onPressed: _isSubmitting ? null : _goHome,
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - 24,
              ),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const SizedBox(height: 8),

                    // Top Taxi Icon with Sparkle Rays
                    SizedBox(
                      width: 128,
                      height: 132,
                      child: Stack(
                        alignment: Alignment.bottomCenter,
                        children: [
                          Positioned(
                            top: 0,
                            child: CustomPaint(
                              size: const Size(84, 24),
                              painter: _SparkleRaysPainter(),
                            ),
                          ),
                          Container(
                            width: 110,
                            height: 110,
                            decoration: const BoxDecoration(
                              color: _softBlue,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.local_taxi_rounded,
                              size: 56,
                              color: _navy,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    const Text(
                      'How was your ride?',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                        color: _navy,
                        letterSpacing: -0.3,
                      ),
                    ),

                    const SizedBox(height: 22),

                    // Driver Avatar
                    Container(
                      width: 84,
                      height: 84,
                      decoration: const BoxDecoration(
                        color: _softBlue,
                        shape: BoxShape.circle,
                      ),
                      child: ClipOval(
                        child: _driverPhoto.isNotEmpty
                            ? Image.network(
                                _driverPhoto,
                                width: 84,
                                height: 84,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Image.asset(
                                  'assets/images/ride_driver_avatar.png',
                                  fit: BoxFit.cover,
                                  filterQuality: FilterQuality.high,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.person_rounded,
                                    size: 48,
                                    color: _navy,
                                  ),
                                ),
                              )
                            : Image.asset(
                                'assets/images/ride_driver_avatar.png',
                                fit: BoxFit.cover,
                                filterQuality: FilterQuality.high,
                                errorBuilder: (_, __, ___) => const Icon(
                                  Icons.person_rounded,
                                  size: 48,
                                  color: _navy,
                                ),
                              ),
                      ),
                    ),

                    const SizedBox(height: 14),

                    // Driver Name
                    Text(
                      resolvedDriverName,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: _navy,
                      ),
                    ),

                    if (_vehicleNumber.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        _vehicleNumber,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF475569),
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],

                    const SizedBox(height: 22),

                    // 5 Interactive Rating Stars
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(5, (index) {
                        final starVal = index + 1;
                        final isSelected = starVal <= _selectedRating;
                        return GestureDetector(
                          onTap: _isSubmitting
                              ? null
                              : () => setState(() => _selectedRating = starVal),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            child: Icon(
                              isSelected
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              size: 44,
                              color: isSelected
                                  ? _starGold
                                  : const Color(0xFFCBD5E1),
                            ),
                          ),
                        );
                      }),
                    ),

                    const SizedBox(height: 24),

                    // Optional Comment Field
                    TextField(
                      controller: _reviewController,
                      enabled: !_isSubmitting,
                      minLines: 2,
                      maxLines: 3,
                      textCapitalization: TextCapitalization.sentences,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Color(0xFF0F172A),
                      ),
                      decoration: InputDecoration(
                        hintText: 'Add a comment (optional)...',
                        hintStyle: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFF94A3B8),
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: Color(0xFFCBD5E1),
                            width: 1.2,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: _navy,
                            width: 1.5,
                          ),
                        ),
                        disabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: Color(0xFFE2E8F0),
                            width: 1.2,
                          ),
                        ),
                      ),
                    ),

                    const Spacer(),
                    const SizedBox(height: 28),

                    // Submit Rating Button
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _isSubmitting ? null : _submitRating,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _navy,
                          disabledBackgroundColor:
                              _navy.withValues(alpha: 0.6),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'Submit Rating',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),

                    const SizedBox(height: 8),

                    // Skip Button
                    TextButton(
                      onPressed: _isSubmitting ? null : _goHome,
                      child: const Text(
                        'Skip',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: _navy,
                        ),
                      ),
                    ),

                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SparkleRaysPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF93C5FD)
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;

    final centerX = size.width / 2;
    canvas.drawLine(
      Offset(centerX, 2),
      Offset(centerX, 14),
      paint,
    );
    canvas.drawLine(
      Offset(centerX - 24, 8),
      Offset(centerX - 18, 18),
      paint,
    );
    canvas.drawLine(
      Offset(centerX + 24, 8),
      Offset(centerX + 18, 18),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
