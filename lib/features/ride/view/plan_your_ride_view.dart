import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:cooli/features/ride/service/ride_location_service.dart';
import 'package:cooli/features/ride/view/ride_booking_view.dart';
import 'package:cooli/features/ride/view/ride_map_picker_view.dart';
import 'package:cooli/features/ride/view_model/ride_view_model.dart';
import 'package:cooli/utils/app_palette.dart';
import 'package:cooli/utils/colors.dart';
import 'package:cooli/utils/cooli_theme.dart';

enum _ActiveLocationField { pickup, stop, drop }

class _StopEntry {
  final TextEditingController controller;
  final FocusNode focusNode;
  double? lat;
  double? lng;

  _StopEntry({String initialText = ''})
      : controller = TextEditingController(text: initialText),
        focusNode = FocusNode();

  void dispose() {
    controller.dispose();
    focusNode.dispose();
  }
}

class PlanYourRideView extends StatefulWidget {
  static const String routeName = '/plan-your-ride';

  final DateTime? initialScheduledTime;
  final String? initialPickupAddress;
  final double? initialPickupLat;
  final double? initialPickupLng;
  final String? selectedVehicleType;
  final String? bookingRouteName;

  const PlanYourRideView({
    super.key,
    this.initialScheduledTime,
    this.initialPickupAddress,
    this.initialPickupLat,
    this.initialPickupLng,
    this.selectedVehicleType,
    this.bookingRouteName,
  });

  @override
  State<PlanYourRideView> createState() => _PlanYourRideViewState();
}

class _PlanYourRideViewState extends State<PlanYourRideView> {
  final AppColors _appColors = AppColors();
  final RideLocationService _locationService = RideLocationService();

  late final TextEditingController _pickupController;
  late final TextEditingController _dropController;
  late final FocusNode _pickupFocusNode;
  late final FocusNode _dropFocusNode;

  final List<_StopEntry> _stops = [];
  int _activeStopIndex = -1;
  _ActiveLocationField _activeField = _ActiveLocationField.drop;

  double? _pickupLat;
  double? _pickupLng;
  bool _isLocatingPickup = false;

  DateTime? _scheduledDateTime;
  bool _isForMe = true;
  String _otherPassengerName = '';
  String _otherPassengerPhone = '';

  String? _cityFilter;
  List<LocationResult> _searchResults = [];
  bool _isSearching = false;
  bool _isLoadingMore = false;
  bool _isResolvingSelection = false;
  bool _hasSearched = false;
  Timer? _searchDebounce;
  int _searchRequestSeq = 0;

  bool _initializedArgs = false;
  String? _selectedVehicleType;
  String? _bookingRouteName;

  @override
  void initState() {
    super.initState();
    _selectedVehicleType = widget.selectedVehicleType;
    _bookingRouteName = widget.bookingRouteName;
    _scheduledDateTime = widget.initialScheduledTime;
    _pickupController =
        TextEditingController(text: widget.initialPickupAddress ?? '');
    _dropController = TextEditingController();
    _pickupLat = widget.initialPickupLat;
    _pickupLng = widget.initialPickupLng;

    _pickupFocusNode = FocusNode()
      ..addListener(() {
        if (_pickupFocusNode.hasFocus && mounted) {
          setState(() {
            _activeField = _ActiveLocationField.pickup;
            _activeStopIndex = -1;
          });
        }
      });

    _dropFocusNode = FocusNode()
      ..addListener(() {
        if (_dropFocusNode.hasFocus && mounted) {
          setState(() {
            _activeField = _ActiveLocationField.drop;
            _activeStopIndex = -1;
          });
        }
      });

    if (_pickupController.text.trim().isEmpty) {
      _detectCurrentPickup();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initializedArgs) return;
    _initializedArgs = true;

    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      final vehicleType = args['vehicleType']?.toString();
      if (vehicleType != null && vehicleType.trim().isNotEmpty) {
        _selectedVehicleType = vehicleType.trim();
      }
      final route = args['bookingRouteName']?.toString();
      if (route != null && route.trim().isNotEmpty) {
        _bookingRouteName = route.trim();
      }
      final scheduled = args['scheduledTime'];
      if (scheduled is DateTime && _scheduledDateTime == null) {
        _scheduledDateTime = scheduled;
      }
      final pickup = args['pickupAddress']?.toString();
      if (pickup != null &&
          pickup.trim().isNotEmpty &&
          _pickupController.text.trim().isEmpty) {
        _pickupController.text = pickup.trim();
        _pickupLat = args['pickupLat'] is num
            ? (args['pickupLat'] as num).toDouble()
            : _pickupLat;
        _pickupLng = args['pickupLng'] is num
            ? (args['pickupLng'] as num).toDouble()
            : _pickupLng;
      }
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _pickupController.dispose();
    _dropController.dispose();
    _pickupFocusNode.dispose();
    _dropFocusNode.dispose();
    for (final stop in _stops) {
      stop.dispose();
    }
    super.dispose();
  }

