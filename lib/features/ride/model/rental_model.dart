import 'package:cooli/helpers/url_helpers.dart';

class RentalVehicleType {
  final int id;
  final int? service;
  final String serviceName;
  final String name;
  final String description;
  final String icon;
  final bool isActive;

  const RentalVehicleType({
    required this.id,
    this.service,
    this.serviceName = '',
    required this.name,
    this.description = '',
    this.icon = '',
    this.isActive = true,
  });

  factory RentalVehicleType.fromJson(Map<String, dynamic> json) {
    return RentalVehicleType(
      id: _parseInt(json['id']) ?? 0,
      service: _parseInt(json['service']),
      serviceName: json['service_name']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Rental',
      description: json['description']?.toString() ?? '',
      icon: json['icon']?.toString() ?? '',
      isActive: json['is_active'] != false,
    );
  }
}

class RentalFareBreakdown {
  final double perDayRate;
  final int rentalDays;
  final String durationLabel;
  final int includedKmPerDay;
  final int includedKm;
  final String calculation;
  final double startingEstimate;
  final String terms;

  const RentalFareBreakdown({
    required this.perDayRate,
    required this.rentalDays,
    required this.durationLabel,
    required this.includedKmPerDay,
    required this.includedKm,
    required this.calculation,
    required this.startingEstimate,
    required this.terms,
  });

  factory RentalFareBreakdown.fromJson(Map<String, dynamic> json) {
    final days = _parseInt(json['rental_days']) ?? 1;
    final perDay = _parseDouble(json['per_day_rate']) ?? 500.0;
    final kmPerDay = _parseInt(json['included_km_per_day']) ?? 100;
    return RentalFareBreakdown(
      perDayRate: perDay,
      rentalDays: days,
      durationLabel:
          json['duration_label']?.toString() ?? '$days ${days == 1 ? 'day' : 'days'}',
      includedKmPerDay: kmPerDay,
      includedKm: _parseInt(json['included_km']) ?? (kmPerDay * days),
      calculation: json['calculation']?.toString() ?? '',
      startingEstimate: _parseDouble(json['starting_estimate']) ?? (perDay * days),
      terms: json['terms']?.toString() ??
          'Final charges may vary based on the rental terms.',
    );
  }
}

class RentalOptionsResponse {
  final RentalVehicleType? vehicleType;
  final double perDayRate;
  final int includedKmPerDay;
  final int rentalDays;
  final int days;
  final String durationLabel;
  final int includedKm;
  final String includedDistanceLabel;
  final double startingEstimate;
  final double estimatedFare;
  final String rateLabel;
  final List<String> pickupOptions;
  final List<String> paymentMethods;
  final String terms;

  const RentalOptionsResponse({
    this.vehicleType,
    required this.perDayRate,
    required this.includedKmPerDay,
    required this.rentalDays,
    required this.days,
    required this.durationLabel,
    required this.includedKm,
    required this.includedDistanceLabel,
    required this.startingEstimate,
    required this.estimatedFare,
    required this.rateLabel,
    required this.pickupOptions,
    required this.paymentMethods,
    required this.terms,
  });

  factory RentalOptionsResponse.fromJson(Map<String, dynamic> json) {
    final days = _parseInt(json['days'] ?? json['rental_days']) ?? 1;
    final perDayRate = _parseDouble(json['per_day_rate']) ?? 500.0;
    final kmPerDay = _parseInt(json['included_km_per_day']) ?? 100;
    final includedKm = _parseInt(json['included_km']) ?? (kmPerDay * days);
    final startingEstimate =
        _parseDouble(json['starting_estimate']) ?? (perDayRate * days);
    final estimatedFare =
        _parseDouble(json['estimated_fare']) ?? startingEstimate;

    return RentalOptionsResponse(
      vehicleType: json['vehicle_type'] is Map
          ? RentalVehicleType.fromJson(
              Map<String, dynamic>.from(json['vehicle_type'] as Map),
            )
          : null,
      perDayRate: perDayRate,
      includedKmPerDay: kmPerDay,
      rentalDays: _parseInt(json['rental_days']) ?? days,
      days: days,
      durationLabel: json['duration_label']?.toString() ??
          '$days ${days == 1 ? 'day' : 'days'}',
      includedKm: includedKm,
      includedDistanceLabel: json['included_distance_label']?.toString() ??
          '$includedKm km included',
      startingEstimate: startingEstimate,
      estimatedFare: estimatedFare,
      rateLabel: json['rate_label']?.toString() ??
          '₹${perDayRate.toStringAsFixed(2)}/day',
      pickupOptions: _parseStringList(
        json['pickup_options'],
        fallback: const ['leave_now', 'leave_later'],
      ),
      paymentMethods: _parseStringList(
        json['payment_methods'],
        fallback: const ['cash', 'upi', 'wallet'],
      ),
      terms: json['terms']?.toString() ??
          'Final charges may vary based on the rental terms.',
    );
  }
}

