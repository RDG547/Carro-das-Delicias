import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:turf/turf.dart';

import '../config/supabase_config.dart';
import '../utils/endereco_do_mapa.dart';

class DeliveryAreaResult {
  const DeliveryAreaResult({required this.atende, this.areaName});

  final bool atende;
  final String? areaName;
}

class DeliveryAddressValidation {
  const DeliveryAddressValidation({
    required this.atende,
    required this.addressQuery,
    this.areaName,
    this.message,
    this.latitude,
    this.longitude,
  });

  final bool atende;
  final String addressQuery;
  final String? areaName;
  final String? message;
  final double? latitude;
  final double? longitude;
}

class DeliveryGeofenceService {
  DeliveryGeofenceService._();

  static final DeliveryGeofenceService instance = DeliveryGeofenceService._();
  static const String _deliveryZonesAsset =
      'assets/coordenadas_entregas.geojson';

  FeatureCollection<GeometryObject>? _deliveryZones;
  Future<void>? _initializationFuture;

  Future<void> inicializarAreas() {
    _initializationFuture ??= _loadDeliveryZones();
    return _initializationFuture!;
  }

  Future<void> _loadDeliveryZones() async {
    try {
      final response = await rootBundle.loadString(_deliveryZonesAsset);
      final data = jsonDecode(response) as Map<String, dynamic>;
      _deliveryZones = FeatureCollection<GeometryObject>.fromJson(data);
    } catch (error, stackTrace) {
      _deliveryZones = null;
      debugPrint('Erro ao carregar áreas de entrega: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  bool verificarSeAtende(double latitude, double longitude) {
    return verificarCoordenada(latitude, longitude).atende;
  }

  DeliveryAreaResult verificarCoordenada(double latitude, double longitude) {
    final deliveryZones = _deliveryZones;
    if (deliveryZones == null) {
      debugPrint('Erro: as áreas de entrega ainda não foram inicializadas.');
      return const DeliveryAreaResult(atende: false);
    }

    final customerPoint = Position(longitude, latitude);

    for (final feature in deliveryZones.features) {
      final geometry = feature.geometry;
      final GeoJSONObject supportedGeometry;
      if (geometry is Polygon) {
        supportedGeometry = geometry;
      } else if (geometry is MultiPolygon) {
        supportedGeometry = geometry;
      } else {
        continue;
      }

      final isInside = booleanPointInPolygon(customerPoint, supportedGeometry);
      if (isInside) {
        final areaName =
            feature.properties?['name']?.toString().trim().isNotEmpty == true
            ? feature.properties!['name'].toString().trim()
            : 'Área de entrega';
        debugPrint('Cliente está dentro da área de entrega: $areaName');
        return DeliveryAreaResult(atende: true, areaName: areaName);
      }
    }

    return const DeliveryAreaResult(atende: false);
  }

  Future<DeliveryAddressValidation> validarEndereco({
    required String endereco,
    required String bairro,
    required String cidade,
    required String cep,
  }) async {
    await inicializarAreas();

    final addressQuery = _buildAddressQuery(
      endereco: endereco,
      bairro: bairro,
      cidade: cidade,
      cep: cep,
    );

    if (_deliveryZones == null) {
      return DeliveryAddressValidation(
        atende: false,
        addressQuery: addressQuery,
        message:
            'Não foi possível carregar o mapa das áreas de entrega. Tente novamente.',
      );
    }

    final coordinates = await _geocodeAddress(
      addressQuery: addressQuery,
      endereco: endereco,
      bairro: bairro,
      cidade: cidade,
      cep: cep,
    );
    if (coordinates == null) {
      return DeliveryAddressValidation(
        atende: false,
        addressQuery: addressQuery,
        message:
            'Não conseguimos localizar este endereço. Confira rua, número, bairro, cidade e CEP.',
      );
    }

    final areaResult = verificarCoordenada(
      coordinates.latitude,
      coordinates.longitude,
    );

    return DeliveryAddressValidation(
      atende: areaResult.atende,
      addressQuery: addressQuery,
      areaName: areaResult.areaName,
      latitude: coordinates.latitude,
      longitude: coordinates.longitude,
      message: areaResult.atende
          ? 'Endereço dentro da área de entrega.'
          : 'Ainda não entregamos neste endereço.',
    );
  }

  String _buildAddressQuery({
    required String endereco,
    required String bairro,
    required String cidade,
    required String cep,
  }) {
    final street = _normalizeStreetForGeocoding(endereco);
    final parts = [
      street.trim(),
      bairro.trim(),
      cidade.trim(),
      cep.replaceAll(RegExp(r'[^0-9]'), '').trim(),
      'Brasil',
    ].where((part) => part.isNotEmpty).toList();

    return parts.join(', ');
  }

  String _normalizeStreetForGeocoding(String endereco) {
    final normalized = endereco
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceFirst(
          RegExp(
            r'\s+(casa|apto|apartamento|bloco|lote|fundos|sala|loja|refer[eê]ncia)\b.*$',
            caseSensitive: false,
          ),
          '',
        )
        .trim();

    return normalized.isEmpty ? endereco.trim() : normalized;
  }

  Future<_Coordinates?> _geocodeAddress({
    required String addressQuery,
    required String endereco,
    required String bairro,
    required String cidade,
    required String cep,
  }) async {
    final token = SupabaseConfig.mapboxAccessToken.trim();
    if (token.isNotEmpty) {
      final mapboxCoordinates = await _geocodeWithMapbox(addressQuery, token);
      if (mapboxCoordinates != null) return mapboxCoordinates;

      debugPrint(
        'Mapbox não encontrou o endereço. Tentando fallback por Nominatim.',
      );
    }

    return _geocodeWithNominatim(
      addressQuery: addressQuery,
      endereco: endereco,
      bairro: bairro,
      cidade: cidade,
      cep: cep,
    );
  }

  Future<_Coordinates?> _geocodeWithMapbox(
    String addressQuery,
    String token,
  ) async {
    final encodedQuery = Uri.encodeComponent(addressQuery);
    final url =
        Uri.parse(
          'https://api.mapbox.com/geocoding/v5/mapbox.places/$encodedQuery.json',
        ).replace(
          queryParameters: {
            'access_token': token,
            'country': 'br',
            'language': 'pt',
            'limit': '1',
            'proximity': '-43.45,-22.88',
            'types': 'address,place,postcode,locality,neighborhood',
          },
        );

    try {
      final response = await http.get(url).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        debugPrint(
          'Erro Mapbox geocoding ${response.statusCode}: ${response.body}',
        );
        return null;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final features = data['features'] as List<dynamic>?;
      if (features == null || features.isEmpty) return null;

      final firstFeature = features.first as Map<String, dynamic>;
      final center = firstFeature['center'] as List<dynamic>?;
      if (center == null || center.length < 2) return null;

      final longitude = (center[0] as num).toDouble();
      final latitude = (center[1] as num).toDouble();
      return _Coordinates(latitude: latitude, longitude: longitude);
    } catch (error) {
      debugPrint('Erro ao geocodificar endereço para entrega: $error');
      return null;
    }
  }

  Future<_Coordinates?> _geocodeWithNominatim({
    required String addressQuery,
    required String endereco,
    required String bairro,
    required String cidade,
    required String cep,
  }) async {
    final street = _normalizeStreetForGeocoding(endereco);
    final originalStreet = endereco.trim();
    final city = cidade.trim();
    final postalCode = cep.replaceAll(RegExp(r'[^0-9]'), '').trim();

    final attempts = [
      Uri.https('nominatim.openstreetmap.org', '/search', {
        'format': 'jsonv2',
        'limit': '1',
        'countrycodes': 'br',
        'street': street,
        'city': city,
        'postalcode': postalCode,
        'country': 'Brasil',
        'accept-language': 'pt-BR',
      }),
      if (originalStreet.isNotEmpty && originalStreet != street)
        Uri.https('nominatim.openstreetmap.org', '/search', {
          'format': 'jsonv2',
          'limit': '1',
          'countrycodes': 'br',
          'street': originalStreet,
          'city': city,
          'postalcode': postalCode,
          'country': 'Brasil',
          'accept-language': 'pt-BR',
        }),
      Uri.https('nominatim.openstreetmap.org', '/search', {
        'format': 'jsonv2',
        'limit': '1',
        'countrycodes': 'br',
        'q': addressQuery,
        'accept-language': 'pt-BR',
      }),
      Uri.https('nominatim.openstreetmap.org', '/search', {
        'format': 'jsonv2',
        'limit': '1',
        'countrycodes': 'br',
        'q': [
          street,
          bairro.trim(),
          city,
          'Rio de Janeiro',
          'Brasil',
        ].where((part) => part.isNotEmpty).join(', '),
        'accept-language': 'pt-BR',
      }),
    ];

    for (final url in attempts) {
      final coordinates = await _fetchNominatimCoordinates(url);
      if (coordinates != null) return coordinates;
    }

    return null;
  }

  Future<_Coordinates?> _fetchNominatimCoordinates(Uri url) async {
    try {
      final response = await http
          .get(
            url,
            headers: const {
              'Accept': 'application/json',
              'User-Agent': 'CarroDasDeliciasApp/1.0 (validacao-area-entrega)',
            },
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        debugPrint(
          'Erro Nominatim geocoding ${response.statusCode}: ${response.body}',
        );
        return null;
      }

      final data = jsonDecode(response.body);
      if (data is! List || data.isEmpty) return null;

      final firstResult = data.first;
      if (firstResult is! Map<String, dynamic>) return null;

      final latitude = double.tryParse(firstResult['lat']?.toString() ?? '');
      final longitude = double.tryParse(firstResult['lon']?.toString() ?? '');
      if (latitude == null || longitude == null) return null;

      return _Coordinates(latitude: latitude, longitude: longitude);
    } catch (error) {
      debugPrint('Erro ao geocodificar com Nominatim: $error');
      return null;
    }
  }

  /// Endereço de um ponto do mapa; nulo quando nenhum serviço respondeu.
  Future<EnderecoDoMapa?> reverseGeocodeCoordinates({
    required double latitude,
    required double longitude,
  }) async {
    final token = SupabaseConfig.mapboxAccessToken.trim();
    final (mapbox, nominatim) = await (
      token.isEmpty
          ? Future<EnderecoDoMapa?>.value()
          : _consultarEndereco(
              Uri.https('api.mapbox.com', '/search/geocode/v6/reverse', {
                'access_token': token,
                'longitude': '$longitude',
                'latitude': '$latitude',
                'country': 'br',
                'language': 'pt',
                'types': 'address,street,place,postcode,locality,neighborhood',
              }),
              EnderecoDoMapa.doMapbox,
            ),
      _consultarEndereco(
        Uri.https('nominatim.openstreetmap.org', '/reverse', {
          'format': 'jsonv2',
          'lat': '$latitude',
          'lon': '$longitude',
          'accept-language': 'pt-BR',
          'zoom': '18',
          'addressdetails': '1',
        }),
        EnderecoDoMapa.doNominatim,
      ),
    ).wait;
    return mapbox?.completar(nominatim) ?? nominatim;
  }

  Future<EnderecoDoMapa?> _consultarEndereco(
    Uri url,
    EnderecoDoMapa Function(Map<String, dynamic>) ler,
  ) async {
    try {
      final response = await http
          .get(
            url,
            headers: const {
              'Accept': 'application/json',
              'User-Agent': 'CarroDasDeliciasApp/1.0 (validacao-area-entrega)',
            },
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        debugPrint('Endereço do mapa: ${url.host} ${response.statusCode}');
        return null;
      }
      return ler(
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
      );
    } catch (error) {
      debugPrint('Endereço do mapa: ${url.host} falhou (${error.runtimeType})');
      return null;
    }
  }
}

class _Coordinates {
  const _Coordinates({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;
}
