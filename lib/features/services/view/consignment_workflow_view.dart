import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cooli/features/services/model/blackbuck_load_model.dart';
import 'package:cooli/features/services/repo/services_repo.dart';
import 'package:cooli/features/services/view/bids_received_view.dart';
import 'package:cooli/utils/cooli_theme.dart';
import 'package:cooli/widgets/cooli_widgets.dart';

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

    String? pickNonEmpty(String? primary, String? fallback) {
      if (primary != null && primary.trim().isNotEmpty) return primary.trim();
      if (fallback != null && fallback.trim().isNotEmpty) return fallback.trim();
      return null;
    }

    final driverName = pickNonEmpty(
      driverMap['name']?.toString() ??
          driverMap['driver_name']?.toString() ??
          data['driver_name']?.toString() ??
          trackingMap['driver_name']?.toString() ??
          bookingMap['driver_name']?.toString() ??
          parsed?.driverName,
      base.driverName,
    );
    final driverPhone = pickNonEmpty(
      driverMap['mobile']?.toString() ??
          driverMap['phone']?.toString() ??
          driverMap['driver_mobile_number']?.toString() ??
          data['driver_mobile_number']?.toString() ??
          trackingMap['driver_mobile_number']?.toString() ??
          bookingMap['driver_mobile_number']?.toString() ??
          parsed?.driverMobileNumber,
      base.driverMobileNumber,
    );
    final truckNumber = pickNonEmpty(
      driverMap['truck_number']?.toString() ??
          driverMap['vehicle_number']?.toString() ??
          data['truck_number']?.toString() ??
          trackingMap['truck_number']?.toString() ??
          bookingMap['truck_number']?.toString() ??
          parsed?.truckNumber,
      base.truckNumber,
    );
    final podOtp = pickNonEmpty(
      data['POD_otp']?.toString() ??
          data['pod_otp']?.toString() ??
          bookingMap['POD_otp']?.toString() ??
          bookingMap['pod_otp']?.toString() ??
          parsed?.podOtp,
      base.podOtp,
    );

    final status = pickNonEmpty(
          data['consignment_status']?.toString() ??
              data['effective_status']?.toString() ??
              data['workflow_stage']?.toString() ??
              data['current_stage']?.toString() ??
              data['stage']?.toString() ??
              data['status']?.toString() ??
              trackingMap['consignment_status']?.toString() ??
              loadMap['status']?.toString() ??
              parsed?.status,
          base.status,
        ) ??
        base.status;

    final bookingStatus = pickNonEmpty(
      bookingMap['status']?.toString() ??
          data['booking_status']?.toString() ??
          parsed?.bookingStatus,
      base.bookingStatus,
    );

    final finalFare = pickNonEmpty(
      data['final_fare']?.toString() ??
          bookingMap['final_fare']?.toString() ??
          bidMap['bid_amount']?.toString() ??
          parsed?.finalFare,
      base.finalFare,
    );

    final rawTransporter = pickNonEmpty(
      bidMap['transporter_name']?.toString() ??
          data['transporter_name']?.toString() ??
          trackingMap['transporter_name']?.toString(),
      null,
    );

    return base.copyWith(
      status: status,
      statusDisplay: pickNonEmpty(
        data['consignment_status_display']?.toString() ??
            data['status_display']?.toString() ??
            trackingMap['consignment_status_display']?.toString() ??
            loadMap['status_display']?.toString() ??
            parsed?.statusDisplay,
        base.statusDisplay,
      ),
      bookingId: pickNonEmpty(
        data['booking_id']?.toString() ??
            bookingMap['booking_id']?.toString() ??
            parsed?.bookingId,
        base.bookingId,
      ),
      bookingStatus: bookingStatus,
      finalFare: finalFare,
      bidAmount: pickNonEmpty(
        bidMap['bid_amount']?.toString() ?? parsed?.bidAmount,
        base.bidAmount,
      ),
      transporterName: rawTransporter ??
          (bookingMap.isEmpty && data['booking_id'] == null
              ? 'Pending Bid Acceptance'
              : (parsed?.transporterName ?? base.transporterName)),
      driverName: driverName,
      driverMobileNumber: driverPhone,
      truckNumber: truckNumber,
      podOtp: podOtp,
      etaHours: parsed?.etaHours ?? base.etaHours,
      loadingPoint: pickNonEmpty(parsed?.loadingPoint, base.loadingPoint) ??
          base.loadingPoint,
      unloadingPoint:
          pickNonEmpty(parsed?.unloadingPoint, base.unloadingPoint) ??
              base.unloadingPoint,
      distance:
          pickNonEmpty(parsed?.distance, base.distance) ?? base.distance,
      materialTypeDisplay: pickNonEmpty(
        data['material_type_display']?.toString() ??
            loadMap['material_type_display']?.toString() ??
            parsed?.materialTypeDisplay,
        base.materialTypeDisplay,
      ),
      truckTypeDisplay: pickNonEmpty(
        data['truck_type_display']?.toString() ??
            loadMap['truck_type_display']?.toString() ??
            parsed?.truckTypeDisplay,
        base.truckTypeDisplay,
      ),
      specialRequirements: pickNonEmpty(
        data['special_requirements']?.toString() ?? parsed?.specialRequirements,
        base.specialRequirements,
      ),
    );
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

            steps.add(
              _WorkflowStepItem(
                stepNumber: int.tryParse(map['step_number']?.toString() ?? ''),
                title: _formatLabel(title),
                subtitle: subtitle,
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
            steps.add(
              _WorkflowStepItem(
                stepNumber: int.tryParse(map['step_number']?.toString() ?? ''),
                title: _formatLabel(
                    (map['title'] ?? entry.key).toString()),
                subtitle: (map['subtitle'] ??
                        map['description'] ??
                        map['message'] ??
                        '')
                    .toString(),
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
                    (val is String && val.trim().isNotEmpty && val != 'pending'),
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
        .map((w) =>
            w.isNotEmpty ? '${w[0].toUpperCase()}${w.substring(1)}' : '')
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
      final hour =
          dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
      final minute = dt.minute.toString().padLeft(2, '0');
      final period = dt.hour >= 12 ? 'PM' : 'AM';
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $hour:$minute $period';
    } catch (_) {
      return trimmed;
    }
  }

  String _formatFare(BlackbuckLoadModel item) {
    final raw = item.finalFare?.isNotEmpty == true
        ? item.finalFare!
        : (item.bidAmount?.isNotEmpty == true ? item.bidAmount! : '');
    if (raw.isEmpty) return item.totalEarnings;
    final d = double.tryParse(raw);
    if (d == null) return '₹ $raw';
    final formatted = d.round().toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
        );
    return '₹ $formatted';
  }

  @override
  Widget build(BuildContext context) {
    final load = _effectiveLoad;
    final displayId = load.bookingId?.isNotEmpty == true
        ? load.bookingId!
        : load.id;
    final steps = _extractWorkflowSteps();
    final extras = _extractExtraWorkflowFields();
    final rawBids = (_workflowData?['bids'] is List)
        ? (_workflowData!['bids'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];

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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Consignment Details',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: CooliColors.textDark,
                letterSpacing: -0.3,
              ),
            ),
            if (displayId.isNotEmpty)
              Text(
                displayId,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: CooliColors.textMuted,
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh Workflow',
            icon: const Icon(Icons.refresh_rounded, color: CooliColors.textDark),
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
                  _buildStatusHeaderCard(load, displayId),
                  const SizedBox(height: 16),

                  // 2. Consignment Workflow Timeline Card
                  _buildWorkflowTimelineCard(steps),
                  const SizedBox(height: 16),

                  if (rawBids.isNotEmpty) ...[
                    _buildBidsSummaryCard(load, rawBids),
                    const SizedBox(height: 16),
                  ],

                  // 3. Route & Schedule Card
                  _buildRouteCard(load),
                  const SizedBox(height: 16),

                  // 4. Freight & Fare Card
                  _buildFreightAndFareCard(load),
                  const SizedBox(height: 16),

                  // 5. Transporter & Driver Card
                  _buildTransporterDriverCard(load),

                  if (extras.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _buildExtrasCard(extras),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusHeaderCard(BlackbuckLoadModel load, String displayId) {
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Load ID: ${load.id}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: CooliColors.textDark,
                      ),
                    ),
                    if (load.bookingId != null &&
                        load.bookingId!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Booking ID: ${load.bookingId}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: CooliColors.textMuted,
                        ),
                      ),
                    ],
                  ],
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
              if (currentStep != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: tealLight.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Step $currentStep/$totalSteps',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: tealAccent,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          for (int i = 0; i < steps.length; i++)
            _buildWorkflowStepRow(steps[i], isLast: i == steps.length - 1),
        ],
      ),
    );
  }

  Widget _buildBidsSummaryCard(
    BlackbuckLoadModel load,
    List<Map<String, dynamic>> bids,
  ) {
    final isBooked = load.isBidAccepted ||
        load.isConfirmedBooking ||
        (load.bookingId != null && load.bookingId!.trim().isNotEmpty);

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
              const Icon(Icons.gavel_rounded, color: tealAccent, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Transporter Bids (${bids.length})',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: CooliColors.textDark,
                  ),
                ),
              ),
              if (!isBooked)
                TextButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => BidsReceivedView(
                          loadId: _primaryLoadId,
                          pickupLocation: load.loadingPoint,
                          dropLocation: load.unloadingPoint,
                          materialType:
                              load.materialTypeDisplay ?? load.product,
                          truckType: load.truckTypeDisplay ?? load.truckType,
                        ),
                      ),
                    ).then((_) => _fetchWorkflow());
                  },
                  child: const Text(
                    'Manage Bids',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: tealAccent,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          for (int i = 0; i < bids.length; i++) ...[
            if (i > 0)
              const Divider(height: 16, color: CooliColors.borderLight),
            _buildBidTile(bids[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildBidTile(Map<String, dynamic> bid) {
    final name = (bid['transporter_name'] ?? 'Transporter').toString().trim();
    final amountRaw = bid['bid_amount']?.toString() ?? '';
    final amount = double.tryParse(amountRaw);
    final amountText = amount != null ? '₹ ${amount.round()}' : amountRaw;
    final truckNo = bid['truck_number']?.toString() ?? '';
    final driverName = bid['driver_name']?.toString() ?? '';
    final eta = bid['eta_hours'];
    final bidStatus = (bid['status'] ?? 'pending').toString().toUpperCase();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name.isNotEmpty ? name : 'Transporter',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: CooliColors.textDark,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                [
                  if (truckNo.isNotEmpty) truckNo,
                  if (driverName.isNotEmpty) 'Driver: $driverName',
                  if (eta != null) 'ETA: ${eta}h',
                ].join(' • '),
                style: const TextStyle(
                  fontSize: 12,
                  color: CooliColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              amountText,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: tealAccent,
              ),
            ),
            const SizedBox(height: 3),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                bidStatus,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: CooliColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ],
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
          _buildInfoRow(
            'Material Type',
            load.materialTypeDisplay ?? load.product,
          ),
          _buildInfoRow(
            'Weight',
            load.capacity.isNotEmpty ? load.capacity : '${load.totalLoad} Ton',
          ),
          _buildInfoRow(
            'Truck Type',
            load.truckTypeDisplay ?? load.truckType,
          ),
          _buildInfoRow('Agreed / Est. Fare', _formatFare(load)),
          _buildInfoRow('Payment Terms', load.paymentTerms),
          if (load.specialRequirements != null &&
              load.specialRequirements!.trim().isNotEmpty)
            _buildInfoRow('Special Notes', load.specialRequirements!.trim()),
        ],
      ),
    );
  }

  Widget _buildTransporterDriverCard(BlackbuckLoadModel load) {
    final driverPhone = load.driverMobileNumber?.trim() ?? '';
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
            'Transporter & Driver',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: CooliColors.textDark,
            ),
          ),
          const SizedBox(height: 10),
          _buildInfoRow('Transporter', load.transporterName),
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
          if (driverPhone.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  const SizedBox(
                    width: 130,
                    child: Text(
                      'Driver Contact',
                      style: TextStyle(
                        fontSize: 13,
                        color: CooliColors.textMuted,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      driverPhone,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: CooliColors.textDark,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.copy_rounded,
                      size: 17,
                      color: tealAccent,
                    ),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: driverPhone));
                      showCooliToast(
                        context,
                        message: 'Driver phone copied',
                        icon: Icons.copy_rounded,
                        iconColor: tealAccent,
                      );
                    },
                  ),
                ],
              ),
            ),
          if (load.etaHours != null)
            _buildInfoRow('Estimated Transit', '${load.etaHours} Hours'),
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
            'Additional Workflow Info',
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