class RentalEstimateItem {
  final RentalVehicleType? vehicleType;
  final double distanceKm;
  final double baseFare;
  final double distanceCharge;
  final double surgeMultiplier;
  final double additionalServiceCharge;
  final double minimumFare;
  final double estimatedFare;
  final int estimatedTravelTime;
  final double perDayRate;
  final String rateLabel;
  final int days;
  final String durationLabel;
  final int includedKm;
  final String includedDistanceLabel;
  final double startingEstimate;
  final String pickupMode;
  final RentalFareBreakdown? fareBreakdown;

  const RentalEstimateItem({
    this.vehicleType,
    required this.distanceKm,
    required this.baseFare,
    required this.distanceCharge,
    required this.surgeMultiplier,
    required this.additionalServiceCharge,
    required this.minimumFare,
    required this.estimatedFare,
    required this.estimatedTravelTime,
    required this.perDayRate,
    required this.rateLabel,
    required this.days,
    required this.durationLabel,
    required this.includedKm,
    required this.includedDistanceLabel,
    required this.startingEstimate,
    required this.pickupMode,
    this.fareBreakdown,
  });

  factory RentalEstimateItem.fromJson(Map<String, dynamic> json) {
    final days = _parseInt(json['days'] ?? json['rental_days']) ?? 1;
    final perDay = _parseDouble(json['per_day_rate']) ?? 500.0;
    final includedKm = _parseInt(json['included_km']) ?? (100 * days);
    final estFare =
        _parseDouble(json['estimated_fare']) ?? (perDay * days);
    return RentalEstimateItem(
      vehicleType: json['vehicle_type'] is Map
          ? RentalVehicleType.fromJson(
              Map<String, dynamic>.from(json['vehicle_type'] as Map),
            )
          : null,
      distanceKm: _parseDouble(json['distance_km']) ?? includedKm.toDouble(),
      baseFare: _parseDouble(json['base_fare']) ?? estFare,
      distanceCharge: _parseDouble(json['distance_charge']) ?? 0.0,
      surgeMultiplier: _parseDouble(json['surge_multiplier']) ?? 1.0,
      additionalServiceCharge:
          _parseDouble(json['additional_service_charge']) ?? 0.0,
      minimumFare: _parseDouble(json['minimum_fare']) ?? estFare,
      estimatedFare: estFare,
      estimatedTravelTime: _parseInt(json['estimated_travel_time']) ?? 0,
      perDayRate: perDay,
      rateLabel: json['rate_label']?.toString() ??
          '₹${perDay.toStringAsFixed(2)}/day',
      days: days,
      durationLabel: json['duration_label']?.toString() ??
          '$days ${days == 1 ? 'day' : 'days'}',
      includedKm: includedKm,
      includedDistanceLabel: json['included_distance_label']?.toString() ??
          '$includedKm km included',
      startingEstimate:
          _parseDouble(json['starting_estimate']) ?? estFare,
      pickupMode: json['pickup_mode']?.toString() ?? 'leave_now',
      fareBreakdown: json['fare_breakdown'] is Map
          ? RentalFareBreakdown.fromJson(
              Map<String, dynamic>.from(json['fare_breakdown'] as Map),
            )
          : null,
    );
  }
}

class RentalCalculateFareResponse {
  final RentalVehicleType? vehicleType;
  final String pickupAddress;
  final String pickupMode;
  final String? scheduledPickupTime;
  final String paymentMethod;
  final double estimatedFare;
  final bool isRental;
  final double perDayRate;
  final String rateLabel;
  final int rentalDays;
  final int days;
  final String durationLabel;
  final int includedKmPerDay;
  final int includedKm;
  final String includedDistanceLabel;
  final double startingEstimate;
  final RentalFareBreakdown? fareBreakdown;
  final List<RentalEstimateItem> estimates;

