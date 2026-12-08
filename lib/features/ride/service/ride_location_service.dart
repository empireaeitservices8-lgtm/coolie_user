import 'dart:developer' as developer;
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:cooli/utils/urls.dart';

class LocationResult {
  final String title;
  final String subtitle;
  final double latitude;
  final double longitude;
  final String? placeId;
  final double? distanceKm;

  const LocationResult({
    required this.title,
    required this.subtitle,
    required this.latitude,
    required this.longitude,
    this.placeId,
    this.distanceKm,
  });

  String get fullAddress => subtitle.isNotEmpty ? '$title, $subtitle' : title;
}

class RideMapSelectionResult {
  final LocationResult pickup;
  final LocationResult drop;
  final bool isPickupActive;

  const RideMapSelectionResult({
    required this.pickup,
    required this.drop,
    this.isPickupActive = false,
  });

  LocationResult get selected => isPickupActive ? pickup : drop;
}

class RideLocationService {
  final Dio _dio;
  static const String apiKey = googleMapsApiKey;
  static const Duration _nominatimMinInterval = Duration(milliseconds: 1100);
  static const Duration _nominatimCooldownDuration = Duration(seconds: 45);
  static const int _maxCacheEntries = 60;

  static final Map<String, List<LocationResult>> _searchCache = {};
  static DateTime? _lastNominatimRequestAt;
  static DateTime? _nominatimCooldownUntil;
  CancelToken? _activeSearchCancelToken;

  RideLocationService({Dio? dio}) : _dio = dio ?? Dio();

  static void resetRateLimitForTest() {
    _searchCache.clear();
    _lastNominatimRequestAt = null;
    _nominatimCooldownUntil = null;
  }

