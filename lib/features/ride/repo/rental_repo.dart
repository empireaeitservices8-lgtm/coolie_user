import 'dart:developer';
import 'package:cooli/features/ride/model/rental_model.dart';
import 'package:cooli/services/web_api_services.dart';
import 'package:cooli/utils/urls.dart';
import 'package:dio/dio.dart';

class RentalRepo {
  final Dio _dio;

  RentalRepo({Dio? dio}) : _dio = dio ?? WebAPIService().dio;

  double _roundCoord(double value) => double.parse(value.toStringAsFixed(6));

  String _extractErrorMessage(Object error, String fallback) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        final direct = data['error'] ?? data['detail'] ?? data['message'];
        if (direct != null && direct.toString().trim().isNotEmpty) {
          return direct.toString().trim();
        }
        final parts = <String>[];
        data.forEach((k, v) {
          if (v is List && v.isNotEmpty) {
            parts.add('$k: ${v.join(', ')}');
          } else if (v != null && v.toString().trim().isNotEmpty) {
            parts.add('$k: $v');
          }
        });
        if (parts.isNotEmpty) return parts.join('\n');
      }
      if (error.message != null && error.message!.trim().isNotEmpty) {
        return error.message!.trim();
      }
    }
    return fallback;
  }

  /// GET {{base_url}}/rentals/options/?days={{days}}
  Future<({RentalOptionsResponse? data, String? error})> fetchRentalOptions({
    required int days,
  }) async {
    try {
      final response = await _dio.get(
        urlRentalOptions,
        queryParameters: {'days': days},
        options: Options(
          headers: {'Accept': 'application/json'},
          sendTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 12),
        ),
      );

      if (response.data is Map) {
        final map = Map<String, dynamic>.from(response.data as Map);
        return (data: RentalOptionsResponse.fromJson(map), error: null);
      }
      return (
        data: null,
        error: 'Unexpected response from rental options service.',
      );
    } catch (e) {
      log('[RentalRepo] fetchRentalOptions error: $e');
      return (
        data: null,
        error: _extractErrorMessage(
          e,
          'Unable to load rental options. Please try again.',
        ),
      );
    }
  }

  /// POST {{base_url}}/rentals/calculate-fare/
  Future<({RentalCalculateFareResponse? data, String? error})>
      calculateRentalFare({
    required int days,
    required String pickupAddress,
    required double pickupLatitude,
    required double pickupLongitude,
    String? dropAddress,
    double? dropLatitude,
    double? dropLongitude,
    required String pickupMode,
    DateTime? scheduledPickupTime,
    required String paymentMethod,
  }) async {
    final payload = <String, dynamic>{
      'days': days,
      'pickup_address': pickupAddress,
      'pickup_latitude': _roundCoord(pickupLatitude),
      'pickup_longitude': _roundCoord(pickupLongitude),
      if (dropAddress != null && dropAddress.trim().isNotEmpty)
        'drop_address': dropAddress.trim(),
      if (dropLatitude != null) 'drop_latitude': _roundCoord(dropLatitude),
      if (dropLongitude != null) 'drop_longitude': _roundCoord(dropLongitude),
      'pickup_mode': pickupMode,
      if (scheduledPickupTime != null)
        'scheduled_pickup_time': scheduledPickupTime.toIso8601String(),
      'payment_method': paymentMethod,
    };

    try {
      final response = await _dio.post(
        urlRentalCalculateFare,
        data: payload,
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          sendTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 12),
        ),
      );
      if (response.data is Map) {
        final map = Map<String, dynamic>.from(response.data as Map);
        return (
          data: RentalCalculateFareResponse.fromJson(map),
          error: null,
        );
      }
      return (
        data: null,
        error: 'Unable to calculate rental fare right now.',
      );
    } catch (e) {
      log('[RentalRepo] calculateRentalFare error: $e');
      return (
        data: null,
        error: _extractErrorMessage(
          e,
          'Unable to calculate rental fare. Please try again.',
        ),
      );
    }
  }

  /// POST {{base_url}}/rentals/bookings/
  Future<({RentalBookingModel? booking, String? message, String? error})>
      createRentalBooking({
    required int userId,
    required int days,
    required String pickupAddress,
    required double pickupLatitude,
    required double pickupLongitude,
    String? dropAddress,
    double? dropLatitude,
    double? dropLongitude,
    required String pickupMode,
    DateTime? scheduledPickupTime,
    required String paymentMethod,
  }) async {
    final payload = <String, dynamic>{
      'user': userId,
      'days': days,
      'pickup_address': pickupAddress,
      'pickup_latitude': _roundCoord(pickupLatitude),
      'pickup_longitude': _roundCoord(pickupLongitude),
      if (dropAddress != null && dropAddress.trim().isNotEmpty)
        'drop_address': dropAddress.trim(),
      if (dropLatitude != null) 'drop_latitude': _roundCoord(dropLatitude),
      if (dropLongitude != null) 'drop_longitude': _roundCoord(dropLongitude),
      'pickup_mode': pickupMode,
      if (scheduledPickupTime != null)
        'scheduled_pickup_time': scheduledPickupTime.toIso8601String(),
      'payment_method': paymentMethod,
    };

    try {
      final response = await _dio.post(
        urlRentalBookings,
        data: payload,
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          sendTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 15),
        ),
      );

      if (response.data is Map) {
        final map = Map<String, dynamic>.from(response.data as Map);
        final err = map['error'] ?? map['detail'];
        if (err != null && err.toString().trim().isNotEmpty) {
          return (
            booking: null,
            message: null,
            error: err.toString().trim(),
          );
        }

        final bookingMap = map['booking'] is Map
            ? Map<String, dynamic>.from(map['booking'] as Map)
            : (map['data'] is Map && (map['data'] as Map)['id'] != null
                ? Map<String, dynamic>.from(map['data'] as Map)
                : map);

        final booking = RentalBookingModel.fromJson(bookingMap);
        return (
          booking: booking,
          message: map['message']?.toString(),
          error: null,
        );
      }
      return (
        booking: null,
        message: null,
        error: 'Unable to confirm your rental. Please try again.',
      );
    } catch (e) {
      log('[RentalRepo] createRentalBooking error: $e');
      return (
        booking: null,
        message: null,
        error: _extractErrorMessage(
          e,
          'Unable to confirm your rental. Please try again.',
        ),
      );
    }
  }

  /// GET {{base_url}}/rentals/bookings/list/?user_id={{user_id}}
  Future<({List<RentalBookingModel> bookings, String? error})>
      fetchRentalBookingsList({required int userId}) async {
    try {
      final response = await _dio.get(
        urlRentalBookingsList,
        queryParameters: {'user_id': userId},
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
        } else if (map['rentals'] is List) {
          rawList = map['rentals'] as List;
        } else if (map['data'] is List) {
          rawList = map['data'] as List;
        } else if (map['value'] is List) {
          rawList = map['value'] as List;
        }
      }

      final bookings = rawList
          .whereType<Map>()
          .map(
            (item) => RentalBookingModel.fromJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .toList();

      bookings.sort((a, b) {
        if (a.createdAt != null && b.createdAt != null) {
          try {
            final da = DateTime.parse(a.createdAt!);
            final db = DateTime.parse(b.createdAt!);
            return db.compareTo(da);
          } catch (_) {}
        }
        return b.id.compareTo(a.id);
      });

      return (bookings: bookings, error: null);
    } catch (e) {
      log('[RentalRepo] fetchRentalBookingsList error: $e');
      return (
        bookings: <RentalBookingModel>[],
        error: _extractErrorMessage(
          e,
          'Unable to load your rental bookings. Please try again.',
        ),
      );
    }
  }

  /// GET {{base_url}}/rentals/bookings/{{booking_id}}/
  Future<({RentalBookingModel? booking, String? error})>
      fetchRentalBookingDetail({required int bookingId}) async {
    try {
      final response = await _dio.get(
        urlRentalBookingDetail(bookingId),
        options: Options(
          headers: {'Accept': 'application/json'},
          sendTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 12),
        ),
      );

      if (response.data is Map) {
        final map = Map<String, dynamic>.from(response.data as Map);
        final bookingMap = map['booking'] is Map
            ? Map<String, dynamic>.from(map['booking'] as Map)
            : (map['data'] is Map && (map['data'] as Map)['id'] != null
                ? Map<String, dynamic>.from(map['data'] as Map)
                : map);
        return (
          booking: RentalBookingModel.fromJson(bookingMap),
          error: null,
        );
      }
      return (
        booking: null,
        error: 'Unable to load booking details.',
      );
    } catch (e) {
      log('[RentalRepo] fetchRentalBookingDetail error: $e');
      return (
        booking: null,
        error: _extractErrorMessage(
          e,
          'Unable to load booking details. Please try again.',
        ),
      );
    }
  }

  /// POST {{base_url}}/rides/{{booking_id}}/cancel/
  /// Fixed body: { "reason": "Changed plans" }
  Future<RentalCancelResponse> cancelRentalBooking({
    required int bookingId,
  }) async {
    try {
      final response = await _dio.post(
        urlRentalCancel(bookingId),
        data: const {'reason': 'Changed plans'},
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          sendTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 12),
        ),
      );

      if (response.data is Map) {
        final map = Map<String, dynamic>.from(response.data as Map);
        final err = map['error'] ?? map['detail'];
        if (err != null && err.toString().trim().isNotEmpty) {
          return RentalCancelResponse.fromJson(map, success: false);
        }
        return RentalCancelResponse.fromJson(map, success: true);
      }

      return const RentalCancelResponse(
        success: true,
        message: 'Ride cancelled successfully',
        status: 'cancelled',
        statusDisplay: 'Cancelled',
        reason: 'Changed plans',
      );
    } catch (e) {
      log('[RentalRepo] cancelRentalBooking error: $e');
      if (e is DioException && e.response?.data is Map) {
        return RentalCancelResponse.fromJson(
          Map<String, dynamic>.from(e.response!.data as Map),
          success: false,
        );
      }
      return RentalCancelResponse(
        success: false,
        message: _extractErrorMessage(
          e,
          'Unable to cancel booking. Please try again.',
        ),
      );
    }
  }
}