  const RentalCalculateFareResponse({
    this.vehicleType,
    required this.pickupAddress,
    required this.pickupMode,
    this.scheduledPickupTime,
    required this.paymentMethod,
    required this.estimatedFare,
    required this.isRental,
    required this.perDayRate,
    required this.rateLabel,
    required this.rentalDays,
    required this.days,
    required this.durationLabel,
    required this.includedKmPerDay,
    required this.includedKm,
    required this.includedDistanceLabel,
    required this.startingEstimate,
    this.fareBreakdown,
    required this.estimates,
  });

  factory RentalCalculateFareResponse.fromJson(Map<String, dynamic> json) {
    final days = _parseInt(json['days'] ?? json['rental_days']) ?? 1;
    final perDayRate = _parseDouble(json['per_day_rate']) ?? 500.0;
    final kmPerDay = _parseInt(json['included_km_per_day']) ?? 100;
    final includedKm = _parseInt(json['included_km']) ?? (kmPerDay * days);
    final startingEstimate =
        _parseDouble(json['starting_estimate']) ?? (perDayRate * days);
    final estimatedFare =
        _parseDouble(json['estimated_fare']) ?? startingEstimate;

    final rawEstimates = json['estimates'] as List? ?? const [];
    final estimates = rawEstimates
        .whereType<Map>()
        .map((e) => RentalEstimateItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    return RentalCalculateFareResponse(
      vehicleType: json['vehicle_type'] is Map
          ? RentalVehicleType.fromJson(
              Map<String, dynamic>.from(json['vehicle_type'] as Map),
            )
          : null,
      pickupAddress: json['pickup_address']?.toString() ?? '',
      pickupMode: json['pickup_mode']?.toString() ?? 'leave_now',
      scheduledPickupTime: json['scheduled_pickup_time']?.toString(),
      paymentMethod: json['payment_method']?.toString() ?? 'cash',
      estimatedFare: estimatedFare,
      isRental: json['is_rental'] != false,
      perDayRate: perDayRate,
      rateLabel: json['rate_label']?.toString() ??
          '₹${perDayRate.toStringAsFixed(2)}/day',
      rentalDays: _parseInt(json['rental_days']) ?? days,
      days: days,
      durationLabel: json['duration_label']?.toString() ??
          '$days ${days == 1 ? 'day' : 'days'}',
      includedKmPerDay: kmPerDay,
      includedKm: includedKm,
      includedDistanceLabel: json['included_distance_label']?.toString() ??
          '$includedKm km included',
      startingEstimate: startingEstimate,
      fareBreakdown: json['fare_breakdown'] is Map
          ? RentalFareBreakdown.fromJson(
              Map<String, dynamic>.from(json['fare_breakdown'] as Map),
            )
          : null,
      estimates: estimates,
    );
  }
}

class RentalPaymentInfo {
  final int bookingId;
  final String bookingType;
  final String referenceId;
  final double amount;
  final String amountStr;
  final String currency;
  final String paymentStatus;
  final bool isPaid;
  final bool paymentRequired;
  final String? paymentMethod;
  final List<String> paymentOptions;
  final String? upiId;
  final String? upiUri;

  const RentalPaymentInfo({
    required this.bookingId,
    required this.bookingType,
    required this.referenceId,
    required this.amount,
    required this.amountStr,
    required this.currency,
    required this.paymentStatus,
    required this.isPaid,
    required this.paymentRequired,
    this.paymentMethod,
    required this.paymentOptions,
    this.upiId,
    this.upiUri,
  });

