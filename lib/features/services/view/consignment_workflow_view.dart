import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cooli/features/services/model/blackbuck_load_model.dart';
import 'package:cooli/features/services/repo/services_repo.dart';
import 'package:cooli/utils/cooli_theme.dart';

class ConsignmentWorkflowView extends StatefulWidget {
  final BlackbuckLoadModel load;

  const ConsignmentWorkflowView({
    super.key,
    required this.load,
  });

  @override
  State<ConsignmentWorkflowView> createState() =>
      _ConsignmentWorkflowViewState();
}

class _ConsignmentWorkflowViewState extends State<ConsignmentWorkflowView> {
  static const Color tealAccent = Color(0xFF0D9488);
  static const Color tealLight = Color(0xFFCCFBF1);

  final ServicesRepo _repo = ServicesRepo();

  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _workflowData;
  late BlackbuckLoadModel _effectiveLoad;

  @override
  void initState() {
    super.initState();
    _effectiveLoad = widget.load;
    _fetchWorkflow();
  }

  String get _primaryLoadId {
    final numeric = widget.load.numericId?.toString().trim() ?? '';
    if (numeric.isNotEmpty) return numeric;
    return widget.load.id.trim();
  }

  String? get _fallbackLoadId {
    final raw = widget.load.id.trim();
    if (raw.isEmpty || raw == _primaryLoadId) return null;
    return raw;
  }

  Future<void> _fetchWorkflow() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final data = await _repo.fetchConsignmentWorkflow(
      _primaryLoadId,
      fallbackLoadId: _fallbackLoadId,
    );

    if (!mounted) return;

    if (data == null) {
      setState(() {
        _isLoading = false;
        _error = 'Unable to load latest workflow details from server.';
      });
      return;
    }