  Future<void> _detectCurrentPickup() async {
    setState(() => _isLocatingPickup = true);
    try {
      final loc = await _locationService.getCurrentClientLocation();
      if (!mounted) return;
      if (loc != null && _pickupController.text.trim().isEmpty) {
        setState(() {
          _pickupController.text = loc.fullAddress;
          _pickupLat = loc.latitude;
          _pickupLng = loc.longitude;
          _isLocatingPickup = false;
        });
      } else {
        setState(() => _isLocatingPickup = false);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLocatingPickup = false);
      }
    }
  }

  String get _activeQuery {
    switch (_activeField) {
      case _ActiveLocationField.pickup:
        return _pickupController.text.trim();
      case _ActiveLocationField.stop:
        if (_activeStopIndex >= 0 && _activeStopIndex < _stops.length) {
          return _stops[_activeStopIndex].controller.text.trim();
        }
        return '';
      case _ActiveLocationField.drop:
        return _dropController.text.trim();
    }
  }

  void _onQueryChanged(String value, _ActiveLocationField field,
      {int stopIndex = -1}) {
    setState(() {
      _activeField = field;
      _activeStopIndex = stopIndex;
      if (field == _ActiveLocationField.pickup) {
        _pickupLat = null;
        _pickupLng = null;
      } else if (field == _ActiveLocationField.stop &&
          stopIndex >= 0 &&
          stopIndex < _stops.length) {
        _stops[stopIndex].lat = null;
        _stops[stopIndex].lng = null;
      }
    });

    _searchDebounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      _searchRequestSeq++;
      setState(() {
        _searchResults = [];
        _isSearching = false;
        _hasSearched = false;
      });
      return;
    }

    _searchDebounce = Timer(const Duration(milliseconds: 500), () {
      _runLocationSearch(trimmed, includeMore: false);
    });
  }

  Future<void> _runLocationSearch(
    String query, {
    bool includeMore = false,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    final reqId = ++_searchRequestSeq;
    setState(() {
      if (includeMore) {
        _isLoadingMore = true;
      } else {
        _isSearching = true;
      }
    });

    final results = await _locationService.searchPlaces(
      trimmed,
      originLat: _pickupLat,
      originLng: _pickupLng,
      cityFilter: _cityFilter,
      includeMore: includeMore,
    );

    if (!mounted || reqId != _searchRequestSeq) return;

    setState(() {
      if (includeMore && _searchResults.isNotEmpty) {
        final existingKeys = _searchResults
            .map((e) =>
                '${e.title.toLowerCase().trim()}|${e.subtitle.toLowerCase().trim()}')
            .toSet();
        final merged = List<LocationResult>.from(_searchResults);
        for (final item in results) {
          final key =
              '${item.title.toLowerCase().trim()}|${item.subtitle.toLowerCase().trim()}';
          if (!existingKeys.contains(key)) {
            existingKeys.add(key);
            merged.add(item);
          }
        }
        _searchResults = merged;
      } else {
        _searchResults = results;
      }
      _isSearching = false;
      _isLoadingMore = false;
      _hasSearched = true;
    });
  }

  void _addStop() {
    if (_stops.length >= 2) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('You can add up to 2 stops'),
          backgroundColor: CooliColors.textDark,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      return;
    }

    final entry = _StopEntry();
    final idx = _stops.length;
    entry.focusNode.addListener(() {
      if (entry.focusNode.hasFocus && mounted) {
        final currentIdx = _stops.indexOf(entry);
        if (currentIdx != -1) {
          setState(() {
            _activeField = _ActiveLocationField.stop;
            _activeStopIndex = currentIdx;
          });
        }
      }
    });

    setState(() {
      _stops.add(entry);
      _activeField = _ActiveLocationField.stop;
      _activeStopIndex = idx;
      _searchResults = [];
      _hasSearched = false;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        entry.focusNode.requestFocus();
      }
    });
  }

  void _removeStop(int index) {
    if (index < 0 || index >= _stops.length) return;
    final removed = _stops.removeAt(index);
    removed.dispose();
    setState(() {
      if (_activeField == _ActiveLocationField.stop) {
        _activeField = _ActiveLocationField.drop;
        _activeStopIndex = -1;
      }
      _searchResults = [];
      _hasSearched = false;
    });
    _dropFocusNode.requestFocus();
  }

  void _clearDestination() {
    _searchDebounce?.cancel();
    _dropController.clear();
    setState(() {
      _activeField = _ActiveLocationField.drop;
      _activeStopIndex = -1;
      if (_activeField == _ActiveLocationField.drop) {
        _searchResults = [];
        _isSearching = false;
        _hasSearched = false;
      }
    });
    _dropFocusNode.requestFocus();
  }

  Future<void> _handleResultTap(LocationResult result) async {
    if (_isResolvingSelection) return;
    setState(() => _isResolvingSelection = true);

    double lat = result.latitude;
    double lng = result.longitude;

    if (lat == 0.0 || lng == 0.0) {
      final coords = await _locationService.getPlaceCoordinates(
        placeId: result.placeId,
        query: result.fullAddress,
      );
      if (coords != null) {
        lat = coords.latitude;
        lng = coords.longitude;
      }
    }

    if (!mounted) return;
    setState(() => _isResolvingSelection = false);

    final formatted = result.fullAddress;

    if (_activeField == _ActiveLocationField.pickup) {
      setState(() {
        _pickupController.text = formatted;
        _pickupLat = lat != 0.0 ? lat : null;
        _pickupLng = lng != 0.0 ? lng : null;
        _searchResults = [];
        _hasSearched = false;
        _activeField = _ActiveLocationField.drop;
      });
      _dropFocusNode.requestFocus();
      return;
    }

    if (_activeField == _ActiveLocationField.stop &&
        _activeStopIndex >= 0 &&
        _activeStopIndex < _stops.length) {
      setState(() {
        _stops[_activeStopIndex].controller.text = formatted;
        _stops[_activeStopIndex].lat = lat != 0.0 ? lat : null;
        _stops[_activeStopIndex].lng = lng != 0.0 ? lng : null;
        _searchResults = [];
        _hasSearched = false;
        _activeField = _ActiveLocationField.drop;
        _activeStopIndex = -1;
      });
      _dropFocusNode.requestFocus();
      return;
    }

    // Destination selected -> return to ride booking flow with selected destination
    _proceedToRideBookingFlow(
      dropAddress: formatted,
      dropLat: lat != 0.0 ? lat : null,
      dropLng: lng != 0.0 ? lng : null,
    );
  }

  void _proceedToRideBookingFlow({
    required String dropAddress,
    double? dropLat,
    double? dropLng,
  }) {
    final pickupText = _pickupController.text.trim();
    if (pickupText.isEmpty) {
      _dropController.text = dropAddress;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please enter or select a pickup location'),
          backgroundColor: CooliColors.textDark,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      _pickupFocusNode.requestFocus();
      return;
    }

    try {
      final vm = context.read<RideViewModel>();
      vm.setPickup(pickupText, lat: _pickupLat, lng: _pickupLng);
      vm.setDrop(dropAddress, lat: dropLat, lng: dropLng);
    } catch (_) {}

    final stopAddresses = _stops
        .map((s) => s.controller.text.trim())
        .where((text) => text.isNotEmpty)
        .toList();

    final passengerLabel = _isForMe
        ? 'For Me'
        : (_otherPassengerName.trim().isNotEmpty
            ? _otherPassengerName.trim()
            : 'Someone Else');

    Navigator.pushNamed(
      context,
      _bookingRouteName ?? RideBookingView.routeName,
      arguments: <String, dynamic>{
        if (_selectedVehicleType != null) 'vehicleType': _selectedVehicleType,
        'pickupAddress': pickupText,
        'pickupLat': _pickupLat,
        'pickupLng': _pickupLng,
        'dropAddress': dropAddress,
        'dropLat': dropLat,
        'dropLng': dropLng,
        if (_scheduledDateTime != null) 'scheduledTime': _scheduledDateTime,
        if (stopAddresses.isNotEmpty) 'stops': stopAddresses,
        'passengerLabel': passengerLabel,
        if (!_isForMe && _otherPassengerPhone.trim().isNotEmpty)
          'passengerPhone': _otherPassengerPhone.trim(),
      },
    );
  }

  Future<void> _openPickupTimeSheet(Color primaryBlue) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _appColors.colorWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: CooliColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'When do you want to be picked up?',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: CooliColors.textDark,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 14),
                _buildOptionTile(
                  icon: Icons.access_time_filled_rounded,
                  title: 'Pickup Now',
                  subtitle: 'Get a ride within minutes',
                  isSelected: _scheduledDateTime == null,
                  primaryBlue: primaryBlue,
                  onTap: () {
                    setState(() => _scheduledDateTime = null);
                    Navigator.pop(sheetCtx);
                  },
                ),
                const SizedBox(height: 10),
                _buildOptionTile(
                  icon: Icons.calendar_today_rounded,
                  title: 'Schedule Pickup Time',
                  subtitle: _scheduledDateTime != null
                      ? DateFormat('EEE, d MMM • h:mm a')
                          .format(_scheduledDateTime!)
                      : 'Choose a future date and time',
                  isSelected: _scheduledDateTime != null,
                  primaryBlue: primaryBlue,
                  onTap: () async {
                    Navigator.pop(sheetCtx);
                    await _pickScheduleDateTime(primaryBlue);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickScheduleDateTime(Color primaryBlue) async {
    final now = DateTime.now();
    final initialDate =
        _scheduledDateTime != null && !_scheduledDateTime!.isBefore(now)
            ? _scheduledDateTime!
            : now;

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: now,
      lastDate: now.add(const Duration(days: 30)),
      helpText: 'Select Pickup Date',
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
      helpText: 'Select Pickup Time',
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

    setState(() {
      _scheduledDateTime = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    });
  }

  Future<void> _openRiderSelectorSheet(Color primaryBlue) async {
    final nameController = TextEditingController(text: _otherPassengerName);
    final phoneController = TextEditingController(text: _otherPassengerPhone);
    bool tempForMe = _isForMe;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _appColors.colorWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  12,
                  20,
                  MediaQuery.of(ctx).viewInsets.bottom + 20,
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
                          color: CooliColors.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Who is riding?',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: CooliColors.textDark,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _buildOptionTile(
                      icon: Icons.person_rounded,
                      title: 'For Me',
                      subtitle: 'Book this ride for yourself',
                      isSelected: tempForMe,
                      primaryBlue: primaryBlue,
                      onTap: () {
                        setState(() {
                          _isForMe = true;
                        });
                        Navigator.pop(sheetCtx);
                      },
                    ),
                    const SizedBox(height: 10),
                    _buildOptionTile(
                      icon: Icons.group_add_rounded,
                      title: 'Someone Else',
                      subtitle: 'Book a ride for a friend or family member',
                      isSelected: !tempForMe,
                      primaryBlue: primaryBlue,
                      onTap: () {
                        setSheetState(() => tempForMe = false);
                      },
                    ),
                    if (!tempForMe) ...[
                      const SizedBox(height: 14),
                      TextField(
                        controller: nameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          labelText: 'Passenger Name',
                          hintText: 'Enter rider name',
                          filled: true,
                          fillColor: CooliColors.background,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide:
                                const BorderSide(color: CooliColors.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide:
                                const BorderSide(color: CooliColors.border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide:
                                BorderSide(color: primaryBlue, width: 1.5),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: phoneController,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: 'Phone Number (Optional)',
                          hintText: 'Enter rider mobile number',
                          filled: true,
                          fillColor: CooliColors.background,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide:
                                const BorderSide(color: CooliColors.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide:
                                const BorderSide(color: CooliColors.border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide:
                                BorderSide(color: primaryBlue, width: 1.5),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          onPressed: () {
                            setState(() {
                              _isForMe = false;
                              _otherPassengerName = nameController.text.trim();
                              _otherPassengerPhone =
                                  phoneController.text.trim();
                            });
                            Navigator.pop(sheetCtx);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryBlue,
                            foregroundColor: _appColors.colorWhite,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text(
                            'Confirm Rider',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    nameController.dispose();
    phoneController.dispose();
  }

  Future<void> _openDifferentCitySheet(Color primaryBlue) async {
    final cityController = TextEditingController(text: _cityFilter ?? '');
    List<LocationResult> cityResults = [];
    bool searchingCities = false;
    Timer? cityDebounce;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _appColors.colorWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  12,
                  20,
                  MediaQuery.of(ctx).viewInsets.bottom + 20,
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
                          color: CooliColors.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Search in a Different City',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: CooliColors.textDark,
                            letterSpacing: -0.3,
                          ),
                        ),
                        if (_cityFilter != null && _cityFilter!.isNotEmpty)
                          TextButton(
                            onPressed: () {
                              setState(() => _cityFilter = null);
                              Navigator.pop(sheetCtx);
                              if (_activeQuery.isNotEmpty) {
                                _runLocationSearch(_activeQuery);
                              }
                            },
                            child: Text(
                              'Reset',
                              style: TextStyle(
                                color: primaryBlue,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: cityController,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (val) {
                        final clean = val.trim();
                        if (clean.isEmpty) return;
                        setState(() => _cityFilter = clean);
                        Navigator.pop(sheetCtx);
                        if (_activeQuery.isNotEmpty) {
                          _runLocationSearch(_activeQuery);
                        }
                      },
                      onChanged: (val) {
                        cityDebounce?.cancel();
                        final q = val.trim();
                        if (q.isEmpty) {
                          setSheetState(() {
                            cityResults = [];
                            searchingCities = false;
                          });
                          return;
                        }
                        setSheetState(() => searchingCities = true);
                        cityDebounce =
                            Timer(const Duration(milliseconds: 500), () async {
                          final res = await _locationService.searchCities(q);
                          if (!ctx.mounted) return;
                          setSheetState(() {
                            cityResults = res;
                            searchingCities = false;
                          });
                        });
                      },
                      decoration: InputDecoration(
                        prefixIcon: Icon(
                          Icons.language_rounded,
                          color: primaryBlue,
                        ),
                        suffixIcon: cityController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () {
                                  cityController.clear();
                                  setSheetState(() {
                                    cityResults = [];
                                    searchingCities = false;
                                  });
                                },
                              )
                            : null,
                        hintText: 'Type city name to search...',
                        filled: true,
                        fillColor: CooliColors.background,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: CooliColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: CooliColors.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              BorderSide(color: primaryBlue, width: 1.5),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (searchingCities)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: primaryBlue,
                            ),
                          ),
                        ),
                      )
                    else if (cityResults.isNotEmpty)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 240),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: cityResults.length,
                          separatorBuilder: (_, __) => const Divider(
                            height: 1,
                            color: CooliColors.borderLight,
                          ),
                          itemBuilder: (context, index) {
                            final city = cityResults[index];
                            return Material(
                              color: Colors.transparent,
                              child: ListTile(
                                dense: true,
                                leading: Icon(
                                  Icons.location_city_rounded,
                                  color: primaryBlue,
                                  size: 20,
                                ),
                                title: Text(
                                  city.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: CooliColors.textDark,
                                  ),
                                ),
                                subtitle: city.subtitle.isNotEmpty
                                    ? Text(
                                        city.subtitle,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: CooliColors.textMuted,
                                        ),
                                      )
                                    : null,
                                onTap: () {
                                  setState(() => _cityFilter = city.title);
                                  Navigator.pop(sheetCtx);
                                  if (_activeQuery.isNotEmpty) {
                                    _runLocationSearch(_activeQuery);
                                  }
                                },
                              ),
                            );
                          },
                        ),
                      )
                    else if (cityController.text.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () {
                              final clean = cityController.text.trim();
                              setState(() => _cityFilter = clean);
                              Navigator.pop(sheetCtx);
                              if (_activeQuery.isNotEmpty) {
                                _runLocationSearch(_activeQuery);
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryBlue,
                              foregroundColor: _appColors.colorWhite,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                                'Search in "${cityController.text.trim()}"'),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    cityDebounce?.cancel();
    cityController.dispose();
  }

  Future<void> _handleGetMoreResults() async {
    final query = _activeQuery;
    if (query.isEmpty) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Enter a location first to get more results'),
          backgroundColor: CooliColors.textDark,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      return;
    }

    await _runLocationSearch(query, includeMore: true);
    if (!mounted) return;
    if (_searchResults.isEmpty) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No additional results found for "$query"'),
          backgroundColor: CooliColors.textDark,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  Future<void> _openSetLocationOnMap() async {
    final isPickingOrigin = _activeField == _ActiveLocationField.pickup;
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RideMapPickerView(
          isPickup: isPickingOrigin,
          singleLocationOnly: false,
          initialPickupAddress: _pickupController.text.trim().isNotEmpty
              ? _pickupController.text.trim()
              : null,
          initialPickupLat: _pickupLat,
          initialPickupLng: _pickupLng,
          initialDropAddress: _dropController.text.trim().isNotEmpty
              ? _dropController.text.trim()
              : null,
        ),
      ),
    );

    if (!mounted || result == null) return;

    if (result is RideMapSelectionResult) {
      if (result.pickup.title.isNotEmpty) {
        _pickupController.text = result.pickup.fullAddress;
        _pickupLat = result.pickup.latitude;
        _pickupLng = result.pickup.longitude;
      }

      if (_activeField == _ActiveLocationField.pickup) {
        setState(() {
          _searchResults = [];
          _hasSearched = false;
          _activeField = _ActiveLocationField.drop;
        });
        if (result.drop.title.isNotEmpty) {
          _proceedToRideBookingFlow(
            dropAddress: result.drop.fullAddress,
            dropLat: result.drop.latitude,
            dropLng: result.drop.longitude,
          );
        } else {
          _dropFocusNode.requestFocus();
        }
        return;
      }

      if (_activeField == _ActiveLocationField.stop &&
          _activeStopIndex >= 0 &&
          _activeStopIndex < _stops.length &&
          result.drop.title.isNotEmpty) {
        setState(() {
          _stops[_activeStopIndex].controller.text = result.drop.fullAddress;
          _stops[_activeStopIndex].lat = result.drop.latitude;
          _stops[_activeStopIndex].lng = result.drop.longitude;
          _searchResults = [];
          _hasSearched = false;
          _activeField = _ActiveLocationField.drop;
          _activeStopIndex = -1;
        });
        _dropFocusNode.requestFocus();
        return;
      }

      if (result.drop.title.isNotEmpty) {
        _proceedToRideBookingFlow(
          dropAddress: result.drop.fullAddress,
          dropLat: result.drop.latitude,
          dropLng: result.drop.longitude,
        );
      }
    } else if (result is LocationResult) {
      if (_activeField == _ActiveLocationField.pickup) {
        setState(() {
          _pickupController.text = result.fullAddress;
          _pickupLat = result.latitude;
          _pickupLng = result.longitude;
          _activeField = _ActiveLocationField.drop;
        });
        _dropFocusNode.requestFocus();
      } else {
        _proceedToRideBookingFlow(
          dropAddress: result.fullAddress,
          dropLat: result.latitude,
          dropLng: result.longitude,
        );
      }
    }
  }

  Widget _buildOptionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isSelected,
    required Color primaryBlue,
    required VoidCallback onTap,
  }) {
    return Material(
      color: isSelected ? _appColors.colorEDF2FF : CooliColors.background,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? primaryBlue : CooliColors.border,
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isSelected ? primaryBlue : _appColors.colorWhite,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 19,
                  color: isSelected ? _appColors.colorWhite : primaryBlue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: CooliColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: CooliColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                Icon(Icons.check_circle_rounded, color: primaryBlue, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<AppPalette>();
    final primaryBlue = palette?.primaryBlue ?? CooliColors.rideBlue;
    final softPillBg = _appColors.colorF5F5F5;
    final softBlueTint = _appColors.colorEDF2FF;

    final pickupTimeLabel = _scheduledDateTime == null
        ? 'Pickup Now'
        : DateFormat('d MMM, h:mm a').format(_scheduledDateTime!);

    final riderLabel = _isForMe
        ? 'For Me'
        : (_otherPassengerName.trim().isNotEmpty
            ? _otherPassengerName.trim()
            : 'Someone Else');

    final moreResultsLabel = _activeQuery.isNotEmpty
        ? 'Get more results for $_activeQuery'
        : 'Get More Results';

    return Scaffold(
      backgroundColor: _appColors.colorWhite,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Subtle top handle accent matching the clean sheet look
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 8, bottom: 4),
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: CooliColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

                // 1. Header: Back Arrow + "Plan Your Ride"
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.maybePop(context),
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: CooliColors.textDark,
                          size: 24,
                        ),
                        tooltip: 'Back',
                      ),
                      const Expanded(
                        child: Text(
                          'Plan Your Ride',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: CooliColors.textDark,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                ),

                // 2. Booking Options Row: "Pickup Now" & "For Me"
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 14),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      _buildBookingChip(
                        icon: Icons.access_time_filled_rounded,
                        label: pickupTimeLabel,
                        isHighlighted: _scheduledDateTime != null,
                        primaryBlue: primaryBlue,
                        bgColor: _scheduledDateTime != null
                            ? softBlueTint
                            : softPillBg,
                        onTap: () => _openPickupTimeSheet(primaryBlue),
                      ),
                      _buildBookingChip(
                        icon: Icons.person_rounded,
                        label: riderLabel,
                        isHighlighted: !_isForMe,
                        primaryBlue: primaryBlue,
                        bgColor: !_isForMe ? softBlueTint : softPillBg,
                        onTap: () => _openRiderSelectorSheet(primaryBlue),
                      ),
                    ],
                  ),
                ),

                // 3. Location Input Card + Outside "+" Add Stop Button
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: _appColors.colorWhite,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: CooliColors.textDark,
                              width: 1.6,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.03),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Left Route Marker & Connecting Line Column
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 14),
                                  child: Column(
                                    children: [
                                      _buildPickupMarker(primaryBlue),
                                      Expanded(
                                        child: Container(
                                          width: 1.8,
                                          margin: const EdgeInsets.symmetric(
                                              vertical: 3),
                                          color: CooliColors.textDark,
                                        ),
                                      ),
                                      for (int i = 0;
                                          i < _stops.length;
                                          i++) ...[
                                        _buildStopMarker(primaryBlue),
                                        Expanded(
                                          child: Container(
                                            width: 1.8,
                                            margin: const EdgeInsets.symmetric(
                                                vertical: 3),
                                            color: CooliColors.textDark,
                                          ),
                                        ),
                                      ],
                                      _buildDestinationMarker(primaryBlue),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),

                                // Right Editable Fields Column
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _buildLocationInputRow(
                                        controller: _pickupController,
                                        focusNode: _pickupFocusNode,
                                        hintText: _isLocatingPickup
                                            ? 'Fetching current location...'
                                            : 'Enter pickup location',
                                        showClear: _pickupFocusNode.hasFocus &&
                                            _pickupController.text.isNotEmpty,
                                        onChanged: (val) => _onQueryChanged(
                                            val, _ActiveLocationField.pickup),
                                        onClear: () {
                                          _pickupController.clear();
                                          _onQueryChanged(
                                              '', _ActiveLocationField.pickup);
                                        },
                                      ),
                                      for (int i = 0;
                                          i < _stops.length;
                                          i++) ...[
                                        const Divider(
                                          height: 1,
                                          color: CooliColors.border,
                                        ),
                                        _buildLocationInputRow(
                                          controller: _stops[i].controller,
                                          focusNode: _stops[i].focusNode,
                                          hintText: 'Add a stop',
                                          showClear: true,
                                          onChanged: (val) => _onQueryChanged(
                                            val,
                                            _ActiveLocationField.stop,
                                            stopIndex: i,
                                          ),
                                          onClear: () => _removeStop(i),
                                        ),
                                      ],
                                      const Divider(
                                        height: 1,
                                        color: CooliColors.border,
                                      ),
                                      _buildLocationInputRow(
                                        controller: _dropController,
                                        focusNode: _dropFocusNode,
                                        hintText: 'Where to?',
                                        autofocus: true,
                                        showClear:
                                            _dropController.text.isNotEmpty,
                                        onChanged: (val) => _onQueryChanged(
                                            val, _ActiveLocationField.drop),
                                        onClear: _clearDestination,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),

                      // // "+" Add Stop Button outside the location card
                      // Material(
                      //   color: softPillBg,
                      //   shape: const CircleBorder(),
                      //   child: InkWell(
                      //     onTap: _addStop,
                      //     customBorder: const CircleBorder(),
                      //     child: Container(
                      //       width: 38,
                      //       height: 38,
                      //       alignment: Alignment.center,
                      //       child: const Icon(
                      //         Icons.add_rounded,
                      //         color: CooliColors.textDark,
                      //         size: 22,
                      //       ),
                      //     ),
                      //   ),
                      // ),
                    ],
                  ),
                ),

                if (_cityFilter != null && _cityFilter!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: softBlueTint,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: primaryBlue.withValues(alpha: 0.25)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.location_city_rounded,
                              size: 14, color: primaryBlue),
                          const SizedBox(width: 6),
                          Text(
                            'City: $_cityFilter',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: primaryBlue,
                            ),
                          ),
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: () {
                              setState(() => _cityFilter = null);
                              if (_activeQuery.isNotEmpty) {
                                _runLocationSearch(_activeQuery);
                              }
                            },
                            child: Icon(Icons.close_rounded,
                                size: 15, color: primaryBlue),
                          ),
                        ],
                      ),
                    ),
                  ),

                const SizedBox(height: 8),

                if (_isSearching || _isLoadingMore)
                  LinearProgressIndicator(
                    minHeight: 2,
                    color: primaryBlue,
                    backgroundColor: softBlueTint,
                  ),

                // 4. Dynamic Search Results + Bottom Location Options
                Expanded(
                  child: ListView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      if (_searchResults.isNotEmpty) ...[
                        for (int i = 0; i < _searchResults.length; i++) ...[
                          _buildSearchResultTile(
                            result: _searchResults[i],
                            primaryBlue: primaryBlue,
                          ),
                          const Divider(
                            height: 1,
                            indent: 66,
                            endIndent: 16,
                            color: CooliColors.borderLight,
                          ),
                        ],
                      ] else if (_hasSearched &&
                          !_isSearching &&
                          _activeQuery.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 20),
                          child: Text(
                            'No matching locations found for "$_activeQuery". Try "Get more results" or "Set location on map".',
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: CooliColors.textMuted,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],

                      // Bottom Additional Location Options
                      // _buildActionOptionRow(
                      //   icon: Icons.language_rounded,
                      //   label: 'Search in a Different City',
                      //   bgColor: softPillBg,
                      //   onTap: () => _openDifferentCitySheet(primaryBlue),
                      // ),
                      // const Divider(
                      //   height: 1,
                      //   indent: 66,
                      //   endIndent: 16,
                      //   color: CooliColors.borderLight,
                      // ),
                      // _buildActionOptionRow(
                      //   icon: Icons.search_rounded,
                      //   label: moreResultsLabel,
                      //   bgColor: softPillBg,
                      //   onTap: _handleGetMoreResults,
                      // ),
                      // const Divider(
                      //   height: 1,
                      //   indent: 66,
                      //   endIndent: 16,
                      //   color: CooliColors.borderLight,
                      // ),
                      _buildActionOptionRow(
                        icon: Icons.place_outlined,
                        label: 'Set Location on Map',
                        bgColor: softPillBg,
                        onTap: _openSetLocationOnMap,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_isResolvingSelection)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.08),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 14),
                      decoration: BoxDecoration(
                        color: _appColors.colorWhite,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: CooliShadows.soft,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: primaryBlue,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Text(
                            'Confirming location...',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: CooliColors.textDark,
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
      ),
    );
  }

  Widget _buildBookingChip({
    required IconData icon,
    required String label,
    required bool isHighlighted,
    required Color primaryBlue,
    required Color bgColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isHighlighted
                  ? primaryBlue.withValues(alpha: 0.35)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 17,
                color: isHighlighted ? primaryBlue : CooliColors.textDark,
              ),
              const SizedBox(width: 7),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: isHighlighted ? primaryBlue : CooliColors.textDark,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: isHighlighted ? primaryBlue : CooliColors.textDark,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPickupMarker(Color primaryBlue) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: primaryBlue,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Container(
        width: 5,
        height: 5,
        decoration: BoxDecoration(
          color: _appColors.colorWhite,
          shape: BoxShape.circle,
        ),
      ),
    );
  }

  Widget _buildStopMarker(Color primaryBlue) {
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        color: _appColors.colorWhite,
        shape: BoxShape.circle,
        border: Border.all(color: primaryBlue, width: 2.2),
      ),
    );
  }

  Widget _buildDestinationMarker(Color primaryBlue) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: CooliColors.textDark,
        borderRadius: BorderRadius.circular(3),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 5,
        height: 5,
        decoration: BoxDecoration(
          color: _appColors.colorWhite,
          borderRadius: BorderRadius.circular(1),
        ),
      ),
    );
  }

  Widget _buildLocationInputRow({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String hintText,
    required ValueChanged<String> onChanged,
    required VoidCallback onClear,
    bool showClear = false,
    bool autofocus = false,
  }) {
    return SizedBox(
      height: 46,
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              autofocus: autofocus,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: CooliColors.textDark,
              ),
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w400,
                  color: CooliColors.textMuted,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
          if (showClear)
            GestureDetector(
              onTap: onClear,
              behavior: HitTestBehavior.opaque,
              child: const Padding(
                padding: EdgeInsets.all(6),
                child: Icon(
                  Icons.cancel_rounded,
                  size: 18,
                  color: CooliColors.textDark,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSearchResultTile({
    required LocationResult result,
    required Color primaryBlue,
  }) {
    final distanceLabel = result.distanceKm != null
        ? (result.distanceKm! < 1
            ? '${(result.distanceKm! * 1000).round()} m'
            : '${result.distanceKm!.round()} km')
        : null;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _handleResultTap(result),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 42,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 21,
                      color: CooliColors.textDark,
                    ),
                    if (distanceLabel != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        distanceLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: CooliColors.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      result.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: CooliColors.textDark,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (result.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        result.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w400,
                          color: CooliColors.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionOptionRow({
    required IconData icon,
    required String label,
    required Color bgColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: bgColor,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: CooliColors.textDark,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: CooliColors.textDark,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