  factory RentalPaymentInfo.fromJson(Map<String, dynamic> json) {
    final amount = _parseDouble(json['amount']) ?? 0.0;
    return RentalPaymentInfo(
      bookingId: _parseInt(json['booking_id']) ?? 0,
      bookingType: json['booking_type']?.toString() ?? 'ride',
      referenceId: json['reference_id']?.toString() ?? '',
      amount: amount,
      amountStr: json['amount_str']?.toString() ?? amount.toStringAsFixed(2),
      currency: json['currency']?.toString() ?? 'INR',
      paymentStatus: json['payment_status']?.toString() ?? 'pending',
      isPaid: json['is_paid'] == true,
      paymentRequired: json['payment_required'] == true,
      paymentMethod: json['payment_method']?.toString(),
      paymentOptions: _parseStringList(
        json['payment_options'],
        fallback: const ['upi', 'cash', 'wallet'],
      ),
      upiId: json['upi_id']?.toString(),
      upiUri: json['upi_uri']?.toString(),
    );
  }
}

class RentalBookingModel {
  final int id;
  final int user;
  final String? userMobile;
  final int vehicleType;
  final String vehicleTypeName;
  final String vehicleTypeService;
  final String pickupAddress;
  final double pickupLatitude;
  final double pickupLongitude;
  final String pickupInstructions;
  final String dropAddress;
  final double dropLatitude;
  final double dropLongitude;
  final String dropInstructions;
  final int numberOfPassengers;
  final int? driverId;
  final String? driverName;
  final String? driverMobile;
  final String? driverPhoto;
  final String? vehicleNumber;
  final double? distanceKm;
  final double? estimatedFare;
  final int? estimatedTravelTime;
  final double? finalFare;
  final double? actualDistanceKm;
  final int? actualTravelTime;
  final String status;
  final String? statusDisplay;
  final String? startOtp;
  final bool otpVerified;
  final String? scheduledPickupTime;
  final String? driverAssignedTime;
  final String? driverArrivingTime;
  final String? driverArrivedTime;
  final String? rideStartedTime;
  final String? rideCompletedTime;
  final String? driversNotifiedTime;
  final String? createdAt;
  final String? updatedAt;
  final double? actualFare;
  final double? fare;
  final double? amount;
  final double? totalAmount;
  final String currency;
  final bool isCompleted;
  final String paymentStatus;
  final bool paymentRequired;
  final String? paymentMethod;
  final List<String> paymentOptions;
  final RentalPaymentInfo? payment;
  final bool isRental;
  final double perDayRate;
  final String rateLabel;
  final int rentalDays;
  final int days;
  final String durationLabel;
  final int includedKmPerDay;
  final int includedKm;
  final String includedDistanceLabel;
  final double startingEstimate;
  final String pickupMode;
  final RentalFareBreakdown? fareBreakdown;

  const RentalBookingModel({
    required this.id,
    required this.user,
    this.userMobile,
    required this.vehicleType,
    required this.vehicleTypeName,
    required this.vehicleTypeService,
    required this.pickupAddress,
    required this.pickupLatitude,
    required this.pickupLongitude,
    this.pickupInstructions = '',
    required this.dropAddress,
    required this.dropLatitude,
    required this.dropLongitude,
    this.dropInstructions = '',
    this.numberOfPassengers = 4,
    this.driverId,
    this.driverName,
    this.driverMobile,
    this.driverPhoto,
    this.vehicleNumber,
    this.distanceKm,
    this.estimatedFare,
    this.estimatedTravelTime,
    this.finalFare,
    this.actualDistanceKm,
    this.actualTravelTime,
    required this.status,
    this.statusDisplay,
    this.startOtp,
    this.otpVerified = false,
    this.scheduledPickupTime,
    this.driverAssignedTime,
    this.driverArrivingTime,
    this.driverArrivedTime,
    this.rideStartedTime,
    this.rideCompletedTime,
    this.driversNotifiedTime,
    this.createdAt,
    this.updatedAt,
    this.actualFare,
    this.fare,
    this.amount,
    this.totalAmount,
    this.currency = 'INR',
    this.isCompleted = false,
    this.paymentStatus = 'pending',
    this.paymentRequired = false,
    this.paymentMethod,
    this.paymentOptions = const ['upi', 'cash', 'wallet'],
    this.payment,
    this.isRental = true,
    this.perDayRate = 500.0,
    this.rateLabel = '',
    this.rentalDays = 1,
    this.days = 1,
    this.durationLabel = '1 day',
    this.includedKmPerDay = 100,
    this.includedKm = 100,
    this.includedDistanceLabel = '100 km included',
    this.startingEstimate = 500.0,
    this.pickupMode = 'leave_now',
    this.fareBreakdown,
  });

