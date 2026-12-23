import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:cooli/features/activity/view_model/activity_view_model.dart';
import 'package:cooli/features/ride/service/ride_location_service.dart';
import 'package:cooli/features/ride/view/ride_map_picker_view.dart';
import 'package:cooli/features/services/model/transport_vehicle_type_model.dart';
import 'package:cooli/features/services/repo/services_repo.dart';
import 'package:cooli/features/services/view/service_confirmed_view.dart';
import 'package:cooli/features/services/view_model/services_view_model.dart';
import 'package:cooli/features/wallet/view_model/wallet_view_model.dart';
import 'package:cooli/services/session_manager.dart';
import 'package:cooli/widgets/cooli_widgets.dart';

class PostTruckRequirementView extends StatefulWidget {
  static const String routeName = '/post-truck-requirement';
  final String? initialTruckType;
  final String? initialWeight;
  final String? initialFare;
  final String? initialPickupLocation;
  final String? initialDropLocation;
  final double? pickupLat;
  final double? pickupLng;
  final double? dropLat;
  final double? dropLng;

  const PostTruckRequirementView({
    super.key,
    this.initialTruckType,
    this.initialWeight,
    this.initialFare,
    this.initialPickupLocation,
    this.initialDropLocation,
    this.pickupLat,
    this.pickupLng,
    this.dropLat,
    this.dropLng,
  });

  @override
  State<PostTruckRequirementView> createState() =>
      _PostTruckRequirementViewState();
}

