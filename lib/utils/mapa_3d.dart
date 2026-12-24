import 'package:flutter/foundation.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

/// Mapa com prédios em 3D e a luz do horário.
abstract final class Mapa3D {
  static const estilo = MapboxStyles.STANDARD;

  /// Câmera olhando de cima. Dois dedos inclinam o mapa para ver os prédios
  /// de lado.
  static const deCima = 0.0;

  static String luz(DateTime hora) => switch (hora.hour) {
    >= 5 && < 7 => 'dawn',
    >= 7 && < 17 => 'day',
    >= 17 && < 19 => 'dusk',
    _ => 'night',
  };

  static Future<void> preparar(MapboxMap mapa) async {
    try {
      await mapa.style.setStyleImportConfigProperty(
        'basemap',
        'lightPreset',
        luz(DateTime.now()),
      );
    } catch (erro) {
      debugPrint('Mapa sem a luz do horário: $erro');
    }
  }
}