  factory RentalBookingModel.fromJson(Map<String, dynamic> json) {
    final days = _parseInt(json['days'] ?? json['rental_days']) ?? 1;
    final perDayRate = _parseDouble(json['per_day_rate']) ?? 500.0;
    final kmPerDay = _parseInt(json['included_km_per_day']) ?? 100;
    final includedKm = _parseInt(json['included_km']) ?? (kmPerDay * days);
    final estFare = _parseDouble(json['estimated_fare']);
    final startingEst =
        _parseDouble(json['starting_estimate']) ?? estFare ?? (perDayRate * days);

    final driverMap = json['driver'] is Map
        ? Map<String, dynamic>.from(json['driver'] as Map)
        : null;

    String? resolvePhotoUrl(List<dynamic> candidates) {
      for (final c in candidates) {
        final raw = c?.toString().trim();
        if (raw == null || raw.isEmpty || raw.toLowerCase() == 'null') {
          continue;
        }
        if (raw.startsWith('http://') || raw.startsWith('https://')) {
          return raw;
        }
        final baseUri = Uri.parse(UrlHelpers.baseURL);
        final origin =
            '${baseUri.scheme}://${baseUri.host}${baseUri.hasPort ? ':${baseUri.port}' : ''}';
        return raw.startsWith('/') ? '$origin$raw' : '$origin/$raw';
      }
      return null;
    }

    return RentalBookingModel(
      id: _parseInt(json['id'] ?? json['booking_id']) ?? 0,
      user: _parseInt(json['user']) ?? 0,
      userMobile: json['user_mobile']?.toString(),
      vehicleType: _parseInt(json['vehicle_type']) ?? 25,
      vehicleTypeName: json['vehicle_type_name']?.toString() ?? 'Rental',
      vehicleTypeService: json['vehicle_type_service']?.toString() ?? 'Ride',
      pickupAddress: json['pickup_address']?.toString() ?? '',
      pickupLatitude:
          _parseDouble(json['pickup_latitude'] ?? json['pickup_lat']) ?? 0.0,
      pickupLongitude:
          _parseDouble(json['pickup_longitude'] ?? json['pickup_lng']) ?? 0.0,
      pickupInstructions: json['pickup_instructions']?.toString() ?? '',
      dropAddress: json['drop_address']?.toString() ?? '',
      dropLatitude:
          _parseDouble(json['drop_latitude'] ?? json['drop_lat']) ?? 0.0,
      dropLongitude:
          _parseDouble(json['drop_longitude'] ?? json['drop_lng']) ?? 0.0,
      dropInstructions: json['drop_instructions']?.toString() ?? '',
      numberOfPassengers: _parseInt(json['number_of_passengers']) ?? 4,
      driverId: _parseInt(
        json['driver_id'] ??
            (json['driver'] is int ? json['driver'] : driverMap?['id']),
      ),
      driverName: (json['driver_name'] ??
              driverMap?['driver_name'] ??
              driverMap?['name'])
          ?.toString(),
      driverMobile: (json['driver_mobile'] ??
              driverMap?['driver_mobile'] ??
              driverMap?['mobile'])
          ?.toString(),
      driverPhoto: resolvePhotoUrl([
        json['driver_photo'],
        json['driver_profile_photo'],
        driverMap?['photo'],
        driverMap?['profile_photo'],
        driverMap?['driver_photo'],
        driverMap?['driver_profile_photo'],
      ]),
      vehicleNumber:
          (json['vehicle_number'] ?? driverMap?['vehicle_number'])?.toString(),
      distanceKm: _parseDouble(json['distance_km']),
      estimatedFare: estFare,
      estimatedTravelTime: _parseInt(json['estimated_travel_time']),
      finalFare: _parseDouble(json['final_fare']),
      actualDistanceKm: _parseDouble(json['actual_distance_km']),
      actualTravelTime: _parseInt(json['actual_travel_time']),
      status: json['status']?.toString() ?? 'pending',
      statusDisplay: json['status_display']?.toString(),
      startOtp: json['start_otp']?.toString(),
      otpVerified: json['otp_verified'] == true,
      scheduledPickupTime: json['scheduled_pickup_time']?.toString(),
      driverAssignedTime: json['driver_assigned_time']?.toString(),
      driverArrivingTime: json['driver_arriving_time']?.toString(),
      driverArrivedTime: json['driver_arrived_time']?.toString(),
      rideStartedTime: json['ride_started_time']?.toString(),
      rideCompletedTime: json['ride_completed_time']?.toString(),
      driversNotifiedTime: json['drivers_notified_time']?.toString(),
      createdAt: json['created_at']?.toString(),
      updatedAt: json['updated_at']?.toString(),
      actualFare: _parseDouble(json['actual_fare']),
      fare: _parseDouble(json['fare']),
      amount: _parseDouble(json['amount']),
      totalAmount: _parseDouble(json['total_amount']),
      currency: json['currency']?.toString() ?? 'INR',
      isCompleted: json['is_completed'] == true,
      paymentStatus: json['payment_status']?.toString() ?? 'pending',
      paymentRequired: json['payment_required'] == true,
      paymentMethod: json['payment_method']?.toString(),
      paymentOptions: _parseStringList(
        json['payment_options'],
        fallback: const ['upi', 'cash', 'wallet'],
      ),
      payment: json['payment'] is Map
          ? RentalPaymentInfo.fromJson(
              Map<String, dynamic>.from(json['payment'] as Map),
            )
          : null,
      isRental: json['is_rental'] != false,
      perDayRate: perDayRate,
      rateLabel: json['rate_label']?.toString() ??
          '₹${perDayRate.toStringAsFixed(2)}/day',
      rentalDays: _parseInt(json['rental_days']) ?? days,
      days: days,
      durationLabel: json['duration_label']?.toString() ??
          '$days ${days == 1 ? 'day' : 'days'}',
      includedKmPerDay: kmPerDay,
      includedKm: includedKm,
      includedDistanceLabel: json['included_distance_label']?.toString() ??
          '$includedKm km included',
      startingEstimate: startingEst,
      pickupMode: json['pickup_mode']?.toString() ?? 'leave_now',
      fareBreakdown: json['fare_breakdown'] is Map
          ? RentalFareBreakdown.fromJson(
              Map<String, dynamic>.from(json['fare_breakdown'] as Map),
            )
          : null,
    );
  }