  /// Curated instant prefix-search directory for major Kerala & India cities/hubs
  static const List<({String title, String subtitle, double lat, double lng})>
      _instantPlacesCatalog = [
    // Kerala (K-places and major hubs)
    (title: 'Kozhikode', subtitle: 'Kerala, India', lat: 11.2588, lng: 75.7804),
    (title: 'Kochi', subtitle: 'Ernakulam, Kerala', lat: 9.9312, lng: 76.2673),
    (title: 'Kakkanad', subtitle: 'Kochi, Kerala', lat: 10.0159, lng: 76.3419),
    (title: 'Kannur', subtitle: 'Kerala, India', lat: 11.8745, lng: 75.3704),
    (title: 'Kollam', subtitle: 'Kerala, India', lat: 8.8932, lng: 76.6141),
    (title: 'Kottayam', subtitle: 'Kerala, India', lat: 9.5916, lng: 76.5222),
    (
      title: 'Kalpetta',
      subtitle: 'Wayanad, Kerala',
      lat: 11.6103,
      lng: 76.0828
    ),
    (title: 'Kasaragod', subtitle: 'Kerala, India', lat: 12.4996, lng: 74.9869),
    (
      title: 'Kottakkal',
      subtitle: 'Malappuram, Kerala',
      lat: 11.0018,
      lng: 76.0044
    ),
    (
      title: 'Kodungallur',
      subtitle: 'Thrissur, Kerala',
      lat: 10.2270,
      lng: 76.1971
    ),
    (
      title: 'Kayamkulam',
      subtitle: 'Alappuzha, Kerala',
      lat: 9.1748,
      lng: 76.5013
    ),
    (
      title: 'Kanhangad',
      subtitle: 'Kasaragod, Kerala',
      lat: 12.3075,
      lng: 75.0916
    ),
    (
      title: 'Kunnamkulam',
      subtitle: 'Thrissur, Kerala',
      lat: 10.6487,
      lng: 76.0695
    ),
    (
      title: 'Kothamangalam',
      subtitle: 'Ernakulam, Kerala',
      lat: 10.0604,
      lng: 76.6353
    ),
    (
      title: 'Kalamassery',
      subtitle: 'Kochi, Kerala',
      lat: 10.0553,
      lng: 76.3219
    ),
    (
      title: 'Koyilandy',
      subtitle: 'Kozhikode, Kerala',
      lat: 11.4429,
      lng: 75.6976
    ),
    (
      title: 'Kondotty',
      subtitle: 'Malappuram, Kerala',
      lat: 11.1456,
      lng: 75.9647
    ),
    (
      title: 'Karunagappally',
      subtitle: 'Kollam, Kerala',
      lat: 9.0558,
      lng: 76.5356
    ),
    // Other Kerala cities & towns
    (title: 'Ernakulam', subtitle: 'Kochi, Kerala', lat: 9.9816, lng: 76.2999),
    (title: 'Edappally', subtitle: 'Kochi, Kerala', lat: 10.0261, lng: 76.3125),
    (title: 'Aluva', subtitle: 'Ernakulam, Kerala', lat: 10.1004, lng: 76.3570),
    (
      title: 'Angamaly',
      subtitle: 'Ernakulam, Kerala',
      lat: 10.1960,
      lng: 76.3860
    ),
    (title: 'Alappuzha', subtitle: 'Kerala, India', lat: 9.4981, lng: 76.3388),
    (
      title: 'Attingal',
      subtitle: 'Thiruvananthapuram, Kerala',
      lat: 8.6980,
      lng: 76.8142
    ),
    (title: 'Thrissur', subtitle: 'Kerala, India', lat: 10.5276, lng: 76.2144),
    (
      title: 'Thiruvananthapuram',
      subtitle: 'Kerala, India',
      lat: 8.5241,
      lng: 76.9366
    ),
    (
      title: 'Thalassery',
      subtitle: 'Kannur, Kerala',
      lat: 11.7491,
      lng: 75.4890
    ),
    (
      title: 'Tirur',
      subtitle: 'Malappuram, Kerala',
      lat: 10.9165,
      lng: 75.9245
    ),
    (
      title: 'Thodupuzha',
      subtitle: 'Idukki, Kerala',
      lat: 9.8959,
      lng: 76.7184
    ),
    (title: 'Palakkad', subtitle: 'Kerala, India', lat: 10.7867, lng: 76.6548),
    (
      title: 'Perinthalmanna',
      subtitle: 'Malappuram, Kerala',
      lat: 10.9760,
      lng: 76.2254
    ),
    (
      title: 'Pathanamthitta',
      subtitle: 'Kerala, India',
      lat: 9.2648,
      lng: 76.7870
    ),
    (
      title: 'Ponnani',
      subtitle: 'Malappuram, Kerala',
      lat: 10.7677,
      lng: 75.9259
    ),
    (title: 'Payyanur', subtitle: 'Kannur, Kerala', lat: 12.1009, lng: 75.2060),
    (
      title: 'Malappuram',
      subtitle: 'Kerala, India',
      lat: 11.0510,
      lng: 76.0711
    ),
    (
      title: 'Manjeri',
      subtitle: 'Malappuram, Kerala',
      lat: 11.1202,
      lng: 76.1199
    ),
    (
      title: 'Muvattupuzha',
      subtitle: 'Ernakulam, Kerala',
      lat: 9.9894,
      lng: 76.5790
    ),
    (title: 'Munnar', subtitle: 'Idukki, Kerala', lat: 10.0889, lng: 77.0595),
    (
      title: 'Mananthavady',
      subtitle: 'Wayanad, Kerala',
      lat: 11.8014,
      lng: 76.0044
    ),
    (title: 'Wayanad', subtitle: 'Kerala, India', lat: 11.6854, lng: 76.1320),
    (
      title: 'Sulthan Bathery',
      subtitle: 'Wayanad, Kerala',
      lat: 11.6629,
      lng: 76.2570
    ),
    (
      title: 'Vadakara',
      subtitle: 'Kozhikode, Kerala',
      lat: 11.6085,
      lng: 75.5917
    ),
    (
      title: 'Guruvayur',
      subtitle: 'Thrissur, Kerala',
      lat: 10.5940,
      lng: 76.0365
    ),
    (
      title: 'Chalakudy',
      subtitle: 'Thrissur, Kerala',
      lat: 10.3070,
      lng: 76.3341
    ),
    (
      title: 'Changanassery',
      subtitle: 'Kottayam, Kerala',
      lat: 9.4428,
      lng: 76.5368
    ),
    (
      title: 'Cherthala',
      subtitle: 'Alappuzha, Kerala',
      lat: 9.6838,
      lng: 76.3360
    ),
    (
      title: 'Nedumbassery',
      subtitle: 'Kochi Airport, Kerala',
      lat: 10.1520,
      lng: 76.4019
    ),
    (
      title: 'Nilambur',
      subtitle: 'Malappuram, Kerala',
      lat: 11.2794,
      lng: 76.2258
    ),
    (
      title: 'Ottapalam',
      subtitle: 'Palakkad, Kerala',
      lat: 10.7720,
      lng: 76.3770
    ),
    (title: 'Idukki', subtitle: 'Kerala, India', lat: 9.9189, lng: 77.1025),
    (
      title: 'Varkala',
      subtitle: 'Thiruvananthapuram, Kerala',
      lat: 8.7379,
      lng: 76.7163
    ),
    (
      title: 'Calicut',
      subtitle: 'Kozhikode, Kerala',
      lat: 11.2588,
      lng: 75.7804
    ),
    (
      title: 'Trivandrum',
      subtitle: 'Thiruvananthapuram, Kerala',
      lat: 8.5241,
      lng: 76.9366
    ),
    // Major South & All-India hubs
    (
      title: 'Bengaluru',
      subtitle: 'Karnataka, India',
      lat: 12.9716,
      lng: 77.5946
    ),
    (title: 'Mysuru', subtitle: 'Karnataka, India', lat: 12.2958, lng: 76.6394),
    (
      title: 'Mangaluru',
      subtitle: 'Karnataka, India',
      lat: 12.9141,
      lng: 74.8560
    ),
    (
      title: 'Hubballi',
      subtitle: 'Karnataka, India',
      lat: 15.3647,
      lng: 75.1240
    ),
    (
      title: 'Chennai',
      subtitle: 'Tamil Nadu, India',
      lat: 13.0827,
      lng: 80.2707
    ),
    (
      title: 'Coimbatore',
      subtitle: 'Tamil Nadu, India',
      lat: 11.0168,
      lng: 76.9558
    ),
    (
      title: 'Madurai',
      subtitle: 'Tamil Nadu, India',
      lat: 9.9252,
      lng: 78.1198
    ),
    (title: 'Salem', subtitle: 'Tamil Nadu, India', lat: 11.6643, lng: 78.1460),
    (
      title: 'Tiruchirappalli',
      subtitle: 'Tamil Nadu, India',
      lat: 10.7905,
      lng: 78.7047
    ),
    (title: 'Erode', subtitle: 'Tamil Nadu, India', lat: 11.3410, lng: 77.7172),
    (
      title: 'Tiruppur',
      subtitle: 'Tamil Nadu, India',
      lat: 11.1085,
      lng: 77.3411
    ),
    (title: 'Hosur', subtitle: 'Tamil Nadu, India', lat: 12.7409, lng: 77.8253),
    (
      title: 'Nagercoil',
      subtitle: 'Tamil Nadu, India',
      lat: 8.1833,
      lng: 77.4119
    ),
    (
      title: 'Kanyakumari',
      subtitle: 'Tamil Nadu, India',
      lat: 8.0883,
      lng: 77.5385
    ),
    (
      title: 'Hyderabad',
      subtitle: 'Telangana, India',
      lat: 17.3850,
      lng: 78.4867
    ),
    (
      title: 'Visakhapatnam',
      subtitle: 'Andhra Pradesh, India',
      lat: 17.6868,
      lng: 83.2185
    ),
    (
      title: 'Vijayawada',
      subtitle: 'Andhra Pradesh, India',
      lat: 16.5062,
      lng: 80.6480
    ),
    (
      title: 'Mumbai',
      subtitle: 'Maharashtra, India',
      lat: 19.0760,
      lng: 72.8777
    ),
    (title: 'Pune', subtitle: 'Maharashtra, India', lat: 18.5204, lng: 73.8567),
    (
      title: 'Nagpur',
      subtitle: 'Maharashtra, India',
      lat: 21.1458,
      lng: 79.0882
    ),
    (
      title: 'Ahmedabad',
      subtitle: 'Gujarat, India',
      lat: 23.0225,
      lng: 72.5714
    ),
    (title: 'Surat', subtitle: 'Gujarat, India', lat: 21.1702, lng: 72.8311),
    (title: 'New Delhi', subtitle: 'Delhi, India', lat: 28.6139, lng: 77.2090),
    (
      title: 'Kolkata',
      subtitle: 'West Bengal, India',
      lat: 22.5726,
      lng: 88.3639
    ),
    (title: 'Jaipur', subtitle: 'Rajasthan, India', lat: 26.9124, lng: 75.7873),
    (title: 'Goa', subtitle: 'Panaji, Goa, India', lat: 15.4909, lng: 73.8278),
  ];

