import 'dart:developer';
import 'dart:ui';
import 'package:dio/dio.dart';
import 'package:cooli/features/ride/model/ride_model.dart';
import 'package:cooli/services/web_api_services.dart';
import 'package:cooli/utils/urls.dart';
import 'package:flutter/material.dart';

class RideRepo {
  final Dio _dio;

  RideRepo({Dio? dio}) : _dio = dio ?? WebAPIService().dio;

  /// Fetch Vehicle Types strictly from backend API: GET /ride/vehicle-types/
  Future<({List<RideOption> options, String? error})>
      fetchLiveVehicleTypes() async {
    try {
      final response = await _dio.get(
        urlRideVehicleTypes,
        options: Options(
          headers: {'Accept': 'application/json'},
          sendTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 10),
        ),
      );
      List rawList = [];
      if (response.data is List) {
        rawList = response.data as List;
      } else if (response.data is Map) {
        final map = response.data as Map;
        if (map['results'] is List) {
          rawList = map['results'] as List;
        } else if (map['vehicle_types'] is List) {
          rawList = map['vehicle_types'] as List;
        } else if (map['data'] is List) {
          rawList = map['data'] as List;
        }
      }
      final list = rawList
          .whereType<Map>()
          .map((item) => RideOption.fromJson(Map<String, dynamic>.from(item)))
          .where((opt) => opt.isActive)
          .toList();
      if (list.isEmpty) {
        return (
          options: <RideOption>[],
          error: 'No ride vehicles are currently available.',
        );
      }
      return (options: list, error: null);
    } catch (e) {
      log('[RideRepo] fetchLiveVehicleTypes error: $e');
      return (
        options: <RideOption>[],
        error: 'Unable to load available vehicles. Please try again.',
      );
    }
  }

  /// Fetch Vehicle Types strictly from backend API: GET /ride/vehicle-types/
  Future<List<RideOption>> fetchVehicleTypes() async {
    final res = await fetchLiveVehicleTypes();
    return res.options;
  }

  /// Calculate Fare: POST /ride/calculate-fare/
  Future<RideCalculateFareResponse?> calculateFare({
    required String pickupAddress,
    required int vehicleTypeId,
    required double pickupLatitude,
    required double pickupLongitude,
    required String dropAddress,
    required double dropLatitude,
    required double dropLongitude,
  }) async {
    double formatCoord(double val) => double.parse(val.toStringAsFixed(6));

    final payload = {
      'pickup_address': pickupAddress,
      'vehicle_type_id': vehicleTypeId,
      'pickup_latitude': formatCoord(pickupLatitude),
      'pickup_longitude': formatCoord(pickupLongitude),
      'drop_address': dropAddress,
      'drop_latitude': formatCoord(dropLatitude),
      'drop_longitude': formatCoord(dropLongitude),
    };
    try {
      final response = await _dio.post(
        urlRideCalculateFare,
        data: payload,
        options: Options(headers: {'Content-Type': 'application/json'}),
      );
      if (response.data is Map) {
        return RideCalculateFareResponse.fromJson(
            Map<String, dynamic>.from(response.data as Map));
      }
    } catch (e) {
      log('[RideRepo] calculateFare error: $e');
    }
    return null;
  }

  bool _isCreatingBookingInProgress = false;

  static const Set<String> _allowedRideBookingKeys = {
    'user',
    'vehicle_type',
    'pickup_address',
    'pickup_latitude',
    'pickup_longitude',
    'pickup_instructions',
    'drop_address',
    'drop_latitude',
    'drop_longitude',
    'drop_instructions',
    'number_of_passengers',
    'scheduled_pickup_time',
  };

  /// Create Ride Booking: POST /ride/bookings/
  Future<RideBookingResponse?> createRideBooking(
      Map<String, dynamic> payload) async {
    if (_isCreatingBookingInProgress) {
      log('[RideRepo] createRideBooking already in flight, avoiding duplicate call.');
      return null;
    }
    _isCreatingBookingInProgress = true;

    try {
      // Retain only fields supported by the ride booking endpoint.
      final sanitizedPayload = <String, dynamic>{};
      for (final key in _allowedRideBookingKeys) {
        if (payload.containsKey(key)) {
          sanitizedPayload[key] = payload[key];
        }
      }

      for (final key in [
        'pickup_latitude',
        'pickup_longitude',
        'drop_latitude',
        'drop_longitude'
      ]) {
        if (sanitizedPayload[key] is num) {
          sanitizedPayload[key] =
              (sanitizedPayload[key] as num).toDouble().toStringAsFixed(6);
        }
      }

      final response = await _dio.post(
        urlRideBookings,
        data: sanitizedPayload,
        options: Options(headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        }),
      );
      if (response.data is Map) {
        return RideBookingResponse.fromJson(
            Map<String, dynamic>.from(response.data as Map));
      }
    } catch (e) {
      log('[RideRepo] createRideBooking error: $e');
      if (e is DioException &&
          e.response?.data != null &&
          e.response!.data is Map) {
        return RideBookingResponse.fromJson(
            Map<String, dynamic>.from(e.response!.data as Map));
      }
    } finally {
      _isCreatingBookingInProgress = false;
    }
    return null;
  }

  /// Customer Poll Ride Status (Gets Driver & Start OTP): GET /api/rides/{booking_id}/status/
  Future<RideBookingData?> fetchRideStatus(int bookingId) async {
    try {
      final response = await _dio.get(
        urlRideStatus(bookingId),
        options: Options(
          headers: {'Accept': 'application/json'},
          sendTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 10),
        ),
      );
      if (response.data is Map) {
        final map = Map<String, dynamic>.from(response.data as Map);
        if (map['booking'] is Map) {
          final merged = Map<String, dynamic>.from(map['booking'] as Map);
          for (final entry in map.entries) {
            if (entry.key != 'booking' && entry.value != null) {
              merged[entry.key] = entry.value;
            }
          }
          return RideBookingData.fromJson(merged);
        }
        return RideBookingData.fromJson(map);
      }
    } catch (e) {
      log('[RideRepo] fetchRideStatus error: $e');
    }
    return null;
  }

  /// Comprehensive Ride History (Paginated): GET /api/ride/history/?user_id={userId}&page={page}&page_size={pageSize}
  Future<List<RideBookingData>> fetchRideHistory({
    int? userId,
    int page = 1,
    int pageSize = 20,
    String? status,
  }) async {
    final uid = (userId != null && userId > 0) ? userId : 1;
    try {
      final queryParams = <String, dynamic>{
        'user_id': uid,
        'page': page,
        'page_size': pageSize,
        if (status != null && status.isNotEmpty) 'status': status,
      };
      final response = await _dio.get(
        urlRideHistory,
        queryParameters: queryParams,
        options: Options(
          headers: {'Accept': 'application/json'},
          sendTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 12),
        ),
      );

      List rawList = [];
      if (response.data is List) {
        rawList = response.data as List;
      } else if (response.data is Map) {
        final map = response.data as Map;
        if (map['results'] is List) {
          rawList = map['results'] as List;
        } else if (map['bookings'] is List) {
          rawList = map['bookings'] as List;
        } else if (map['rides'] is List) {
          rawList = map['rides'] as List;
        } else if (map['data'] is List) {
          rawList = map['data'] as List;
        }
      }

      return rawList
          .whereType<Map>()
          .map((item) =>
              RideBookingData.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (e) {
      log('[RideRepo] fetchRideHistory error: $e');
    }
    return [];
  }

  /// Fetch Ride Booking Details: GET /ride/bookings/{booking_id}/
  Future<RideBookingData?> fetchRideBookingDetails(int bookingId) async {
    try {
      final response = await _dio.get(
        '$urlRideBookings$bookingId/',
        options: Options(
          headers: {'Accept': 'application/json'},
          sendTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 10),
        ),
      );
      if (response.data is Map) {
        final map = Map<String, dynamic>.from(response.data as Map);
        if (map['booking'] is Map) {
          return RideBookingData.fromJson(
              Map<String, dynamic>.from(map['booking'] as Map));
        }
        return RideBookingData.fromJson(map);
      }
    } catch (e) {
      log('[RideRepo] fetchRideBookingDetails error: $e');
    }
    return null;
  }

  /// Fetch User Ride Bookings: GET /ride/bookings/list/?user_id={userId}
  Future<List<RideBookingData>> fetchRideBookings({int? userId}) async {
    final uid = (userId != null && userId > 0) ? userId : 1;
    try {
      final response = await _dio.get(
        '$urlRideBookingsList?user_id=$uid',
        options: Options(
          headers: {'Accept': 'application/json'},
          sendTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 12),
        ),
      );

      List rawList = [];
      if (response.data is List) {
        rawList = response.data as List;
      } else if (response.data is Map) {
        final map = response.data as Map;
        if (map['results'] is List) {
          rawList = map['results'] as List;
        } else if (map['bookings'] is List) {
          rawList = map['bookings'] as List;
        } else if (map['data'] is List) {
          rawList = map['data'] as List;
        } else if (map['value'] is List) {
          rawList = map['value'] as List;
        }
      }

      final list = rawList
          .whereType<Map>()
          .map((item) =>
              RideBookingData.fromJson(Map<String, dynamic>.from(item)))
          .where((item) => item.user == uid)
          .toList();

      // Sort by most recent first (descending by createdAt, or descending by id)
      list.sort((a, b) {
        if (a.createdAt != null && b.createdAt != null) {
          try {
            final da = DateTime.parse(a.createdAt!);
            final db = DateTime.parse(b.createdAt!);
            return db.compareTo(da);
          } catch (_) {}
        }
        return b.id.compareTo(a.id);
      });

      return list;
    } catch (e) {
      log('[RideRepo] fetchRideBookings error: $e');
    }
    return [];
  }

  /// Cancel Ride Booking: PUT /api/ride/bookings/{booking_id}/
  Future<({bool success, String message})> cancelRideBooking(
    int bookingId, {
    int? userId,
    String reason = 'Change of plan',
  }) async {
    final endpoint = '$urlRideBookings$bookingId/';
    const payload = <String, dynamic>{'status': 'cancelled'};
    final options = Options(
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      sendTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
    );

    try {
      final response = await _dio.put(
        endpoint,
        data: payload,
        options: options,
      );

      if (response.statusCode == 200 ||
          response.statusCode == 201 ||
          response.statusCode == 204) {
        String msg = 'Ride cancelled successfully';
        if (response.data is Map) {
          final map = response.data as Map;
          final serverMsg = map['message'] ?? map['detail'];
          if (serverMsg != null && serverMsg.toString().trim().isNotEmpty) {
            msg = serverMsg.toString().trim();
          }
        }
        return (success: true, message: msg);
      }

      return (success: false, message: 'Failed to cancel ride');
    } catch (e) {
      debugPrint('[RideRepo] cancelRideBooking error: $e');
      String errorMsg = 'Unable to cancel ride. Please try again.';
      if (e is DioException && e.response?.data is Map) {
        final map = e.response!.data as Map;
        final detail = map['detail'] ?? map['message'] ?? map['error'];
        if (detail != null && detail.toString().trim().isNotEmpty) {
          errorMsg = detail.toString().trim();
        }
      }
      return (success: false, message: errorMsg);
    }
  }

  /// Submit Ride Rating: POST /api/ratings/
  Future<({bool success, String message})> submitRideRating({
    required int userId,
    required int ratedEntityId,
    required int bookingId,
    required int rating,
    String review = '',
    String ratingType = 'driver',
    String serviceType = 'ride',
  }) async {
    final payload = <String, dynamic>{
      'user': userId,
      'rating_type': ratingType,
      'rated_entity_id': ratedEntityId,
      'booking_id': bookingId,
      'service_type': serviceType,
      'rating': rating,
      'review': review.trim(),
    };

    try {
      final response = await _dio.post(
        urlRatings,
        data: payload,
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          sendTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 10),
        ),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        String msg = 'Thank you for your feedback!';
        if (response.data is Map) {
          final map = response.data as Map;
          final serverMsg = map['message'] ?? map['detail'];
          if (serverMsg != null && serverMsg.toString().trim().isNotEmpty) {
            msg = serverMsg.toString().trim();
          }
        }
        return (success: true, message: msg);
      }

      return (success: false, message: 'Failed to submit rating');
    } catch (e) {
      debugPrint('[RideRepo] submitRideRating error: $e');
      String errorMsg = 'Unable to submit rating. Please try again.';
      if (e is DioException && e.response?.data is Map) {
        final map = e.response!.data as Map;
        final detail = map['detail'] ?? map['message'] ?? map['error'];
        if (detail != null && detail.toString().trim().isNotEmpty) {
          errorMsg = detail.toString().trim();
        } else if (map.isNotEmpty) {
          final firstVal = map.values.first;
          if (firstVal is List && firstVal.isNotEmpty) {
            errorMsg = firstVal.first.toString();
          } else if (firstVal != null) {
            errorMsg = firstVal.toString();
          }
        }
      }
      return (success: false, message: errorMsg);
    }
  }

  List<RideOption> getRideOptions() {
    return const [
      RideOption(
        id: '10',
        service: 8,
        name: 'Bike',
        description: 'Two-wheeler ride',
        iconName: 'bike',
        fare: 65.0,
        originalFare: 80.0,
        eta: '2 min away',
        capacity: '1',
        tag: 'Quickest',
        tagColor: Color(0xFF10B981),
        imageAsset: 'assets/images/automobile_3d.png',
        icon: Icons.two_wheeler_rounded,
      ),
      RideOption(
        id: '11',
        service: 8,
        name: 'Auto',
        description: 'Three-wheeler auto rickshaw',
        iconName: 'auto',
        fare: 120.0,
        originalFare: 145.0,
        eta: '3 min away',
        capacity: '3',
        tag: 'Affordable',
        tagColor: Color(0xFF059669),
        imageAsset: 'assets/images/rickshaw_3d.png',
        icon: Icons.electric_rickshaw_rounded,
      ),
      RideOption(
        id: '12',
        service: 8,
        name: 'Car',
        description: 'Standard car ride',
        iconName: 'car',
        fare: 220.0,
        originalFare: 260.0,
        eta: '4 min away',
        capacity: '4',
        tag: 'Most Popular',
        tagColor: Color(0xFF2563EB),
        imageAsset: 'assets/images/dash_ride_car_clean.png',
        icon: Icons.directions_car_filled_rounded,
      ),
      RideOption(
        id: '13',
        service: 8,
        name: 'Premium car',
        description: 'Premium car ride',
        iconName: 'premium_car',
        fare: 340.0,
        originalFare: 390.0,
        eta: '5 min away',
        capacity: '4',
        tag: 'Top Rated',
        tagColor: Color(0xFF7C3AED),
        imageAsset: 'assets/images/ride_premium_car.png',
        icon: Icons.airport_shuttle_rounded,
      ),
      RideOption(
        id: '24',
        service: 8,
        name: 'BMW',
        description: 'VIP RIDE',
        iconName: '',
        fare: 590.0,
        originalFare: 680.0,
        eta: '6 min away',
        capacity: '4',
        tag: 'VIP Luxury',
        tagColor: Color(0xFFD97706),
        imageAsset: 'assets/images/ride_comfort_car.png',
        icon: Icons.stars_rounded,
      ),
    ];
  }

  DriverModel getAssignedDriver() {
    return const DriverModel(
      name: '',
      rating: 0,
      vehicleName: '',
      vehicleNumber: '',
      arrivingTime: '',
      photoUrl: '',
    );
  }
}