  bool get isCancelled {
    final s = status.toLowerCase().trim();
    return s == 'cancelled' || s == 'canceled';
  }

  bool get isCancellable {
    final s = status.toLowerCase().trim();
    return !isCancelled && !isCompleted && s != 'completed' && s != 'rejected';
  }

  double get effectiveFare =>
      finalFare ??
      actualFare ??
      totalAmount ??
      amount ??
      estimatedFare ??
      fare ??
      startingEstimate;

  String get displayStatus {
    if (statusDisplay != null && statusDisplay!.trim().isNotEmpty) {
      return statusDisplay!.trim();
    }
    return status
        .split('_')
        .where((e) => e.isNotEmpty)
        .map((e) => e[0].toUpperCase() + e.substring(1))
        .join(' ');
  }

  String get formattedCreatedAt {
    if (createdAt == null || createdAt!.isEmpty) return 'Recent booking';
    try {
      final dt = DateTime.parse(createdAt!).toLocal();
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
      final m = months[dt.month - 1];
      final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
      final ampm = dt.hour >= 12 ? 'PM' : 'AM';
      final min = dt.minute.toString().padLeft(2, '0');
      return '${dt.day} $m ${dt.year} • $h:$min $ampm';
    } catch (_) {
      return createdAt!.split('T').first;
    }
  }
}

class RentalCancelResponse {
  final bool success;
  final String message;
  final int? bookingId;
  final String? status;
  final String? statusDisplay;
  final String? cancelledBy;
  final String? reason;

  const RentalCancelResponse({
    required this.success,
    required this.message,
    this.bookingId,
    this.status,
    this.statusDisplay,
    this.cancelledBy,
    this.reason,
  });

  factory RentalCancelResponse.fromJson(
    Map<String, dynamic> json, {
    bool success = true,
  }) {
    return RentalCancelResponse(
      success: success,
      message: json['message']?.toString() ??
          json['detail']?.toString() ??
          json['error']?.toString() ??
          (success
              ? 'Ride cancelled successfully'
              : 'Unable to cancel booking'),
      bookingId: _parseInt(json['booking_id']),
      status: json['status']?.toString(),
      statusDisplay: json['status_display']?.toString(),
      cancelledBy: json['cancelled_by']?.toString(),
      reason: json['reason']?.toString(),
    );
  }
}

int? _parseInt(dynamic val) {
  if (val == null) return null;
  if (val is int) return val;
  if (val is num) return val.toInt();
  return int.tryParse(val.toString());
}

double? _parseDouble(dynamic val) {
  if (val == null) return null;
  if (val is num) return val.toDouble();
  return double.tryParse(val.toString());
}

List<String> _parseStringList(dynamic val, {List<String> fallback = const []}) {
  if (val is List) {
    final parsed = val
        .map((e) => e?.toString().trim() ?? '')
        .where((e) => e.isNotEmpty)
        .toList();
    if (parsed.isNotEmpty) return parsed;
  }
  return fallback;
}