  /// Instant synchronous letter-by-letter prefix/substring search (0ms latency)
  List<LocationResult> quickLocalSearch(
    String query, {
    double? originLat,
    double? originLng,
  }) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];

    final List<({LocationResult item, int rank})> matches = [];
    for (final p in _instantPlacesCatalog) {
      final t = p.title.toLowerCase();
      final s = p.subtitle.toLowerCase();
      int? rank;
      if (t.startsWith(q)) {
        rank = 0;
      } else if (t.split(RegExp(r'[\s,-]+')).any((w) => w.startsWith(q))) {
        rank = 1;
      } else if (t.contains(q)) {
        rank = 2;
      } else if (s.startsWith(q) || s.contains(q)) {
        rank = 3;
      }
      if (rank != null) {
        final distKm = (originLat != null && originLng != null)
            ? calculateDistanceKm(originLat, originLng, p.lat, p.lng)
            : null;
        matches.add((
          rank: rank,
          item: LocationResult(
            title: p.title,
            subtitle: p.subtitle,
            latitude: p.lat,
            longitude: p.lng,
            distanceKm: distKm,
          ),
        ));
      }
    }

    matches.sort((a, b) {
      final r = a.rank.compareTo(b.rank);
      if (r != 0) return r;
      return a.item.title.compareTo(b.item.title);
    });

    return matches.map((m) => m.item).toList();
  }

  /// Places Search Autocomplete with optional origin distance, city filter, and extended results
  Future<List<LocationResult>> searchPlaces(
    String query, {
    double? originLat,
    double? originLng,
    String? cityFilter,
    bool includeMore = false,
    String? types,
  }) async {
    final rawQuery = query.trim();
    if (rawQuery.isEmpty) return const [];

    final effectiveQuery = (cityFilter != null &&
            cityFilter.trim().isNotEmpty &&
            !rawQuery.toLowerCase().contains(cityFilter.trim().toLowerCase()))
        ? '$rawQuery, ${cityFilter.trim()}'
        : rawQuery;

    final cacheKey =
        '${effectiveQuery.toLowerCase()}|${cityFilter?.toLowerCase() ?? ''}|$includeMore|${types ?? ''}';
    final cached = _searchCache[cacheKey];
    if (cached != null) {
      return cached;
    }

    _activeSearchCancelToken?.cancel('Superseded by newer search query');
    final cancelToken = CancelToken();
    _activeSearchCancelToken = cancelToken;

    final List<LocationResult> collected = [];
    final Set<String> seenKeys = {};

    void addUnique(LocationResult item) {
      final key =
          '${item.title.toLowerCase().trim()}|${item.subtitle.toLowerCase().trim()}';
      if (item.title.trim().isNotEmpty && !seenKeys.contains(key)) {
        seenKeys.add(key);
        collected.add(item);
      }
    }

    List<LocationResult> cacheAndReturn(List<LocationResult> results) {
      if (results.isNotEmpty) {
        if (_searchCache.length >= _maxCacheEntries) {
          _searchCache.remove(_searchCache.keys.first);
        }
        _searchCache[cacheKey] = results;
      }
      return results;
    }

    // 1. Google Places Autocomplete API
    try {
      final originParam = (originLat != null && originLng != null)
          ? '&origin=$originLat,$originLng'
          : '';
      final typesParam =
          (types != null && types.isNotEmpty) ? '&types=$types' : '';
      final legacyUrl =
          'https://maps.googleapis.com/maps/api/place/autocomplete/json?input=${Uri.encodeComponent(effectiveQuery)}&components=country:in$originParam$typesParam&key=$apiKey';
      final res = await _dio.get(
        legacyUrl,
        cancelToken: cancelToken,
        options: Options(
          sendTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
        ),
      );
      if (res.statusCode == 200 &&
          res.data is Map &&
          res.data['status'] == 'OK') {
        final predictions = res.data['predictions'] as List?;
        if (predictions != null && predictions.isNotEmpty) {
          for (final item in predictions) {
            final mainText =
                item['structured_formatting']?['main_text']?.toString() ??
                    item['description']?.toString() ??
                    rawQuery;
            final secondaryText =
                item['structured_formatting']?['secondary_text']?.toString() ??
                    '';
            final distMeters = item['distance_meters'] is num
                ? (item['distance_meters'] as num).toDouble()
                : null;
            addUnique(
              LocationResult(
                title: mainText,
                subtitle: secondaryText,
                latitude: 0.0,
                longitude: 0.0,
                placeId: item['place_id']?.toString(),
                distanceKm: distMeters != null ? distMeters / 1000.0 : null,
              ),
            );
          }
          if (!includeMore && collected.isNotEmpty) {
            return cacheAndReturn(collected);
          }
        }
      }
    } catch (_) {}

    if (cancelToken.isCancelled) return const [];

    // 2. Google Places API (New) fallback (or extended search)
    if (collected.isEmpty || includeMore) {
      try {
        final newPlacesUrl =
            'https://places.googleapis.com/v1/places:autocomplete';
        final body = <String, dynamic>{
          'input': effectiveQuery,
          if (originLat != null && originLng != null)
            'origin': {'latitude': originLat, 'longitude': originLng},
          if (types == '(cities)')
            'includedPrimaryTypes': ['locality', 'administrative_area_level_3'],
        };
        final response = await _dio.post(
          newPlacesUrl,
          data: body,
          cancelToken: cancelToken,
          options: Options(
            headers: {
              'Content-Type': 'application/json',
              'X-Goog-Api-Key': apiKey,
            },
            sendTimeout: const Duration(seconds: 4),
            receiveTimeout: const Duration(seconds: 4),
          ),
        );
        if (response.statusCode == 200 && response.data is Map) {
          final suggestions = response.data['suggestions'] as List?;
          if (suggestions != null && suggestions.isNotEmpty) {
            for (final s in suggestions) {
              final p = s['placePrediction'];
              final mainText =
                  p?['structuredFormat']?['mainText']?['text']?.toString() ??
                      rawQuery;
              final secondaryText = p?['structuredFormat']?['secondaryText']
                          ?['text']
                      ?.toString() ??
                  '';
              final distMeters = p?['distanceMeters'] is num
                  ? (p['distanceMeters'] as num).toDouble()
                  : null;
              addUnique(
                LocationResult(
                  title: mainText,
                  subtitle: secondaryText,
                  latitude: 0.0,
                  longitude: 0.0,
                  placeId: p?['placeId']?.toString(),
                  distanceKm: distMeters != null ? distMeters / 1000.0 : null,
                ),
              );
            }
            if (!includeMore && collected.isNotEmpty) {
              return cacheAndReturn(collected);
            }
          }
        }
      } catch (_) {}
    }

    if (cancelToken.isCancelled) return const [];

    // 3. Google Places Text Search (when includeMore is requested)
    if (includeMore && types != '(cities)') {
      try {
        final locationBias = (originLat != null && originLng != null)
            ? '&location=$originLat,$originLng&radius=50000'
            : '';
        final textSearchUrl =
            'https://maps.googleapis.com/maps/api/place/textsearch/json?query=${Uri.encodeComponent(effectiveQuery)}$locationBias&key=$apiKey';
        final res = await _dio.get(
          textSearchUrl,
          cancelToken: cancelToken,
          options: Options(
            sendTimeout: const Duration(seconds: 5),
            receiveTimeout: const Duration(seconds: 5),
          ),
        );
        if (res.statusCode == 200 &&
            res.data is Map &&
            res.data['status'] == 'OK') {
          final results = res.data['results'] as List?;
          if (results != null) {
            for (final item in results) {
              final name = item['name']?.toString() ?? '';
              final addr = item['formatted_address']?.toString() ?? '';
              final loc = item['geometry']?['location'];
              final lat = double.tryParse(loc?['lat']?.toString() ?? '') ?? 0.0;
              final lng = double.tryParse(loc?['lng']?.toString() ?? '') ?? 0.0;
              final distKm = (originLat != null &&
                      originLng != null &&
                      lat != 0.0 &&
                      lng != 0.0)
                  ? calculateDistanceKm(originLat, originLng, lat, lng)
                  : null;
              addUnique(
                LocationResult(
                  title: name.isNotEmpty ? name : addr,
                  subtitle: addr,
                  latitude: lat,
                  longitude: lng,
                  placeId: item['place_id']?.toString(),
                  distanceKm: distKm,
                ),
              );
            }
          }
        }
      } catch (_) {}
    }

    // 3.5. Photon (Komoot) OpenStreetMap Prefix Autocomplete — fast letter-by-letter suggestions
    if (collected.length < 8) {
      try {
        final latLngBias = (originLat != null && originLng != null)
            ? '&lat=$originLat&lon=$originLng'
            : '&lat=10.8505&lon=76.2711';
        final photonUrl =
            'https://photon.komoot.io/api/?q=${Uri.encodeComponent(effectiveQuery)}&limit=10&lang=en$latLngBias';
        final res = await _dio.get(
          photonUrl,
          options: Options(
            headers: {'User-Agent': 'CooliUserApp/1.0 (contact@cooli.com)'},
            sendTimeout: const Duration(seconds: 4),
            receiveTimeout: const Duration(seconds: 4),
          ),
        );
        if (res.statusCode == 200 && res.data is Map) {
          final features = res.data['features'] as List?;
          if (features != null) {
            for (final f in features) {
              if (f is! Map) continue;
              final props = f['properties'] as Map?;
              final geom = f['geometry'] as Map?;
              final coords = geom?['coordinates'] as List?;
              if (props == null || coords == null || coords.length < 2) {
                continue;
              }
              final countryCode =
                  props['countrycode']?.toString().toUpperCase();
              if (countryCode != null &&
                  countryCode.isNotEmpty &&
                  countryCode != 'IN') {
                continue;
              }
              final lng = (coords[0] as num).toDouble();
              final lat = (coords[1] as num).toDouble();
              final name = props['name']?.toString().trim() ?? '';
              if (name.isEmpty) continue;
              final subParts = <String>[
                if (props['district'] != null &&
                    props['district'].toString().trim() != name)
                  props['district'].toString().trim(),
                if (props['city'] != null &&
                    props['city'].toString().trim() != name)
                  props['city'].toString().trim(),
                if (props['state'] != null &&
                    props['state'].toString().trim() != name)
                  props['state'].toString().trim(),
                if (props['country'] != null)
                  props['country'].toString().trim(),
              ].toSet().toList();
              final distKm = (originLat != null && originLng != null)
                  ? calculateDistanceKm(originLat, originLng, lat, lng)
                  : null;
              addUnique(
                LocationResult(
                  title: name,
                  subtitle: subParts.join(', '),
                  latitude: lat,
                  longitude: lng,
                  distanceKm: distKm,
                ),
              );
            }
          }
        }
      } catch (e) {
        developer.log('[RideLocationService] photon search error: $e',
            name: 'RideLocationService');
      }
    }

    // 4. OpenStreetMap Nominatim Search fallback / extended results
    final now = DateTime.now();
    final isNominatimCoolingDown = _nominatimCooldownUntil != null &&
        now.isBefore(_nominatimCooldownUntil!);
    final isTooSoonForNominatim = _lastNominatimRequestAt != null &&
        now.difference(_lastNominatimRequestAt!) < _nominatimMinInterval;

    if ((collected.isEmpty || includeMore) &&
        rawQuery.length >= 3 &&
        !isNominatimCoolingDown &&
        !isTooSoonForNominatim) {
      _lastNominatimRequestAt = now;
      try {
        final limit = includeMore ? 12 : 6;
        final osmUrl =
            'https://nominatim.openstreetmap.org/search?format=json&q=${Uri.encodeComponent(effectiveQuery)}&addressdetails=1&countrycodes=in&limit=$limit';
        final res = await _dio.get(
          osmUrl,
          cancelToken: cancelToken,
          options: Options(
            headers: {'User-Agent': 'CooliUserApp/1.0 (contact@cooli.com)'},
            sendTimeout: const Duration(seconds: 5),
            receiveTimeout: const Duration(seconds: 5),
          ),
        );
        if (res.statusCode == 200 && res.data is List) {
          for (final item in (res.data as List)) {
            if (item is! Map) continue;
            final displayName = item['display_name']?.toString() ?? '';
            final explicitName = item['name']?.toString() ?? '';
            final parts = displayName
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList();
            final title = explicitName.isNotEmpty
                ? explicitName
                : (parts.isNotEmpty ? parts.first : rawQuery);
            final subtitle = parts.length > 1
                ? parts
                    .where((p) => p.toLowerCase() != title.toLowerCase())
                    .take(4)
                    .join(', ')
                : displayName;
            final lat = double.tryParse(item['lat']?.toString() ?? '') ?? 0.0;
            final lng = double.tryParse(item['lon']?.toString() ?? '') ?? 0.0;
            final distKm = (originLat != null &&
                    originLng != null &&
                    lat != 0.0 &&
                    lng != 0.0)
                ? calculateDistanceKm(originLat, originLng, lat, lng)
                : null;
            addUnique(
              LocationResult(
                title: title,
                subtitle: subtitle,
                latitude: lat,
                longitude: lng,
                distanceKm: distKm,
              ),
            );
          }
        }
      } on DioException catch (e) {
        if (!CancelToken.isCancel(e)) {
          final status = e.response?.statusCode;
          if (status == 429 || status == 629) {
            _nominatimCooldownUntil =
                DateTime.now().add(_nominatimCooldownDuration);
          }
          developer.log('[RideLocationService] nominatim search error: $e',
              name: 'RideLocationService');
        }
      } catch (e) {
        developer.log('[RideLocationService] nominatim search error: $e',
            name: 'RideLocationService');
      }
    }

    // Merge instant local prefix matches so 1-2 letter queries always return rich results
    for (final local in quickLocalSearch(
      rawQuery,
      originLat: originLat,
      originLng: originLng,
    )) {
      addUnique(local);
    }

    // Sort so prefix matches for typed letters appear at the top
    final qLower = rawQuery.toLowerCase();
    collected.sort((a, b) {
      int score(LocationResult r) {
        final t = r.title.toLowerCase();
        if (t.startsWith(qLower)) return 0;
        if (t.split(RegExp(r'[\s,-]+')).any((w) => w.startsWith(qLower))) {
          return 1;
        }
        if (t.contains(qLower)) return 2;
        return 3;
      }

      return score(a).compareTo(score(b));
    });

    return cacheAndReturn(collected);
  }

  /// Searches cities dynamically for "Search in a Different City"
  Future<List<LocationResult>> searchCities(String query) {
    return searchPlaces(query, types: '(cities)');
  }

  /// Resolves coordinates for a place using Google Place Details or Google Geocoding
  Future<LatLng?> getPlaceCoordinates({String? placeId, String? query}) async {
    if (placeId != null && placeId.isNotEmpty) {
      try {
        final url =
            'https://maps.googleapis.com/maps/api/place/details/json?place_id=$placeId&fields=geometry&key=$apiKey';
        final res = await _dio.get(
          url,
          options: Options(
            sendTimeout: const Duration(seconds: 4),
            receiveTimeout: const Duration(seconds: 4),
          ),
        );
        if (res.statusCode == 200 &&
            res.data is Map &&
            res.data['status'] == 'OK') {
          final loc = res.data['result']?['geometry']?['location'];
          if (loc != null) {
            final lat = double.tryParse(loc['lat']?.toString() ?? '');
            final lng = double.tryParse(loc['lng']?.toString() ?? '');
            if (lat != null && lng != null) {
              return LatLng(lat, lng);
            }
          }
        }
      } catch (_) {}
    }

    if (query != null && query.isNotEmpty) {
      try {
        final url =
            'https://maps.googleapis.com/maps/api/geocode/json?address=${Uri.encodeComponent(query)}&key=$apiKey';
        final res = await _dio.get(
          url,
          options: Options(
            sendTimeout: const Duration(seconds: 4),
            receiveTimeout: const Duration(seconds: 4),
          ),
        );
        if (res.statusCode == 200 &&
            res.data is Map &&
            res.data['status'] == 'OK') {
          final results = res.data['results'] as List?;
          if (results != null && results.isNotEmpty) {
            final loc = results[0]['geometry']?['location'];
            if (loc != null) {
              final lat = double.tryParse(loc['lat']?.toString() ?? '');
              final lng = double.tryParse(loc['lng']?.toString() ?? '');
              if (lat != null && lng != null) {
                return LatLng(lat, lng);
              }
            }
          }
        }
      } catch (_) {}
    }

    return null;
  }

  /// Regional human-readable fallback when offline - NEVER shows raw coordinates
  static ({String title, String subtitle}) _getRegionFallback(
      double lat, double lng) {
    if (lat >= 9.98 && lat <= 10.06 && lng >= 76.33 && lng <= 76.42) {
      return (title: 'Kakkanad', subtitle: 'Keralam');
    }
    if (lat >= 9.85 && lat <= 10.15 && lng >= 76.15 && lng <= 76.45) {
      return (title: 'Kochi Area', subtitle: 'Ernakulam, Kerala');
    }
    if (lat >= 8.40 && lat <= 8.65 && lng >= 76.80 && lng <= 77.05) {
      return (title: 'Thiruvananthapuram', subtitle: 'Kerala');
    }
    if (lat >= 11.15 && lat <= 11.35 && lng >= 75.70 && lng <= 75.90) {
      return (title: 'Kozhikode', subtitle: 'Kerala');
    }
    if (lat >= 10.45 && lat <= 10.60 && lng >= 76.15 && lng <= 76.30) {
      return (title: 'Thrissur', subtitle: 'Kerala');
    }
    if (lat >= 11.70 && lat <= 12.10 && lng >= 75.25 && lng <= 75.80) {
      return (title: 'Kannur', subtitle: 'Kerala');
    }
    if (lat >= 12.80 && lat <= 13.15 && lng >= 77.45 && lng <= 77.75) {
      return (title: 'Bengaluru City', subtitle: 'Karnataka');
    }
    if (lat >= 12.90 && lat <= 13.20 && lng >= 80.10 && lng <= 80.35) {
      return (title: 'Chennai City', subtitle: 'Tamil Nadu');
    }
    if (lat >= 18.90 && lat <= 19.30 && lng >= 72.75 && lng <= 73.05) {
      return (title: 'Mumbai City', subtitle: 'Maharashtra');
    }
    if (lat >= 28.40 && lat <= 28.90 && lng >= 76.90 && lng <= 77.40) {
      return (title: 'New Delhi Region', subtitle: 'Delhi NCR');
    }
    // Kerala wide fallback
    if (lat >= 8.15 && lat <= 12.85 && lng >= 74.85 && lng <= 77.50) {
      return (title: 'Kerala', subtitle: 'India');
    }
    // India wide fallback
    if (lat >= 6.0 && lat <= 37.0 && lng >= 68.0 && lng <= 97.5) {
      return (title: 'Location in India', subtitle: 'India');
    }
    return (title: 'Current Spot', subtitle: 'Map Location');
  }

  /// Multi-tier Reverse Geocoder: Native Device Placemark -> Google Maps API -> OpenStreetMap Nominatim
  Future<LocationResult?> reverseGeocode(double lat, double lng) async {
    // 1. Tier 1: Device Native Geocoder (Uses Android/iOS native system geocoding without requiring API keys)
    try {
      final placemarks = await Geocoding().placemarkFromCoordinates(lat, lng);
      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        final name = p.name?.trim() ?? '';
        final street = (p.street?.trim().isNotEmpty == true)
            ? p.street!.trim()
            : [p.subThoroughfare?.trim(), p.thoroughfare?.trim()]
                .where((s) => s != null && s.isNotEmpty)
                .join(' ');
        final subLocality = p.subLocality?.trim() ?? '';
        final locality = p.locality?.trim() ?? '';
        final subAdmin = p.subAdministrativeArea?.trim() ?? '';
        final admin = p.administrativeArea?.trim() ?? '';
        final postal = p.postalCode?.trim() ?? '';

        String title = '';
        if (name.isNotEmpty &&
            !name.contains('+') &&
            !name.toLowerCase().contains('unnamed')) {
          if (RegExp(r'^\d+$').hasMatch(name) &&
              street.isNotEmpty &&
              !street.toLowerCase().contains('unnamed')) {
            title = '$name, $street';
          } else {
            title = name;
          }
        } else if (street.isNotEmpty &&
            !street.toLowerCase().contains('unnamed')) {
          title = street;
        } else if (subLocality.isNotEmpty) {
          title = subLocality;
        } else if (locality.isNotEmpty) {
          title = locality;
        } else if (subAdmin.isNotEmpty) {
          title = subAdmin;
        } else if (admin.isNotEmpty) {
          title = admin;
        }

        final subParts = <String>[];
        if (street.isNotEmpty &&
            street != title &&
            !street.toLowerCase().contains('unnamed') &&
            !title.contains(street)) {
          subParts.add(street);
        }
        if (subLocality.isNotEmpty &&
            subLocality != title &&
            !subParts.contains(subLocality) &&
            !title.contains(subLocality)) {
          subParts.add(subLocality);
        }
        if (locality.isNotEmpty &&
            locality != title &&
            !subParts.contains(locality) &&
            !title.contains(locality)) {
          subParts.add(locality);
        }
        if (subAdmin.isNotEmpty &&
            subAdmin != title &&
            subAdmin != locality &&
            !subParts.contains(subAdmin) &&
            !title.contains(subAdmin)) {
          subParts.add(subAdmin);
        }
        if (admin.isNotEmpty &&
            admin != title &&
            !subParts.contains(admin) &&
            !title.contains(admin)) {
          subParts.add(admin);
        }
        if (postal.isNotEmpty &&
            !title.contains(postal) &&
            !subParts.contains(postal)) {
          subParts.add(postal);
        }

        if (locality.isEmpty && subAdmin.isEmpty && admin.isEmpty) {
          final fallback = _getRegionFallback(lat, lng);
          if (RegExp(r'^[0-9A-Za-z/\-]{1,4}$').hasMatch(title)) {
            title = fallback.title;
          }
          if (!subParts.contains(fallback.title) && title != fallback.title) {
            subParts.insert(0, fallback.title);
          }
          if (!subParts.contains(fallback.subtitle)) {
            subParts.insert(
              subParts.isNotEmpty ? subParts.length - 1 : 0,
              fallback.subtitle,
            );
          }
        }

        if (title.isNotEmpty) {
          final subtitle = subParts.join(', ');
          return LocationResult(
            title: title,
            subtitle: subtitle.isNotEmpty
                ? subtitle
                : (locality.isNotEmpty ? locality : 'Selected Address'),
            latitude: lat,
            longitude: lng,
          );
        }
      }
    } catch (e) {
      developer.log('[RideLocationService] native geocoding error: $e',
          name: 'RideLocationService');
    }

    // 2. Tier 2: Google Maps Geocoding REST API
    try {
      final url =
          'https://maps.googleapis.com/maps/api/geocode/json?latlng=$lat,$lng&key=$apiKey';
      final res = await _dio.get(
        url,
        options: Options(
          sendTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
        ),
      );
      if (res.statusCode == 200 &&
          res.data is Map &&
          res.data['status'] == 'OK') {
        final results = res.data['results'] as List?;
        if (results != null && results.isNotEmpty) {
          final first = results[0];
          final formatted = first['formatted_address']?.toString() ?? '';

          if (formatted.isNotEmpty &&
              !formatted.toLowerCase().contains('plus code')) {
            String cleanFormatted = formatted;
            if (RegExp(r'^[A-Z0-9]{4,8}\+[A-Z0-9]{2,4}[,\s]+')
                .hasMatch(cleanFormatted)) {
              cleanFormatted = cleanFormatted.replaceFirst(
                  RegExp(r'^[A-Z0-9]{4,8}\+[A-Z0-9]{2,4}[,\s]+'), '');
            }
            final parts = cleanFormatted.split(',');
            final main = parts.isNotEmpty ? parts[0].trim() : cleanFormatted;
            final sub = parts.length > 1
                ? parts.sublist(1).map((e) => e.trim()).join(', ')
                : '';
            return LocationResult(
              title: main,
              subtitle: sub,
              latitude: lat,
              longitude: lng,
            );
          }
        }
      }
    } catch (e) {
      developer.log('[RideLocationService] google geocoding error: $e',
          name: 'RideLocationService');
    }

    // 3. Tier 3: OpenStreetMap Nominatim Reverse Geocoding (Guaranteed address resolution worldwide)
    final reverseNow = DateTime.now();
    final isReverseCoolingDown = _nominatimCooldownUntil != null &&
        reverseNow.isBefore(_nominatimCooldownUntil!);
    final isTooSoonForReverse = _lastNominatimRequestAt != null &&
        reverseNow.difference(_lastNominatimRequestAt!) < _nominatimMinInterval;

    if (!isReverseCoolingDown && !isTooSoonForReverse) {
      _lastNominatimRequestAt = reverseNow;
      try {
        final osmUrl =
            'https://nominatim.openstreetmap.org/reverse?format=json&lat=$lat&lon=$lng&zoom=18&addressdetails=1';
        final res = await _dio.get(
          osmUrl,
          options: Options(
            headers: {'User-Agent': 'CooliUserApp/1.0 (contact@cooli.com)'},
            sendTimeout: const Duration(seconds: 4),
            receiveTimeout: const Duration(seconds: 4),
          ),
        );
        if (res.statusCode == 200 && res.data is Map) {
          final data = res.data as Map;
          final address = data['address'] as Map?;
          if (data['display_name'] != null) {
            final raw = data['display_name'].toString();
            final parts = raw.split(',');
            final main = parts.isNotEmpty ? parts[0].trim() : raw;
            final sub = parts.length > 1
                ? parts
                    .sublist(1)
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .join(', ')
                : '';
            return LocationResult(
              title: main,
              subtitle: sub,
              latitude: lat,
              longitude: lng,
            );
          } else if (address != null) {
            final road = address['road']?.toString() ??
                address['pedestrian']?.toString();
            final suburb = address['suburb']?.toString() ??
                address['neighbourhood']?.toString();
            final city = address['city']?.toString() ??
                address['town']?.toString() ??
                address['village']?.toString();
            final state = address['state']?.toString();
            final postcode = address['postcode']?.toString();
            final name = data['name']?.toString();

            final main = name?.isNotEmpty == true
                ? name!
                : (road?.isNotEmpty == true
                    ? road!
                    : (suburb?.isNotEmpty == true
                        ? suburb!
                        : (city ?? 'Selected Spot')));

            final subList = <String>[];
            if (road != null && road != main) subList.add(road);
            if (suburb != null && suburb != main) subList.add(suburb);
            if (city != null && city != main) subList.add(city);
            if (state != null) subList.add(state);
            if (postcode != null) subList.add(postcode);

            return LocationResult(
              title: main,
              subtitle: subList.join(', '),
              latitude: lat,
              longitude: lng,
            );
          }
        }
      } on DioException catch (e) {
        final status = e.response?.statusCode;
        if (status == 429 || status == 629) {
          _nominatimCooldownUntil =
              DateTime.now().add(_nominatimCooldownDuration);
        }
        developer.log('[RideLocationService] osm nominatim error: $e',
            name: 'RideLocationService');
      } catch (e) {
        developer.log('[RideLocationService] osm nominatim error: $e',
            name: 'RideLocationService');
      }
    }

    // 4. Tier 4: Regional Geographic Fallback (Human-readable, NEVER coordinates)
    final fallback = _getRegionFallback(lat, lng);
    return LocationResult(
      title: fallback.title,
      subtitle: fallback.subtitle,
      latitude: lat,
      longitude: lng,
    );
  }

  /// Distance calculation using haversine formula
  static double calculateDistanceKm(
      double lat1, double lon1, double lat2, double lon2) {
    const p = 0.017453292519943295; // pi / 180
    final a = 0.5 -
        cos((lat2 - lat1) * p) / 2 +
        cos(lat1 * p) * cos(lat2 * p) * (1 - cos((lon2 - lon1) * p)) / 2;
    return 12742 * asin(sqrt(max(0.0, a))); // 2 * R, R = 6371 km
  }

  /// Calculates human-readable distance and estimated duration
  static String calculateRideEstimate({
    required double lat1,
    required double lon1,
    required double lat2,
    required double lon2,
  }) {
    final dist = calculateDistanceKm(lat1, lon1, lat2, lon2);
    final timeMin = max(5, (dist / 25 * 60).round() + 4);
    return '${dist.toStringAsFixed(1)} km • $timeMin mins';
  }

  /// Retrieves user's live physical device GPS location with high accuracy
  Future<LocationResult?> getCurrentClientLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {}

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        Position? position;

        try {
          position = await Geolocator.getLastKnownPosition();
        } catch (_) {}

        if (position == null) {
          try {
            position = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
                timeLimit: Duration(seconds: 4),
              ),
            );
          } catch (_) {
            try {
              position = await Geolocator.getCurrentPosition(
                locationSettings: const LocationSettings(
                  accuracy: LocationAccuracy.medium,
                  timeLimit: Duration(seconds: 3),
                ),
              );
            } catch (_) {}
          }
        }

        if (position != null) {
          final geocoded =
              await reverseGeocode(position.latitude, position.longitude);
          if (geocoded != null && geocoded.title.isNotEmpty) {
            return LocationResult(
              title: geocoded.title,
              subtitle: geocoded.subtitle.isNotEmpty
                  ? geocoded.subtitle
                  : 'Current Device Spot',
              latitude: position.latitude,
              longitude: position.longitude,
            );
          }
          final fallback =
              _getRegionFallback(position.latitude, position.longitude);
          return LocationResult(
            title: fallback.title,
            subtitle: fallback.subtitle,
            latitude: position.latitude,
            longitude: position.longitude,
          );
        }
      }
    } catch (_) {}

    return null;
  }

  /// Decodes Google Directions encoded polyline into road LatLng coordinates
  static List<LatLng> decodePolyline(String encoded) {
    final List<LatLng> poly = [];
    int index = 0;
    final int len = encoded.length;
    int lat = 0;
    int lng = 0;

    while (index < len) {
      int b;
      int shift = 0;
      int result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      final int dlat = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
      lat += dlat;

      shift = 0;
      result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      final int dlng = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
      lng += dlng;

      poly.add(LatLng(lat / 1E5, lng / 1E5));
    }
    return poly;
  }

  /// Fetches comprehensive road travel navigation details (coordinates, road distance, duration)
  /// Uses OSRM Driving Road Routing engine (Tier 1) and Google Directions API (Tier 2).
  Future<RideRouteDetails?> getRouteDetails(LatLng start, LatLng end) async {
    // 1. Tier 1: OpenStreetMap / OSRM Driving Road Routing (returns authentic street coordinates)
    try {
      final osrmUrl =
          'https://router.project-osrm.org/route/v1/driving/${start.longitude},${start.latitude};${end.longitude},${end.latitude}?overview=full&geometries=geojson';
      final res = await _dio.get(
        osrmUrl,
        options: Options(
          headers: {'User-Agent': 'CooliUserApp/1.0 (contact@cooli.com)'},
          sendTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
        ),
      );
      if (res.statusCode == 200 &&
          res.data is Map &&
          res.data['code'] == 'Ok') {
        final routes = res.data['routes'] as List?;
        if (routes != null && routes.isNotEmpty) {
          final route = routes[0] as Map;
          final geometry = route['geometry'] as Map?;
          final rawCoords = geometry?['coordinates'] as List?;
          if (rawCoords != null && rawCoords.length >= 2) {
            final points = rawCoords.map<LatLng>((c) {
              final list = c as List;
              return LatLng(
                  (list[1] as num).toDouble(), (list[0] as num).toDouble());
            }).toList();

            final distMeters = (route['distance'] as num?)?.toDouble() ?? 0.0;
            final durSeconds = (route['duration'] as num?)?.toDouble() ?? 0.0;
            final distKm = distMeters > 0
                ? (distMeters / 1000.0)
                : calculateDistanceKm(start.latitude, start.longitude,
                    end.latitude, end.longitude);
            final durMin = durSeconds > 0
                ? max(1, (durSeconds / 60.0).round())
                : max(5, (distKm / 25 * 60).round() + 4);

            return RideRouteDetails(
              coordinates: points,
              distanceKm: distKm,
              durationMinutes: durMin,
            );
          }
        }
      }
    } catch (e) {
      developer.log('[RideLocationService] OSRM route error: $e',
          name: 'RideLocationService');
    }

    // 2. Tier 2: Google Directions API
    try {
      final googleUrl =
          'https://maps.googleapis.com/maps/api/directions/json?origin=${start.latitude},${start.longitude}&destination=${end.latitude},${end.longitude}&mode=driving&key=$apiKey';
      final res = await _dio.get(
        googleUrl,
        options: Options(
          sendTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
        ),
      );
      if (res.statusCode == 200 &&
          res.data is Map &&
          res.data['status'] == 'OK') {
        final routes = res.data['routes'] as List?;
        if (routes != null && routes.isNotEmpty) {
          final route = routes[0] as Map;
          final overview = route['overview_polyline']?['points']?.toString();
          if (overview != null && overview.isNotEmpty) {
            final decoded = decodePolyline(overview);
            if (decoded.length >= 2) {
              final legs = route['legs'] as List?;
              double distKm = calculateDistanceKm(
                  start.latitude, start.longitude, end.latitude, end.longitude);
              int durMin = max(5, (distKm / 25 * 60).round() + 4);
              if (legs != null && legs.isNotEmpty) {
                final leg = legs[0] as Map;
                final distVal = (leg['distance']?['value'] as num?)?.toDouble();
                final durVal = (leg['duration']?['value'] as num?)?.toDouble();
                if (distVal != null) distKm = distVal / 1000.0;
                if (durVal != null) durMin = max(1, (durVal / 60.0).round());
              }
              return RideRouteDetails(
                coordinates: decoded,
                distanceKm: distKm,
                durationMinutes: durMin,
              );
            }
          }
        }
      }
    } catch (e) {
      developer.log('[RideLocationService] Google directions error: $e',
          name: 'RideLocationService');
    }

    // 3. Fallback: Generate smoothed road points
    final fallbackPoints = generateRoadGridPoints(start, end);
    final fallbackDist = calculateDistanceKm(
        start.latitude, start.longitude, end.latitude, end.longitude);
    final fallbackMin = max(5, (fallbackDist / 25 * 60).round() + 4);
    return RideRouteDetails(
      coordinates: fallbackPoints,
      distanceKm: fallbackDist,
      durationMinutes: fallbackMin,
    );
  }

  /// Fetches road travel navigation path coordinates
  Future<List<LatLng>> getRouteCoordinates(LatLng start, LatLng end) async {
    final details = await getRouteDetails(start, end);
    if (details != null && details.coordinates.length >= 2) {
      return details.coordinates;
    }
    return generateRoadGridPoints(start, end);
  }

  /// Generates smoothed path waypoints when offline
  static List<LatLng> generateRoadGridPoints(LatLng start, LatLng end) {
    final points = <LatLng>[];
    const steps = 12;
    for (int i = 0; i <= steps; i++) {
      final t = i / steps;
      final lat = (1 - t) * start.latitude + t * end.latitude;
      final lng = (1 - t) * start.longitude + t * end.longitude;
      final sinOffset = sin(t * pi) * 0.0015;
      points.add(LatLng(lat + sinOffset, lng + sinOffset * 0.5));
    }
    points[0] = start;
    points[points.length - 1] = end;
    return points;
  }
}

/// Model encapsulating route navigation travel details
class RideRouteDetails {
  final List<LatLng> coordinates;
  final double distanceKm;
  final int durationMinutes;

  const RideRouteDetails({
    required this.coordinates,
    required this.distanceKm,
    required this.durationMinutes,
  });
}