    setState(() {
      _workflowData = data;
      _effectiveLoad = _mergeLoadWithWorkflow(widget.load, data);
      _isLoading = false;
    });
  }

  Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  BlackbuckLoadModel _mergeLoadWithWorkflow(
    BlackbuckLoadModel base,
    Map<String, dynamic> data,
  ) {
    final loadMap = _asMap(data['load_details']) ??
        _asMap(data['load']) ??
        _asMap(data['consignment']) ??
        <String, dynamic>{};
    final bookingMap = _asMap(data['booking_details']) ??
        _asMap(data['booking']) ??
        <String, dynamic>{};
    final bidMap = _asMap(data['bid_details']) ??
        _asMap(data['accepted_bid']) ??
        _asMap(data['bid']) ??
        <String, dynamic>{};
    final driverMap = _asMap(data['driver']) ??
        _asMap(bookingMap['driver']) ??
        <String, dynamic>{};
    final trackingMap = _asMap(data['tracking']) ?? <String, dynamic>{};

    final mergedMap = <String, dynamic>{
      ...data,
      ...loadMap,
      if (bookingMap.isNotEmpty) 'booking_details': bookingMap,
      if (bidMap.isNotEmpty) 'bid_details': bidMap,
    };

    BlackbuckLoadModel? parsed;
    if (bookingMap.isNotEmpty ||
        (data['booking_id'] != null &&
            data['booking_id'].toString().trim().isNotEmpty) ||
        bidMap.isNotEmpty) {
      parsed = BlackbuckLoadModel.fromBookingJson({
        ...mergedMap,
        ...bookingMap,
        if (loadMap.isNotEmpty) 'load_details': loadMap,
        if (bidMap.isNotEmpty) 'bid_details': bidMap,
      });
    } else if (loadMap.isNotEmpty ||
        data.containsKey('pickup_location') ||
        data.containsKey('drop_location') ||
        data.containsKey('status')) {
      parsed = BlackbuckLoadModel.fromJson(mergedMap);
    }

    String? pickNonEmpty(List<dynamic> candidates) {
      for (final c in candidates) {
        final s = c?.toString().trim();
        if (s != null && s.isNotEmpty && s.toLowerCase() != 'null') return s;
      }
      return null;
    }

    final driverName = pickNonEmpty([
      driverMap['name'],
      driverMap['driver_name'],
      data['driver_name'],
      trackingMap['driver_name'],
      bookingMap['driver_name'],
      parsed?.driverName,
      base.driverName,
    ]);
    final driverPhone = pickNonEmpty([
      driverMap['mobile'],
      driverMap['phone'],
      driverMap['phone_number'],
      driverMap['driver_mobile_number'],
      data['driver_mobile_number'],
      data['driver_phone'],
      trackingMap['driver_mobile_number'],
      bookingMap['driver_mobile_number'],
      bookingMap['driver_phone'],
      bidMap['driver_mobile_number'],
      parsed?.driverMobileNumber,
      base.driverMobileNumber,
    ]);
    final driverPhoto = BlackbuckLoadModel.resolvePhotoUrl([
      data['driver_profile_photo'],
      data['driver_photo'],
      bookingMap['driver_profile_photo'],
      bookingMap['driver_photo'],
      trackingMap['driver_profile_photo'],
      trackingMap['driver_photo'],
      driverMap['driver_profile_photo'],
      driverMap['profile_photo'],
      driverMap['profile_pic'],
      driverMap['photo'],
      driverMap['driver_photo'],
      driverMap['image'],
      driverMap['avatar'],
      bidMap['driver_profile_photo'],
      bidMap['driver_photo'],
      parsed?.driverPhoto,
      base.driverPhoto,
    ]);
    final truckNumber = pickNonEmpty([
      driverMap['truck_number'],
      driverMap['vehicle_number'],
      data['truck_number'],
      trackingMap['truck_number'],
      bookingMap['truck_number'],
      parsed?.truckNumber,
      base.truckNumber,
    ]);
    final podOtp = pickNonEmpty([
      data['POD_otp'],
      data['pod_otp'],
      bookingMap['POD_otp'],
      bookingMap['pod_otp'],
      parsed?.podOtp,
      base.podOtp,
    ]);

    final status = pickNonEmpty([
          data['consignment_status'],
          data['effective_status'],
          data['workflow_stage'],
          data['current_stage'],
          data['stage'],
          data['status'],
          trackingMap['consignment_status'],
          loadMap['status'],
          parsed?.status,
          base.status,
        ]) ??
        base.status;

    final bookingStatus = pickNonEmpty([
      bookingMap['status'],
      data['booking_status'],
      parsed?.bookingStatus,
      base.bookingStatus,
    ]);

    final finalFare = pickNonEmpty([
      data['final_fare'],
      bookingMap['final_fare'],
      bidMap['bid_amount'],
      parsed?.finalFare,
      base.finalFare,
    ]);

    final rawTransporter = pickNonEmpty([
      bidMap['transporter_name'],
      data['transporter_name'],
      trackingMap['transporter_name'],
    ]);

    final rawLoadId = pickNonEmpty([
      loadMap['load_id'],
      data['load_id'],
      base.id.startsWith('LOAD-') ? base.id : null,
      parsed?.id,
      base.id,
    ]);
    final displayLoadId = (base.id.startsWith('LOAD-') &&
            (rawLoadId == null || !rawLoadId.startsWith('LOAD-')))
        ? base.id
        : (rawLoadId ?? base.id);

    final resolvedMaterialDisplay = pickNonEmpty([
      loadMap['material_type_display'],
      data['material_type_display'],
      parsed?.materialTypeDisplay,
      base.materialTypeDisplay,
    ]);
    final resolvedMaterialRaw = pickNonEmpty([
      loadMap['material_type'],
      data['material_type'],
    ]);
    final resolvedProduct = resolvedMaterialDisplay ??
        (resolvedMaterialRaw != null
            ? BlackbuckLoadModel.formatMaterialType(resolvedMaterialRaw)
            : (pickNonEmpty([parsed?.product, base.product]) ?? base.product));

    final resolvedTruckDisplay = pickNonEmpty([
      loadMap['truck_type_display'],
      data['truck_type_display'],
      parsed?.truckTypeDisplay,
      base.truckTypeDisplay,
    ]);
    final resolvedTruckRaw = pickNonEmpty([
      loadMap['truck_type'],
      data['truck_type'],
    ]);
    final resolvedTruckType = resolvedTruckDisplay ??
        (resolvedTruckRaw != null
            ? BlackbuckLoadModel.formatTruckType(resolvedTruckRaw)
            : (pickNonEmpty([parsed?.truckType, base.truckType]) ??
                base.truckType));

    final resolvedPaymentTerms = pickNonEmpty([
          data['payment_terms'],
          bookingMap['payment_terms'],
          loadMap['payment_terms'],
          bidMap['payment_terms'],
          parsed?.paymentTerms,
          base.paymentTerms,
        ]) ??
        '';

    return base.copyWith(
      id: displayLoadId,
      status: status,
      statusDisplay: pickNonEmpty([
        data['consignment_status_display'],
        data['status_display'],
        trackingMap['consignment_status_display'],
        loadMap['status_display'],
        parsed?.statusDisplay,
        base.statusDisplay,
      ]),
      bookingId: pickNonEmpty([
        data['booking_id'],
        bookingMap['booking_id'],
        parsed?.bookingId,
        base.bookingId,
      ]),
      bookingStatus: bookingStatus,
      finalFare: finalFare,
      expectedFareMin: pickNonEmpty([
        loadMap['expected_fare_min'],
        data['expected_fare_min'],
        parsed?.expectedFareMin,
        base.expectedFareMin,
      ]),
      expectedFareMax: pickNonEmpty([
        loadMap['expected_fare_max'],
        data['expected_fare_max'],
        parsed?.expectedFareMax,
        base.expectedFareMax,
      ]),
      bidAmount: pickNonEmpty([
        bidMap['bid_amount'],
        parsed?.bidAmount,
        base.bidAmount,
      ]),
      transporterName: rawTransporter ??
          (bookingMap.isEmpty && data['booking_id'] == null
              ? 'Pending Bid Acceptance'
              : (parsed?.transporterName ?? base.transporterName)),
      driverName: driverName,
      driverMobileNumber: driverPhone,
      driverPhoto: driverPhoto,
      truckNumber: truckNumber,
      podOtp: podOtp,
      etaHours: parsed?.etaHours ?? base.etaHours,
      loadingPoint: pickNonEmpty([parsed?.loadingPoint, base.loadingPoint]) ??
          base.loadingPoint,
      unloadingPoint:
          pickNonEmpty([parsed?.unloadingPoint, base.unloadingPoint]) ??
              base.unloadingPoint,
      distance:
          pickNonEmpty([parsed?.distance, base.distance]) ?? base.distance,
      product: resolvedProduct,
      materialTypeDisplay: resolvedMaterialDisplay,
      truckType: resolvedTruckType,
      truckTypeDisplay: resolvedTruckDisplay,
      paymentTerms: resolvedPaymentTerms,
      specialRequirements: pickNonEmpty([
        data['special_requirements'],
        parsed?.specialRequirements,
        base.specialRequirements,
      ]),
    );
  }

  bool _isRedundantStepSubtitle(String title) {
    final lower = title.toLowerCase();
    return lower.contains('goods loaded') ||
        lower.contains('loaded & secured') ||
        lower.contains('loaded and secured') ||
        lower.contains('delivery handover');
  }

  List<_WorkflowStepItem> _extractWorkflowSteps() {
    final data = _workflowData;
    if (data != null) {
      final rawList = data['workflow_steps'] ??
          data['workflow'] ??
          data['steps'] ??
          data['stages'] ??
          data['timeline'] ??
          data['history'] ??
          data['events'] ??
          data['statuses'];

      if (rawList is List && rawList.isNotEmpty) {
        final steps = <_WorkflowStepItem>[];
        for (int i = 0; i < rawList.length; i++) {
          final entry = rawList[i];
          if (entry is Map) {
            final map = Map<String, dynamic>.from(entry);
            final title = (map['title'] ??
                    map['label'] ??
                    map['name'] ??
                    map['stage_display'] ??
                    map['stage'] ??
                    map['step'] ??
                    map['status'] ??
                    'Step ${i + 1}')
                .toString();
            final subtitle = (map['subtitle'] ??
                    map['description'] ??
                    map['remarks'] ??
                    map['note'] ??
                    map['message'] ??
                    '')
                .toString();
            final timestamp = (map['timestamp'] ??
                    map['completed_at'] ??
                    map['updated_at'] ??
                    map['created_at'] ??
                    map['time'] ??
                    '')
                .toString();
            final statusStr =
                (map['status'] ?? map['state'] ?? '').toString().toLowerCase();
            final isCompleted = map['completed'] == true ||
                map['is_completed'] == true ||
                map['done'] == true ||
                statusStr == 'completed' ||
                statusStr == 'done' ||
                timestamp.isNotEmpty;
            final isActive = map['is_current'] == true ||
                map['current'] == true ||
                map['active'] == true ||
                statusStr == 'in_progress' ||
                statusStr == 'active' ||
                statusStr == 'current';

            final formattedTitle = _formatLabel(title);
            final cleanedSubtitle =
                _isRedundantStepSubtitle(formattedTitle) ? '' : subtitle;

            steps.add(
              _WorkflowStepItem(
                stepNumber: int.tryParse(map['step_number']?.toString() ?? ''),
                title: formattedTitle,
                subtitle: cleanedSubtitle,
                timestamp: _formatTimestamp(timestamp),
                isCompleted: isCompleted,
                isActive: isActive,
              ),
            );
          } else if (entry != null) {
            steps.add(
              _WorkflowStepItem(
                title: _formatLabel(entry.toString()),
                subtitle: '',
                timestamp: '',
                isCompleted: true,
                isActive: false,
              ),
            );
          }
        }
        if (steps.isNotEmpty) return steps;
      }

      if (rawList is Map && rawList.isNotEmpty) {
        final steps = <_WorkflowStepItem>[];
        for (final entry in rawList.entries) {
          final val = entry.value;
          if (val is Map) {
            final map = Map<String, dynamic>.from(val);
            final timestamp = (map['timestamp'] ??
                    map['completed_at'] ??
                    map['updated_at'] ??
                    '')
                .toString();
            final isCompleted = map['completed'] == true ||
                map['is_completed'] == true ||
                map['done'] == true ||
                timestamp.isNotEmpty;
            final formattedTitle =
                _formatLabel((map['title'] ?? entry.key).toString());
            final rawSubtitle =
                (map['subtitle'] ?? map['description'] ?? map['message'] ?? '')
                    .toString();
            steps.add(
              _WorkflowStepItem(
                stepNumber: int.tryParse(map['step_number']?.toString() ?? ''),
                title: formattedTitle,
                subtitle:
                    _isRedundantStepSubtitle(formattedTitle) ? '' : rawSubtitle,
                timestamp: _formatTimestamp(timestamp),
                isCompleted: isCompleted,
                isActive: map['current'] == true || map['is_current'] == true,
              ),
            );
          } else {
            steps.add(
              _WorkflowStepItem(
                title: _formatLabel(entry.key.toString()),
                subtitle: val?.toString() ?? '',
                timestamp: '',
                isCompleted: val == true ||
                    (val is String &&
                        val.trim().isNotEmpty &&
                        val != 'pending'),
                isActive: false,
              ),
            );
          }
        }
        if (steps.isNotEmpty) return steps;
      }
    }

    return _deriveFallbackWorkflow(_effectiveLoad);
  }

  List<_WorkflowStepItem> _deriveFallbackWorkflow(BlackbuckLoadModel load) {
    final st = (load.bookingStatus ?? load.status).toLowerCase().trim();
    final isDelivered = st == 'delivered' || st == 'completed';
    final isInTransit = isDelivered ||
        st == 'in_transit' ||
        st == 'dispatched' ||
        st == 'picked_up' ||
        st == 'started' ||
        st == 'loading';
    final isDriverAssigned = isInTransit || load.hasDriverAssigned;
    final isBooked = isDriverAssigned ||
        load.isBidAccepted ||
        load.isConfirmedBooking ||
        st == 'confirmed' ||
        st == 'accepted' ||
        (load.bookingId != null && load.bookingId!.trim().isNotEmpty);

    return [
      _WorkflowStepItem(
        title: 'Load Posted',
        subtitle: 'Consignment created and open for transporter bids',
        timestamp: _formatTimestamp(load.createdAt ?? ''),
        isCompleted: true,
        isActive: !isBooked,
      ),
      _WorkflowStepItem(
        title: 'Bid Accepted & Confirmed',
        subtitle: isBooked
            ? 'Confirmed with ${load.transporterName}'
            : 'Waiting for bid acceptance',
        timestamp: '',
        isCompleted: isBooked,
        isActive: isBooked && !isDriverAssigned,
      ),
      _WorkflowStepItem(
        title: 'Driver & Vehicle Assigned',
        subtitle: isDriverAssigned
            ? '${load.driverName ?? 'Driver'} • ${load.truckNumber ?? ''}'
            : 'Transporter will assign vehicle & driver',
        timestamp: _formatTimestamp(load.driverAssignedTime ?? ''),
        isCompleted: isDriverAssigned,
        isActive: isDriverAssigned && !isInTransit,
      ),
      _WorkflowStepItem(
        title: 'In Transit',
        subtitle: isInTransit
            ? 'Shipment on the way to ${load.dropCity ?? 'destination'}'
            : 'Awaiting pickup dispatch',
        timestamp: '',
        isCompleted: isInTransit,
        isActive: isInTransit && !isDelivered,
      ),
      _WorkflowStepItem(
        title: 'Delivered',
        subtitle: isDelivered
            ? 'Consignment delivered successfully'
            : 'Pending delivery completion',
        timestamp: _formatTimestamp(load.deliveryTime ?? ''),
        isCompleted: isDelivered,
        isActive: isDelivered,
      ),
    ];
  }

  List<MapEntry<String, String>> _extractExtraWorkflowFields() {
    final data = _workflowData;
    if (data == null) return const [];

    const skipKeys = {
      'id',
      'user',
      'user_mobile',
      'load_id',
      'booking_id',
      'status',
      'status_display',
      'booking_status',
      'effective_status',
      'consignment_status',
      'consignment_status_display',
      'workflow_stage',
      'current_step',
      'total_steps',
      'is_delivered',
      'driver_assigned',
      'pickup_location',
      'drop_location',
      'pickup_city',
      'drop_city',
      'pickup_state',
      'drop_state',
      'pickup_city_state',
      'drop_city_state',
      'pickup_latitude',
      'pickup_longitude',
      'drop_latitude',
      'drop_longitude',
      'current_latitude',
      'current_longitude',
      'pickup_date',
      'pickup_time',
      'distance',
      'distance_km',
      'final_fare',
      'expected_fare_min',
      'expected_fare_max',
      'payment_terms',
      'special_requirements',
      'material_type',
      'material_type_display',
      'truck_type',
      'truck_type_display',
      'load_weight',
      'transporter_name',
      'driver_name',
      'driver_mobile_number',
      'truck_number',
      'pod_otp',
      'POD_otp',
      'created_at',
      'updated_at',
      'workflow',
      'workflow_steps',
      'statuses',
      'steps',
      'stages',
      'timeline',
      'history',
      'events',
      'load',
      'load_details',
      'booking',
      'booking_details',
      'bid',
      'bid_details',
      'accepted_bid',
      'bids',
      'tracking',
      'driver',
      'consignment',
    };

    final extras = <MapEntry<String, String>>[];
    for (final entry in data.entries) {
      if (skipKeys.contains(entry.key)) continue;
      final v = entry.value;
      if (v == null || v is Map || v is List) continue;
      final str = v.toString().trim();
      if (str.isEmpty) continue;
      extras.add(MapEntry(_formatLabel(entry.key), str));
    }
    return extras;
  }

  String _formatLabel(String raw) {
    final cleaned = raw.replaceAll('_', ' ').trim();
    if (cleaned.isEmpty) return raw;
    return cleaned
        .split(RegExp(r'\s+'))
        .map(
            (w) => w.isNotEmpty ? '${w[0].toUpperCase()}${w.substring(1)}' : '')
        .join(' ');
  }

  String _formatTimestamp(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    try {
      final dt = DateTime.parse(trimmed).toLocal();
      const months = [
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
        'Dec',
      ];
      final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
      final minute = dt.minute.toString().padLeft(2, '0');
      final period = dt.hour >= 12 ? 'PM' : 'AM';
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $hour:$minute $period';
    } catch (_) {
      return trimmed;
    }
  }

  String _formatRupeeAmount(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return '';
    final d = double.tryParse(trimmed);
    if (d == null) return '₹ $trimmed';
    final formatted = d.round().toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
        );
    return '₹ $formatted';
  }

  String _formatEstimatedFare(BlackbuckLoadModel item) {
    final minRaw = item.expectedFareMin?.trim() ?? '';
    final maxRaw = item.expectedFareMax?.trim() ?? '';
    final hasMin = minRaw.isNotEmpty && minRaw.toLowerCase() != 'null';
    final hasMax = maxRaw.isNotEmpty && maxRaw.toLowerCase() != 'null';

    if (hasMin && hasMax) {
      final minVal = double.tryParse(minRaw);
      final maxVal = double.tryParse(maxRaw);
      final formattedMin = _formatRupeeAmount(minRaw);
      final formattedMax = _formatRupeeAmount(maxRaw);
      if ((minVal != null && maxVal != null && minVal == maxVal) ||
          formattedMin == formattedMax) {
        return formattedMin;
      }
      return '$formattedMin - $formattedMax';
    }
    if (hasMin) return _formatRupeeAmount(minRaw);
    if (hasMax) return _formatRupeeAmount(maxRaw);
    return '';
  }

  String _formatAgreedFare(BlackbuckLoadModel item) {
    final raw = (item.finalFare?.trim().isNotEmpty == true &&
            item.finalFare!.trim().toLowerCase() != 'null')
        ? item.finalFare!.trim()
        : (item.bidAmount?.trim().isNotEmpty == true &&
                item.bidAmount!.trim().toLowerCase() != 'null'
            ? item.bidAmount!.trim()
            : '');
    if (raw.isEmpty) return '';
    final d = double.tryParse(raw);
    if (d != null && d <= 0) return '';
    return _formatRupeeAmount(raw);
  }

  @override
  Widget build(BuildContext context) {
    final load = _effectiveLoad;
    final steps = _extractWorkflowSteps();
    final extras = _extractExtraWorkflowFields();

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
          'Consignment Details',
          style: CooliTextStyles.pageTitle,
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Refresh Workflow',
            icon:
                const Icon(Icons.refresh_rounded, color: CooliColors.textDark),
            onPressed: _fetchWorkflow,
          ),
        ],
      ),
      body: RefreshIndicator(
        color: tealAccent,
        onRefresh: _fetchWorkflow,
        child: Column(
          children: [
            if (_isLoading)
              const LinearProgressIndicator(
                minHeight: 2.5,
                backgroundColor: tealLight,
                valueColor: AlwaysStoppedAnimation<Color>(tealAccent),
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                children: [
                  if (_error != null) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            color: Color(0xFFD97706),
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _error!,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF92400E),
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _fetchWorkflow,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // 1. Status Overview Card
                  _buildStatusHeaderCard(load),
                  const SizedBox(height: 16),

                  // 2. Consignment Workflow Timeline Card
                  _buildWorkflowTimelineCard(steps),
                  const SizedBox(height: 16),

                  // 3. Route & Schedule Card
                  _buildRouteCard(load),
                  const SizedBox(height: 16),

                  // 4. Freight & Fare Card
                  _buildFreightAndFareCard(load),
                  const SizedBox(height: 16),

                  // 5. Driver Details Card
                  _buildTransporterDriverCard(load),

                  // if (extras.isNotEmpty) ...[
                  //   const SizedBox(height: 16),
                  //   _buildExtrasCard(extras),
                  // ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusHeaderCard(BlackbuckLoadModel load) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: tealAccent.withValues(alpha: 0.3)),
        boxShadow: CooliShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: tealLight.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.local_shipping_rounded,
                  color: tealAccent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Load ID: ${load.id}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: CooliColors.textDark,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: tealLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  load.statusBadgeLabel,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: tealAccent,
                  ),
                ),
              ),
            ],
          ),
          if (load.podOtp != null && load.podOtp!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.key_rounded,
                    color: Color(0xFFD97706),
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'POD OTP: ${load.podOtp}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWorkflowTimelineCard(List<_WorkflowStepItem> steps) {
    final currentStep = _workflowData?['current_step'];
    final totalSteps = _workflowData?['total_steps'] ?? steps.length;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CooliColors.borderLight),
        boxShadow: CooliShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.timeline_rounded, color: tealAccent, size: 19),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Consignment Workflow',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: CooliColors.textDark,
                  ),
                ),
              ),
              // if (currentStep != null)
              //   Container(
              //     padding: const EdgeInsets.symmetric(
              //       horizontal: 8,
              //       vertical: 3,
              //     ),
              //     decoration: BoxDecoration(
              //       color: tealLight.withValues(alpha: 0.7),
              //       borderRadius: BorderRadius.circular(8),
              //     ),
              //     child: Text(
              //       'Step $currentStep/$totalSteps',
              //       style: const TextStyle(
              //         fontSize: 11,
              //         fontWeight: FontWeight.w800,
              //         color: tealAccent,
              //       ),
              //     ),
              //   ),
            ],
          ),
          const SizedBox(height: 16),
          for (int i = 0; i < steps.length; i++)
            _buildWorkflowStepRow(steps[i], isLast: i == steps.length - 1),
        ],
      ),
    );
  }

  Widget _buildWorkflowStepRow(
    _WorkflowStepItem step, {
    required bool isLast,
  }) {
    final Color dotColor = step.isCompleted
        ? tealAccent
        : (step.isActive ? const Color(0xFF2563EB) : const Color(0xFFCBD5E1));

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: step.isCompleted
                        ? tealAccent
                        : (step.isActive
                            ? const Color(0xFFEFF6FF)
                            : const Color(0xFFF1F5F9)),
                    shape: BoxShape.circle,
                    border: Border.all(color: dotColor, width: 2),
                  ),
                  child: step.isCompleted
                      ? const Icon(
                          Icons.check_rounded,
                          size: 12,
                          color: Colors.white,
                        )
                      : (step.isActive
                          ? Center(
                              child: Container(
                                width: 6,
                                height: 6,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF2563EB),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            )
                          : (step.stepNumber != null
                              ? Center(
                                  child: Text(
                                    '${step.stepNumber}',
                                    style: const TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      color: CooliColors.textMuted,
                                    ),
                                  ),
                                )
                              : null)),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      color: step.isCompleted
                          ? tealAccent.withValues(alpha: 0.45)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          step.title,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: step.isCompleted || step.isActive
                                ? CooliColors.textDark
                                : CooliColors.textMuted,
                          ),
                        ),
                      ),
                      if (step.timestamp.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          step.timestamp,
                          style: const TextStyle(
                            fontSize: 11,
                            color: CooliColors.textMuted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (step.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      step.subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: CooliColors.textMuted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRouteCard(BlackbuckLoadModel load) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CooliColors.borderLight),
        boxShadow: CooliShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Route & Schedule',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: CooliColors.textDark,
                ),
              ),
              if (load.distance.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: tealLight.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    load.distance,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: tealAccent,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          _buildPointRow(
            color: const Color(0xFF16A34A),
            label: 'Pickup Point',
            value: load.loadingPoint,
          ),
          const SizedBox(height: 12),
          _buildPointRow(
            color: const Color(0xFFDC2626),
            label: 'Drop Point',
            value: load.unloadingPoint,
          ),
          if (load.formattedPickupSchedule.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: CooliColors.borderLight),
            const SizedBox(height: 12),
            _buildInfoRow('Scheduled Pickup', load.formattedPickupSchedule),
          ],
        ],
      ),
    );
  }

  Widget _buildPointRow({
    required Color color,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 5),
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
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
                  color: CooliColors.textMuted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: CooliColors.textDark,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFreightAndFareCard(BlackbuckLoadModel load) {
    final materialText = (load.materialTypeDisplay?.trim().isNotEmpty == true &&
            load.materialTypeDisplay!.trim().toLowerCase() != 'null')
        ? load.materialTypeDisplay!.trim()
        : load.product;
    final truckText = (load.truckTypeDisplay?.trim().isNotEmpty == true &&
            load.truckTypeDisplay!.trim().toLowerCase() != 'null')
        ? load.truckTypeDisplay!.trim()
        : load.truckType;
    final estimatedFare = _formatEstimatedFare(load);
    final agreedFare = _formatAgreedFare(load);
    final paymentTerms = load.paymentTerms.trim();
    final hasPaymentTerms =
        paymentTerms.isNotEmpty && paymentTerms.toLowerCase() != 'null';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CooliColors.borderLight),
        boxShadow: CooliShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Freight & Fare',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: CooliColors.textDark,
            ),
          ),
          const SizedBox(height: 10),
          _buildInfoRow('Material Type', materialText),
          _buildInfoRow(
            'Weight',
            load.capacity.isNotEmpty ? load.capacity : '${load.totalLoad} Ton',
          ),
          _buildInfoRow('Truck Type', truckText),
          if (estimatedFare.isNotEmpty)
            _buildInfoRow('Estimated Fare', estimatedFare),
          if (agreedFare.isNotEmpty) _buildInfoRow('Agreed Fare', agreedFare),
          if (hasPaymentTerms) _buildInfoRow('Payment Terms', paymentTerms),
        ],
      ),
    );
  }

  Future<void> _callDriver(String phoneNumber) async {
    final sanitized = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), '');
    if (sanitized.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Driver phone number is not available'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final uri = Uri(scheme: 'tel', path: sanitized);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open phone dialer'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open phone dialer'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Widget _buildTransporterDriverCard(BlackbuckLoadModel load) {
    final driverPhone = load.driverMobileNumber?.trim() ?? '';
    final hasPhone =
        driverPhone.isNotEmpty && driverPhone.toLowerCase() != 'null';
    final driverPhoto = load.driverPhoto?.trim() ?? '';
    final hasPhoto =
        driverPhoto.isNotEmpty && driverPhoto.toLowerCase() != 'null';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CooliColors.borderLight),
        boxShadow: CooliShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tealLight.withValues(alpha: 0.6),
                  shape: BoxShape.circle,
                  border: Border.all(color: CooliColors.borderLight),
                ),
                child: hasPhoto
                    ? ClipOval(
                        child: Image.network(
                          driverPhoto,
                          width: 44,
                          height: 44,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.person_rounded,
                            color: tealAccent,
                            size: 24,
                          ),
                        ),
                      )
                    : const Icon(
                        Icons.person_rounded,
                        color: tealAccent,
                        size: 24,
                      ),
              ),
              const SizedBox(width: 12),
              const Text(
                'Driver Details',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: CooliColors.textDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildInfoRow(
            'Driver Name',
            load.driverName?.isNotEmpty == true
                ? load.driverName!
                : 'Pending Assignment',
          ),
          _buildInfoRow(
            'Truck Number',
            load.truckNumber?.isNotEmpty == true
                ? load.truckNumber!
                : 'Pending Assignment',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(
                  width: 130,
                  child: Text(
                    'Phone Number',
                    style: TextStyle(
                      fontSize: 13,
                      color: CooliColors.textMuted,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    hasPhone ? driverPhone : 'Pending Assignment',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: CooliColors.textDark,
                    ),
                  ),
                ),
                if (hasPhone) ...[
                  const SizedBox(width: 8),
                  Material(
                    color: tealLight,
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      onTap: () => _callDriver(driverPhone),
                      borderRadius: BorderRadius.circular(20),
                      child: const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.call_rounded,
                              size: 15,
                              color: tealAccent,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Call',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: tealAccent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExtrasCard(List<MapEntry<String, String>> extras) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CooliColors.borderLight),
        boxShadow: CooliShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Additional Info',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: CooliColors.textDark,
            ),
          ),
          const SizedBox(height: 10),
          for (final entry in extras) _buildInfoRow(entry.key, entry.value),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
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
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: CooliColors.textDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkflowStepItem {
  final int? stepNumber;
  final String title;
  final String subtitle;
  final String timestamp;
  final bool isCompleted;
  final bool isActive;

  const _WorkflowStepItem({
    this.stepNumber,
    required this.title,
    required this.subtitle,
    required this.timestamp,
    required this.isCompleted,
    required this.isActive,
  });
}