class _PostTruckRequirementViewState extends State<PostTruckRequirementView> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final RideLocationService _locationService = RideLocationService();

  late final TextEditingController _pickupController;
  late final TextEditingController _dropController;
  late final TextEditingController _materialController;
  late final TextEditingController _weightController;
  late final TextEditingController _budgetController;
  final TextEditingController _cardHolderController = TextEditingController();
  final TextEditingController _cardNumberController = TextEditingController();
  final TextEditingController _cardExpiryController = TextEditingController();
  final TextEditingController _cardCvvController = TextEditingController();
  bool _obscureCardCvv = true;
  late String _truckType;
  String _pickupDateTime = '';
  String _pickupDateApi = '';
  String _pickupTimeApi = '';
  String _paymentMethod = '';
  bool _isFavorite = false;
  bool _isSubmitting = false;
  bool _submittedOnce = false;
  bool _isLoadingCurrentLocation = false;
  bool _userEditedPickup = false;
  bool _isSearchingPickup = false;
  bool _isSearchingDrop = false;
  Timer? _pickupSearchDebounce;
  Timer? _dropSearchDebounce;
  List<LocationResult> _pickupSuggestions = [];
  List<LocationResult> _dropSuggestions = [];
  double? _pickupLat;
  double? _pickupLng;
  double? _dropLat;
  double? _dropLng;

  String _cleanDisplayAddress(
    String? raw, {
    required String fallback,
  }) {
    if (raw == null || raw.trim().isEmpty) return fallback;
    final meaningful = raw
        .split(',')
        .map((s) => s.replaceAll(RegExp(r'\b\d{5,6}\b'), '').trim())
        .where((s) =>
            s.isNotEmpty &&
            s.toLowerCase() != 'india' &&
            (!RegExp(r'^[0-9A-Za-z/\-]{1,3}$').hasMatch(s) ||
                !RegExp(r'\d').hasMatch(s)))
        .toList();
    if (meaningful.isEmpty) return fallback;
    return meaningful.join(', ');
  }

  @override
  void initState() {
    super.initState();
    final hasInitialPickup = widget.initialPickupLocation != null &&
        widget.initialPickupLocation!.trim().isNotEmpty;
    final initialPickup = hasInitialPickup
        ? _cleanDisplayAddress(
            widget.initialPickupLocation,
            fallback: widget.initialPickupLocation!.trim(),
          )
        : '';
    final hasInitialDrop = widget.initialDropLocation != null &&
        widget.initialDropLocation!.trim().isNotEmpty;
    final initialDrop = hasInitialDrop
        ? _cleanDisplayAddress(
            widget.initialDropLocation,
            fallback: widget.initialDropLocation!.trim(),
          )
        : 'Bengaluru, Karnataka';
    _pickupLat = hasInitialPickup ? widget.pickupLat : null;
    _pickupLng = hasInitialPickup ? widget.pickupLng : null;
    _dropLat = widget.dropLat ?? 12.9716;
    _dropLng = widget.dropLng ?? 77.5946;
    _truckType = widget.initialTruckType ?? 'Open Body (20-30T)';
    final initialBudget =
        (widget.initialFare != null && widget.initialFare!.trim().isNotEmpty)
            ? widget.initialFare!.trim()
            : '';

    _pickupController = TextEditingController(text: initialPickup);
    _dropController = TextEditingController(text: initialDrop);
    _materialController = TextEditingController();
    _weightController = TextEditingController();
    _budgetController = TextEditingController(text: initialBudget);

    if (!hasInitialPickup) {
      _loadCurrentPickupLocation();
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final uid = await SessionManager().getUserId(fallback: 20);
      if (mounted) {
        context.read<WalletViewModel>().loadWalletData(userId: uid);
      }
    });
  }

  @override
  void dispose() {
    _pickupSearchDebounce?.cancel();
    _dropSearchDebounce?.cancel();
    _pickupController.dispose();
    _dropController.dispose();
    _materialController.dispose();
    _weightController.dispose();
    _budgetController.dispose();
    _cardHolderController.dispose();
    _cardNumberController.dispose();
    _cardExpiryController.dispose();
    _cardCvvController.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentPickupLocation({bool forceUpdate = false}) async {
    if (_isLoadingCurrentLocation) return;
    setState(() => _isLoadingCurrentLocation = true);
    try {
      final location = await _locationService.getCurrentClientLocation();
      if (!mounted) return;
      if (location != null &&
          location.latitude != 0 &&
          location.longitude != 0 &&
          (forceUpdate ||
              (!_userEditedPickup && _pickupController.text.trim().isEmpty))) {
        final formatted = _cleanDisplayAddress(
          location.fullAddress,
          fallback: location.title,
        );
        setState(() {
          _pickupController.text = formatted;
          _pickupLat = location.latitude;
          _pickupLng = location.longitude;
          _pickupSuggestions = [];
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingCurrentLocation = false);
      }
    }
  }

  void _onLocationQueryChanged(String value, {required bool isPickup}) {
    final trimmed = value.trim();
    if (isPickup) {
      _userEditedPickup = true;
      _pickupLat = null;
      _pickupLng = null;
      _pickupSearchDebounce?.cancel();
    } else {
      _dropLat = null;
      _dropLng = null;
      _dropSearchDebounce?.cancel();
    }

    if (trimmed.length < 2) {
      setState(() {
        if (isPickup) {
          _pickupSuggestions = [];
          _isSearchingPickup = false;
        } else {
          _dropSuggestions = [];
          _isSearchingDrop = false;
        }
      });
      return;
    }

    final timer = Timer(const Duration(milliseconds: 350), () async {
      if (!mounted) return;
      setState(() {
        if (isPickup) {
          _isSearchingPickup = true;
        } else {
          _isSearchingDrop = true;
        }
      });

      final results = await _locationService.searchPlaces(
        trimmed,
        originLat: _pickupLat,
        originLng: _pickupLng,
      );

      if (!mounted) return;
      final latestText =
          (isPickup ? _pickupController : _dropController).text.trim();
      if (latestText != trimmed) return;

      setState(() {
        if (isPickup) {
          _pickupSuggestions = results.take(5).toList();
          _isSearchingPickup = false;
        } else {
          _dropSuggestions = results.take(5).toList();
          _isSearchingDrop = false;
        }
      });
    });

    if (isPickup) {
      _pickupSearchDebounce = timer;
    } else {
      _dropSearchDebounce = timer;
    }
  }

  Future<void> _onSuggestionSelected(
    LocationResult item, {
    required bool isPickup,
  }) async {
    FocusScope.of(context).unfocus();
    final formatted = _cleanDisplayAddress(
      item.fullAddress,
      fallback: item.title,
    );

    setState(() {
      if (isPickup) {
        _userEditedPickup = true;
        _pickupController.text = formatted;
        _pickupSuggestions = [];
        _isSearchingPickup = false;
      } else {
        _dropController.text = formatted;
        _dropSuggestions = [];
        _isSearchingDrop = false;
      }
    });

    double? lat = item.latitude != 0 ? item.latitude : null;
    double? lng = item.longitude != 0 ? item.longitude : null;
    if (lat == null || lng == null) {
      final resolved = await _locationService.getPlaceCoordinates(
        placeId: item.placeId,
        query: item.fullAddress,
      );
      if (!mounted) return;
      if (resolved != null) {
        lat = resolved.latitude;
        lng = resolved.longitude;
      }
    }

    if (lat != null && lng != null && mounted) {
      setState(() {
        if (isPickup) {
          _pickupLat = lat;
          _pickupLng = lng;
        } else {
          _dropLat = lat;
          _dropLng = lng;
        }
      });
    }
  }

  Future<void> _pickLocationFromMap({required bool isPickup}) async {
    final controller = isPickup ? _pickupController : _dropController;
    final currentLat = isPickup ? _pickupLat : _dropLat;
    final currentLng = isPickup ? _pickupLng : _dropLng;

    final result = await Navigator.push<Object?>(
      context,
      MaterialPageRoute(
        builder: (_) => RideMapPickerView(
          isPickup: true,
          singleLocationOnly: true,
          initialAddress: controller.text.trim(),
          initialLat: currentLat,
          initialLng: currentLng,
        ),
      ),
    );

    if (!mounted || result == null) return;

    LocationResult? picked;
    if (result is LocationResult) {
      picked = result;
    } else if (result is RideMapSelectionResult) {
      picked = isPickup ? result.pickup : result.drop;
    }
    if (picked == null) return;

    final formatted = _cleanDisplayAddress(
      picked.fullAddress,
      fallback: picked.title,
    );
    setState(() {
      controller.text = formatted;
      if (isPickup) {
        _userEditedPickup = true;
        _pickupSuggestions = [];
        _pickupLat = picked!.latitude;
        _pickupLng = picked.longitude;
      } else {
        _dropSuggestions = [];
        _dropLat = picked!.latitude;
        _dropLng = picked.longitude;
      }
    });
  }

  void _showPaymentSelector() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (bottomSheetCtx) {
        return Consumer<WalletViewModel>(
          builder: (context, walletVM, _) {
            final balance = walletVM.balance;
            return Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SafeArea(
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
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Payment Method',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF2FF),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'Hire Truck',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF4F46E5),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Choose how you want to settle the freight fare',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 1. Cash on Delivery Option
                    _buildPaymentSelectorTile(
                      title: 'Cash on Delivery',
                      subtitle: 'Pay cash to transporter on unloading',
                      icon: Icons.payments_rounded,
                      color: const Color(0xFF16A34A),
                    ),

                    // 2. UPI Option
                    _buildPaymentSelectorTile(
                      title: 'UPI',
                      subtitle: 'Google Pay, PhonePe, Paytm, BHIM',
                      icon: Icons.account_balance_rounded,
                      color: const Color(0xFF2563EB),
                    ),

                    // 3. Card Option
                    _buildPaymentSelectorTile(
                      title: 'Card',
                      subtitle: 'Credit / Debit Card',
                      icon: Icons.credit_card_rounded,
                      color: const Color(0xFF7C3AED),
                    ),

                    // 3. Coolie Wallet Option
                    // _buildPaymentSelectorTile(
                    //   title: 'Coolie Wallet',
                    //   subtitle:
                    //       'Available Balance: ₹${balance.toStringAsFixed(2)}',
                    //   icon: Icons.account_balance_wallet_rounded,
                    //   color: Colors.purple,
                    //   badge: '₹${balance.toStringAsFixed(0)}',
                    // ),
                    const SizedBox(height: 10),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildPaymentSelectorTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    String? badge,
  }) {
    final isSelected = _paymentMethod == title;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isSelected ? color.withValues(alpha: 0.08) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSelected ? color : const Color(0xFFE2E8F0),
          width: isSelected ? 1.8 : 1.0,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: ListTile(
          onTap: () {
            setState(() => _paymentMethod = title);
            Navigator.pop(context);
          },
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          title: Row(
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: const Color(0xFF0F172A),
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.purple.shade50,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.purple.shade200),
                  ),
                  child: Text(
                    badge,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.purple,
                    ),
                  ),
                ),
              ],
            ],
          ),
          subtitle: Text(
            subtitle,
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          trailing: Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: isSelected ? color : const Color(0xFFCBD5E1),
                width: 2,
              ),
              color: isSelected ? color : Colors.transparent,
            ),
            child: isSelected
                ? const Icon(Icons.check, size: 14, color: Colors.white)
                : null,
          ),
        ),
      ),
    );
  }

  Widget _buildTextFieldCard({
    required IconData icon,
    required String label,
    required String hintText,
    required TextEditingController controller,
    TextInputType keyboardType = TextInputType.text,
    String? suffixText,
    ValueChanged<String>? onChanged,
    String? Function(String?)? validator,
    VoidCallback? onMapTap,
    String? mapTooltip,
    VoidCallback? onLocateTap,
    bool isLocating = false,
    bool isSearching = false,
    List<LocationResult> suggestions = const [],
    ValueChanged<LocationResult>? onSuggestionSelected,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.02),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF2FF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    color: const Color(0xFF4F46E5),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      TextFormField(
                        controller: controller,
                        keyboardType: keyboardType,
                        onChanged: onChanged,
                        validator: validator ??
                            (val) => (val == null || val.trim().isEmpty)
                                ? '${label.replaceAll(' *', '')} is required'
                                : null,
                        autovalidateMode: _submittedOnce
                            ? AutovalidateMode.onUserInteraction
                            : AutovalidateMode.disabled,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0F172A),
                          height: 1.3,
                        ),
                        decoration: InputDecoration(
                          hintText: isLocating
                              ? 'Detecting current location...'
                              : hintText,
                          hintStyle: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF94A3B8),
                          ),
                          suffixText: suffixText,
                          suffixStyle: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF4F46E5),
                          ),
                          isDense: true,
                          contentPadding:
                              const EdgeInsets.only(top: 4, bottom: 2),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          errorBorder: InputBorder.none,
                          focusedErrorBorder: InputBorder.none,
                          errorStyle: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFEF4444),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (onLocateTap != null) ...[
                  const SizedBox(width: 6),
                  Tooltip(
                    message: 'Use current location',
                    child: InkWell(
                      onTap: isLocating ? null : onLocateTap,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEEF2FF),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: isLocating
                            ? const Padding(
                                padding: EdgeInsets.all(10),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF4F46E5),
                                ),
                              )
                            : const Icon(
                                Icons.my_location_rounded,
                                color: Color(0xFF4F46E5),
                                size: 19,
                              ),
                      ),
                    ),
                  ),
                ],
                if (onMapTap != null) ...[
                  const SizedBox(width: 6),
                  Tooltip(
                    message: mapTooltip ?? 'Select from map',
                    child: InkWell(
                      onTap: onMapTap,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEEF2FF),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.location_pin,
                          color: Color(0xFF4F46E5),
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (isSearching || suggestions.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.06),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: isSearching && suggestions.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF4F46E5),
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: suggestions.length,
                      separatorBuilder: (_, __) => const Divider(
                        height: 1,
                        color: Color(0xFFF1F5F9),
                      ),
                      itemBuilder: (context, index) {
                        final item = suggestions[index];
                        return ListTile(
                          dense: true,
                          leading: const Icon(
                            Icons.place_outlined,
                            color: Color(0xFF4F46E5),
                            size: 20,
                          ),
                          title: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          subtitle: item.subtitle.isNotEmpty
                              ? Text(
                                  item.subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF64748B),
                                  ),
                                )
                              : null,
                          onTap: () => onSuggestionSelected?.call(item),
                        );
                      },
                    ),
            ),
        ],
      ),
    );
  }

  Widget _buildCardDetailsForm() {
    InputDecoration fieldDecoration({
      required String label,
      required String hint,
      required IconData icon,
      Widget? suffixIcon,
    }) {
      return InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: Color(0xFF64748B),
        ),
        hintStyle: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
          color: Color(0xFF94A3B8),
        ),
        prefixIcon: Icon(icon, size: 19, color: const Color(0xFF7C3AED)),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF7C3AED), width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFEF4444)),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFEF4444), width: 1.5),
        ),
        errorStyle: const TextStyle(
          fontSize: 11,
          color: Color(0xFFEF4444),
          fontWeight: FontWeight.w600,
        ),
      );
    }

    final autovalidate = _submittedOnce
        ? AutovalidateMode.onUserInteraction
        : AutovalidateMode.disabled;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFDDD6FE)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF7C3AED).withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F3FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.credit_card_rounded,
                  color: Color(0xFF7C3AED),
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Card Details',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      'Enter your credit or debit card information',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _cardHolderController,
            textCapitalization: TextCapitalization.words,
            autovalidateMode: autovalidate,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF0F172A),
            ),
            decoration: fieldDecoration(
              label: 'Cardholder Name *',
              hint: 'Name as on card',
              icon: Icons.person_outline_rounded,
            ),
            validator: (val) {
              if ((val ?? '').trim().isEmpty) {
                return 'Cardholder name is required';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _cardNumberController,
            keyboardType: TextInputType.number,
            autovalidateMode: autovalidate,
            inputFormatters: [
              _CardNumberInputFormatter(),
            ],
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF0F172A),
              letterSpacing: 1.0,
            ),
            decoration: fieldDecoration(
              label: 'Card Number *',
              hint: '1234 5678 9012 3456',
              icon: Icons.credit_card_outlined,
            ),
            validator: (val) {
              final digits = (val ?? '').replaceAll(RegExp(r'\D'), '');
              if (digits.isEmpty) {
                return 'Card number is required';
              }
              if (digits.length != 16) {
                return 'Enter a valid 16-digit card number';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _cardExpiryController,
                  keyboardType: TextInputType.number,
                  autovalidateMode: autovalidate,
                  inputFormatters: [
                    _CardExpiryInputFormatter(),
                  ],
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                  decoration: fieldDecoration(
                    label: 'Expiry (MM/YY) *',
                    hint: 'MM/YY',
                    icon: Icons.date_range_outlined,
                  ),
                  validator: (val) {
                    final trimmed = (val ?? '').trim();
                    if (trimmed.isEmpty) {
                      return 'Expiry is required';
                    }
                    final match = RegExp(r'^(0[1-9]|1[0-2])/(\d{2})$')
                        .firstMatch(trimmed);
                    if (match == null) {
                      return 'Use MM/YY format';
                    }
                    final month = int.parse(match.group(1)!);
                    final year = 2000 + int.parse(match.group(2)!);
                    final now = DateTime.now();
                    if (year < now.year ||
                        (year == now.year && month < now.month)) {
                      return 'Card has expired';
                    }
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _cardCvvController,
                  keyboardType: TextInputType.number,
                  obscureText: _obscureCardCvv,
                  autovalidateMode: autovalidate,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                    letterSpacing: 1.5,
                  ),
                  decoration: fieldDecoration(
                    label: 'CVV *',
                    hint: '•••',
                    icon: Icons.lock_outline_rounded,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureCardCvv
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 18,
                        color: const Color(0xFF94A3B8),
                      ),
                      onPressed: () =>
                          setState(() => _obscureCardCvv = !_obscureCardCvv),
                    ),
                  ),
                  validator: (val) {
                    final digits = (val ?? '').replaceAll(RegExp(r'\D'), '');
                    if (digits.isEmpty) {
                      return 'CVV is required';
                    }
                    if (digits.length < 3 || digits.length > 4) {
                      return 'Enter 3 or 4 digits';
                    }
                    return null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Row(
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 13,
                color: Color(0xFF64748B),
              ),
              SizedBox(width: 5),
              Text(
                'Card details are encrypted and secured.',
                style: TextStyle(
                  fontSize: 11,
                  color: Color(0xFF64748B),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRequirementCard({
    required IconData icon,
    required String label,
    required String value,
    String? hintText,
    String? errorText,
    required VoidCallback onTap,
  }) {
    final isEmpty = value.trim().isEmpty;
    final hasError = errorText != null && errorText.trim().isNotEmpty;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: hasError
                    ? const Color(0xFFEF4444)
                    : const Color(0xFFE2E8F0),
                width: hasError ? 1.4 : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.02),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Left Icon Box
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: hasError
                              ? const Color(0xFFFEF2F2)
                              : const Color(0xFFEEF2FF),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          icon,
                          color: hasError
                              ? const Color(0xFFEF4444)
                              : const Color(0xFF4F46E5),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      // Middle Labels
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              label,
                              style: TextStyle(
                                fontSize: 12,
                                color: hasError
                                    ? const Color(0xFFDC2626)
                                    : const Color(0xFF64748B),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              isEmpty ? (hintText ?? '') : value,
                              style: TextStyle(
                                fontSize: isEmpty ? 13.5 : 14,
                                fontWeight:
                                    isEmpty ? FontWeight.w500 : FontWeight.w700,
                                color: isEmpty
                                    ? const Color(0xFF94A3B8)
                                    : const Color(0xFF0F172A),
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Right Chevron
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Color(0xFF94A3B8),
                        size: 22,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (hasError) ...[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: Text(
                errorText,
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFFEF4444),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF8FAFC),
        elevation: 0,
        // leading: IconButton(
        //   icon: const Icon(Icons.arrow_back_rounded,
        //       color: Color(0xFF0F172A), size: 24),
        //   onPressed: () => Navigator.maybePop(context),
        // ),
        // actions: [
        //   IconButton(
        //     icon: Icon(
        //       _isFavorite
        //           ? Icons.favorite_rounded
        //           : Icons.favorite_border_rounded,
        //       color: _isFavorite
        //           ? const Color(0xFFEF4444)
        //           : const Color(0xFF475569),
        //       size: 24,
        //     ),
        //     onPressed: () {
        //       setState(() => _isFavorite = !_isFavorite);
        //       ScaffoldMessenger.of(context).showSnackBar(
        //         SnackBar(
        //           content: Text(_isFavorite
        //               ? 'Saved to requirement templates'
        //               : 'Removed from templates'),
        //           duration: const Duration(seconds: 1),
        //         ),
        //       );
        //     },
        //   ),
        //   const SizedBox(width: 6),
        //  ],
      ),
      body: Stack(
        children: [
          // Background soft gradient wave at bottom
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 180,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFFEEF2FF).withValues(alpha: 0.0),
                    const Color(0xFFE0E7FF).withValues(alpha: 0.6),
                    const Color(0xFFC7D2FE).withValues(alpha: 0.4),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // Scrollable Content
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Screen Title & Subtitle
                          const Text(
                            'Post Truck Requirement',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Tell us what you need. Transporters will bid on your requirement.',
                            style: TextStyle(
                              fontSize: 13,
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w500,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 20),

                          // 1. Pickup Location (auto-populated with current location + live suggestions)
                          _buildTextFieldCard(
                            icon: Icons.location_on_outlined,
                            label: 'Pickup Location *',
                            hintText: 'Enter pickup location or select on map',
                            controller: _pickupController,
                            onChanged: (val) =>
                                _onLocationQueryChanged(val, isPickup: true),
                            onLocateTap: () =>
                                _loadCurrentPickupLocation(forceUpdate: true),
                            isLocating: _isLoadingCurrentLocation,
                            onMapTap: () =>
                                _pickLocationFromMap(isPickup: true),
                            mapTooltip: 'Select pickup on map',
                            isSearching: _isSearchingPickup,
                            suggestions: _pickupSuggestions,
                            onSuggestionSelected: (item) =>
                                _onSuggestionSelected(item, isPickup: true),
                          ),

                          // 2. Drop Location (with live suggestions)
                          _buildTextFieldCard(
                            icon: Icons.pin_drop_outlined,
                            label: 'Drop Location *',
                            hintText: 'Enter drop location or select on map',
                            controller: _dropController,
                            onChanged: (val) =>
                                _onLocationQueryChanged(val, isPickup: false),
                            onMapTap: () =>
                                _pickLocationFromMap(isPickup: false),
                            mapTooltip: 'Select drop on map',
                            isSearching: _isSearchingDrop,
                            suggestions: _dropSuggestions,
                            onSuggestionSelected: (item) =>
                                _onSuggestionSelected(item, isPickup: false),
                          ),

                          // 3. Material Type (starts empty)
                          _buildTextFieldCard(
                            icon: Icons.inventory_2_outlined,
                            label: 'Material Type *',
                            hintText:
                                'e.g. Construction Material, Cement, Steel',
                            controller: _materialController,
                          ),

                          // 4. Load Weight in Tons
                          _buildTextFieldCard(
                            icon: Icons.scale_outlined,
                            label: 'Load Weight (Tons) *',
                            hintText: 'e.g. 20',
                            suffixText: 'Tons',
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            controller: _weightController,
                            validator: (val) {
                              final trimmed = val?.trim() ?? '';
                              if (trimmed.isEmpty) {
                                return 'Load weight in tons is required';
                              }
                              final digits =
                                  trimmed.replaceAll(RegExp(r'[^0-9.]'), '');
                              final numVal = double.tryParse(digits);
                              if (numVal == null || numVal <= 0) {
                                return 'Enter a valid load weight in tons (e.g. 20)';
                              }
                              return null;
                            },
                          ),

                          // 5. Pickup Date & Time
                          _buildRequirementCard(
                            icon: Icons.calendar_today_outlined,
                            label: 'Pickup Date & Time *',
                            value: _pickupDateTime,
                            hintText: 'Select pickup date & time',
                            errorText: _submittedOnce &&
                                    (_pickupDateTime.trim().isEmpty ||
                                        _pickupDateApi.trim().isEmpty ||
                                        _pickupTimeApi.trim().isEmpty)
                                ? 'Pickup Date & Time is required'
                                : null,
                            onTap: () async {
                              final now = DateTime.now();
                              final pickedDate = await showDatePicker(
                                context: context,
                                initialDate: now,
                                firstDate: now,
                                lastDate: now.add(const Duration(days: 90)),
                              );
                              if (pickedDate == null) return;
                              if (!context.mounted) return;
                              final pickedTime = await showTimePicker(
                                context: context,
                                initialTime:
                                    const TimeOfDay(hour: 10, minute: 0),
                              );
                              if (pickedTime == null) return;
                              if (!mounted) return;
                              setState(() {
                                final months = [
                                  'Jan',
                                  'Feb',
                                  'Mar',
                                  'Apr',
                                  'May',
                                  'Jun',
                                  'Jul',
                                  'Aug',
                                  'Sep',
                                  'Oct',
                                  'Nov',
                                  'Dec'
                                ];
                                final period = pickedTime.period == DayPeriod.am
                                    ? 'AM'
                                    : 'PM';
                                final hour = pickedTime.hourOfPeriod == 0
                                    ? 12
                                    : pickedTime.hourOfPeriod;
                                final minute = pickedTime.minute
                                    .toString()
                                    .padLeft(2, '0');
                                _pickupDateTime =
                                    '${pickedDate.day} ${months[pickedDate.month - 1]} ${pickedDate.year}, $hour:$minute $period';
                                _pickupDateApi =
                                    '${pickedDate.year}-${pickedDate.month.toString().padLeft(2, '0')}-${pickedDate.day.toString().padLeft(2, '0')}';
                                _pickupTimeApi =
                                    '${pickedTime.hour.toString().padLeft(2, '0')}:${pickedTime.minute.toString().padLeft(2, '0')}:00';
                              });
                            },
                          ),

                          // 6. Expected Fare / Budget
                          _buildTextFieldCard(
                            icon: Icons.currency_rupee_rounded,
                            label: 'Expected Fare / Budget *',
                            hintText: 'e.g. 20,000',
                            keyboardType: TextInputType.number,
                            controller: _budgetController,
                            validator: (val) {
                              final trimmed = (val ?? '').trim();
                              if (trimmed.isEmpty) {
                                return 'Expected Fare / Budget is required';
                              }
                              if (trimmed.contains('-') ||
                                  trimmed.contains('–')) {
                                return 'Enter a single budget amount (e.g. 20,000)';
                              }
                              final cleaned =
                                  trimmed.replaceAll(RegExp(r'[^0-9]'), '');
                              final parsed = int.tryParse(cleaned);
                              if (parsed == null || parsed <= 0) {
                                return 'Enter a valid budget amount (e.g. 20,000)';
                              }
                              return null;
                            },
                          ),

                          // 8. Payment Method (Cash, UPI, Wallet)
                          Consumer<WalletViewModel>(
                            builder: (context, walletVM, _) {
                              //final balance = walletVM.balance;
                              //final isWallet = _paymentMethod == 'Coolie Wallet';
                              return _buildRequirementCard(
                                icon: _paymentMethod == 'UPI'
                                    ? Icons.account_balance_rounded
                                    : (_paymentMethod == 'Card'
                                        ? Icons.credit_card_rounded
                                        : Icons.payments_rounded),
                                label: 'Payment Method *',
                                value: _paymentMethod,
                                hintText: 'Select payment method',
                                errorText: _submittedOnce &&
                                        _paymentMethod.trim().isEmpty
                                    ? 'Payment Method is required'
                                    : null,
                                onTap: _showPaymentSelector,
                              );
                            },
                          ),

                          if (_paymentMethod == 'Card') _buildCardDetailsForm(),

                          const SizedBox(height: 80),
                        ],
                      ),
                    ),
                  ),
                ),

                // Bottom Action CTA Button
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  color: Colors.transparent,
                  child: SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      onPressed: _isSubmitting
                          ? null
                          : () async {
                              if (!_submittedOnce) {
                                setState(() => _submittedOnce = true);
                              }
                              final formValid =
                                  _formKey.currentState?.validate() ?? false;

                              final pickupInput = _pickupController.text.trim();
                              final dropInput = _dropController.text.trim();
                              final materialInput =
                                  _materialController.text.trim();
                              final weightInput = _weightController.text.trim();
                              final budgetInput = _budgetController.text.trim();

                              if (!formValid ||
                                  pickupInput.isEmpty ||
                                  dropInput.isEmpty ||
                                  materialInput.isEmpty ||
                                  weightInput.isEmpty ||
                                  budgetInput.isEmpty ||
                                  _truckType.trim().isEmpty ||
                                  _pickupDateTime.trim().isEmpty ||
                                  _pickupDateApi.trim().isEmpty ||
                                  _pickupTimeApi.trim().isEmpty ||
                                  _paymentMethod.trim().isEmpty) {
                                showCooliToast(
                                  context,
                                  message: 'Please fill all required fields.',
                                  icon: Icons.warning_amber_rounded,
                                  iconColor: const Color(0xFFEF4444),
                                );
                                return;
                              }

                              final weightDigits = weightInput.replaceAll(
                                  RegExp(r'[^0-9.]'), '');
                              final weightNum = double.tryParse(weightDigits);
                              if (weightNum == null || weightNum <= 0) {
                                showCooliToast(
                                  context,
                                  message:
                                      'Please enter a valid load weight in tons (e.g. 20).',
                                  icon: Icons.warning_amber_rounded,
                                  iconColor: const Color(0xFFEF4444),
                                );
                                return;
                              }

                              final cleanFare =
                                  budgetInput.replaceAll('₹', '').trim();
                              final hasRange = cleanFare.contains('–') ||
                                  cleanFare.contains('-');
                              final parsedFare = hasRange
                                  ? null
                                  : int.tryParse(cleanFare.replaceAll(
                                      RegExp(r'[^0-9]'), ''));
                              if (parsedFare == null || parsedFare <= 0) {
                                showCooliToast(
                                  context,
                                  message:
                                      'Please enter a single budget amount (e.g. 20,000).',
                                  icon: Icons.warning_amber_rounded,
                                  iconColor: const Color(0xFFEF4444),
                                );
                                return;
                              }
                              final fareMin = parsedFare;
                              final fareMax = parsedFare;

                              if (_paymentMethod == 'Coolie Wallet') {
                                final walletVM =
                                    context.read<WalletViewModel>();
                                final balance = walletVM.balance;
                                if (balance < 500) {
                                  showDialog(
                                    context: context,
                                    builder: (dialogCtx) => AlertDialog(
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      title: const Text(
                                        'Insufficient Wallet Balance',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF0F172A),
                                        ),
                                      ),
                                      content: Text(
                                        'Your Coolie Wallet balance is ₹${balance.toStringAsFixed(2)}. An advance of ₹500 is required to confirm this truck requirement.',
                                        style: const TextStyle(
                                          fontSize: 14,
                                          color: Color(0xFF475569),
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () {
                                            Navigator.pop(dialogCtx);
                                            setState(() => _paymentMethod =
                                                'Cash on Delivery');
                                          },
                                          child: const Text('Use Cash'),
                                        ),
                                        ElevatedButton(
                                          onPressed: () =>
                                              Navigator.pop(dialogCtx),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor:
                                                const Color(0xFF4F46E5),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                          ),
                                          child: const Text('OK',
                                              style: TextStyle(
                                                  color: Colors.white)),
                                        ),
                                      ],
                                    ),
                                  );
                                  return;
                                }

                                // Deduct booking advance from wallet
                                await walletVM.deductFunds(
                                  amount: 500,
                                  title: 'Truck Booking Advance ($_truckType)',
                                );

                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        '₹500 advance deducted from Coolie Wallet. Remaining balance: ₹${walletVM.balance.toStringAsFixed(2)}',
                                      ),
                                      backgroundColor: const Color(0xFF10B981),
                                    ),
                                  );
                                }
                              }

                              setState(() => _isSubmitting = true);

                              try {
                                // 1. Determine user ID
                                int userId = 20;
                                try {
                                  final id = await SessionManager()
                                      .getLoggedInUserId();
                                  if (id != null && id > 0) userId = id;
                                } catch (_) {}

                                // 2. Cities, States & Coordinates
                                ({String location, String city, String state})
                                    parseAddress(String raw,
                                        {required String defaultCity,
                                        required String defaultState}) {
                                  if (raw.contains('682303')) {
                                    return (
                                      location: 'Kakkanad',
                                      city: 'Kakkanad',
                                      state: 'Keralam',
                                    );
                                  }
                                  final parts = raw
                                      .split(',')
                                      .map((s) => s
                                          .replaceAll(
                                              RegExp(r'\b\d{5,6}\b'), '')
                                          .trim())
                                      .where((s) =>
                                          s.isNotEmpty &&
                                          s.toLowerCase() != 'india')
                                      .toList();
                                  if (parts.isEmpty) {
                                    return (
                                      location: defaultCity,
                                      city: defaultCity,
                                      state: defaultState,
                                    );
                                  }
                                  final state = parts.length > 1
                                      ? parts.last
                                      : defaultState;
                                  final meaningful = parts
                                      .where((p) =>
                                          !RegExp(r'^[0-9A-Za-z/\-]{1,3}$')
                                              .hasMatch(p) ||
                                          !RegExp(r'\d').hasMatch(p))
                                      .toList();
                                  final city = meaningful.length > 1
                                      ? meaningful[meaningful.length - 2]
                                      : (meaningful.isNotEmpty
                                          ? meaningful.first
                                          : defaultCity);
                                  return (
                                    location: city,
                                    city: city,
                                    state: state,
                                  );
                                }

                                final pickupParsed = parseAddress(
                                  pickupInput,
                                  defaultCity: 'Kakkanad',
                                  defaultState: 'Keralam',
                                );
                                final pickupCity = pickupParsed.city;
                                final pickupState = pickupParsed.state;

                                final dropParsed = parseAddress(
                                  dropInput,
                                  defaultCity: 'Bengaluru',
                                  defaultState: 'Karnataka',
                                );
                                final dropCity = dropParsed.city;
                                final dropState = dropParsed.state;

                                if (_pickupLat == null || _pickupLng == null) {
                                  final resolved = await _locationService
                                      .getPlaceCoordinates(query: pickupInput);
                                  if (resolved != null) {
                                    _pickupLat = resolved.latitude;
                                    _pickupLng = resolved.longitude;
                                  }
                                }
                                if (_dropLat == null || _dropLng == null) {
                                  final resolved = await _locationService
                                      .getPlaceCoordinates(query: dropInput);
                                  if (resolved != null) {
                                    _dropLat = resolved.latitude;
                                    _dropLng = resolved.longitude;
                                  }
                                }

                                // 3. Truck & Material Slugs
                                final truckSlug = TransportVehicleTypeModel
                                    .resolveTruckTypeSlug(_truckType);
                                final materialSlug = TransportVehicleTypeModel
                                    .resolveMaterialTypeSlug(materialInput);

                                final loadData = <String, dynamic>{
                                  'user': userId,
                                  'pickup_location': pickupInput,
                                  'pickup_city': pickupCity,
                                  'pickup_state': pickupState,
                                  if (_pickupLat != null)
                                    'pickup_latitude': double.parse(
                                        _pickupLat!.toStringAsFixed(4)),
                                  if (_pickupLng != null)
                                    'pickup_longitude': double.parse(
                                        _pickupLng!.toStringAsFixed(4)),
                                  'drop_location': dropInput,
                                  'drop_city': dropCity,
                                  'drop_state': dropState,
                                  if (_dropLat != null)
                                    'drop_latitude': double.parse(
                                        _dropLat!.toStringAsFixed(4)),
                                  if (_dropLng != null)
                                    'drop_longitude': double.parse(
                                        _dropLng!.toStringAsFixed(4)),
                                  'material_type': materialSlug,
                                  'load_weight': weightNum,
                                  'truck_type': truckSlug,
                                  'pickup_date': _pickupDateApi,
                                  'pickup_time': _pickupTimeApi,
                                  'expected_fare_min': fareMin,
                                  'expected_fare_max': fareMax,
                                  'service_type': 'transport',
                                  'partner_type': 'truck_driver',
                                };

                                final result = await ServicesRepo()
                                    .createTransportLoad(loadData);

                                if (!context.mounted) return;

                                if (!result.success) {
                                  showCooliToast(
                                    context,
                                    message: result.message ??
                                        'Failed to post truck load requirement',
                                    icon: Icons.error_outline_rounded,
                                    iconColor: const Color(0xFFEF4444),
                                  );
                                  return;
                                }

                                try {
                                  context
                                      .read<ServicesViewModel>()
                                      .fetchTransportBookings(userId: userId);
                                } catch (_) {}
                                try {
                                  context
                                      .read<ActivityViewModel>()
                                      .loadActivities();
                                } catch (_) {}

                                final assignedBookingId =
                                    result.load?.bookingId ??
                                        result.loadId ??
                                        result.bookingId ??
                                        '';

                                showCooliToast(
                                  context,
                                  message: result.message ??
                                      'Truck load requirement posted successfully!',
                                  icon: Icons.check_circle_rounded,
                                  iconColor: const Color(0xFF10B981),
                                );

                                final cardDigits = _cardNumberController.text
                                    .replaceAll(RegExp(r'\D'), '');
                                final displayPaymentMethod = _paymentMethod ==
                                            'Card' &&
                                        cardDigits.length >= 4
                                    ? 'Card (•••• ${cardDigits.substring(cardDigits.length - 4)})'
                                    : _paymentMethod;

                                Navigator.pushReplacement(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => ServiceConfirmedView(
                                      bookingId: assignedBookingId,
                                      truckNumber:
                                          result.load?.truckNumber ?? '',
                                      driverName:
                                          result.load?.contactPerson ?? '',
                                      driverPhone:
                                          result.load?.phoneNumber ?? '',
                                      pickupTime: _pickupDateTime,
                                      truckType: _truckType,
                                      paymentMethod: displayPaymentMethod,
                                      load: result.load,
                                    ),
                                  ),
                                );
                              } catch (e) {
                                debugPrint(
                                    '[PostTruckRequirementView] submit error: $e');
                                if (!context.mounted) return;
                                showCooliToast(
                                  context,
                                  message:
                                      'Unable to post load requirement. Please try again.',
                                  icon: Icons.error_outline_rounded,
                                  iconColor: const Color(0xFFEF4444),
                                );
                              } finally {
                                if (mounted) {
                                  setState(() => _isSubmitting = false);
                                }
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4F46E5),
                        foregroundColor: Colors.white,
                        elevation: 4,
                        shadowColor:
                            const Color(0xFF4F46E5).withValues(alpha: 0.4),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28),
                        ),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: const [
                                Text(
                                  'Confirm Requirement',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Icon(Icons.arrow_forward_rounded, size: 20),
                              ],
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CardNumberInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final capped = digits.length > 16 ? digits.substring(0, 16) : digits;
    final buffer = StringBuffer();
    for (int i = 0; i < capped.length; i++) {
      if (i > 0 && i % 4 == 0) buffer.write(' ');
      buffer.write(capped[i]);
    }
    final formatted = buffer.toString();
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

class _CardExpiryInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final capped = digits.length > 4 ? digits.substring(0, 4) : digits;
    final formatted = capped.length > 2
        ? '${capped.substring(0, 2)}/${capped.substring(2)}'
        : capped;
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
