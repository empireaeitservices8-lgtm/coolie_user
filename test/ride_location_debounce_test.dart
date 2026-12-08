import 'dart:convert';

import 'package:cooli/features/ride/service/ride_location_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _StubAdapter(this.handler);

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);
}

void main() {
  setUp(() {
    RideLocationService.resetRateLimitForTest();
  });

  test('RideLocationService backs off after Nominatim 629 and caches searches',
      () async {
    int nominatimCalls = 0;
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      final host = options.uri.host;
      if (host.contains('nominatim.openstreetmap.org')) {
        nominatimCalls++;
        if (nominatimCalls == 1) {
          return ResponseBody.fromString('rate limited', 629);
        }
        return ResponseBody.fromString(
          jsonEncode([
            {
              'display_name': 'Kakkanad, Kochi, Kerala',
              'lat': '10.0159',
              'lon': '76.3419',
            }
          ]),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }
      return ResponseBody.fromString(
        jsonEncode({'status': 'ZERO_RESULTS', 'predictions': []}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    });

    final service = RideLocationService(dio: dio);

    // Query < 3 chars skips Nominatim completely.
    await service.searchPlaces('ka');
    expect(nominatimCalls, 0);

    // First >= 3 char query hits Nominatim, receives 629, activates cooldown.
    await service.searchPlaces('kakkanad');
    expect(nominatimCalls, 1);

    // Subsequent query during cooldown does not hammer Nominatim.
    await service.searchPlaces('kochi');
    expect(nominatimCalls, 1);
  });
}
