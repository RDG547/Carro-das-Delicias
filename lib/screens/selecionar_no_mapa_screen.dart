import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;

import '../config/supabase_config.dart';
import '../theme/app_theme.dart';
import '../utils/mapa_3d.dart';

/// Ponto escolhido no mapa.
class LocalNoMapa {
  const LocalNoMapa({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;
}

/// Mapa para marcar o endereço de entrega: o pino fica no meio e é o mapa que
/// se move debaixo dele.
class SelecionarNoMapaScreen extends StatefulWidget {
  const SelecionarNoMapaScreen({
    super.key,
    required this.initialLatitude,
    required this.initialLongitude,
  });

  final double initialLatitude;
  final double initialLongitude;

  @override
  State<SelecionarNoMapaScreen> createState() => _SelecionarNoMapaScreenState();
}

class _SelecionarNoMapaScreenState extends State<SelecionarNoMapaScreen> {
  /// Criada uma vez só: o mapa volta para esta posição sempre que recebe um
  /// viewport novo, mesmo que os valores sejam iguais.
  late final _partida = CameraViewportState(
    center: Point(
      coordinates: Position(widget.initialLongitude, widget.initialLatitude),
    ),
    zoom: 16.5,
    pitch: Mapa3D.deCima,
  );
  late var _escolhido = LocalNoMapa(
    latitude: widget.initialLatitude,
    longitude: widget.initialLongitude,
  );
  MapboxMap? _mapa;
  bool _pronto = false;
  bool _semMapa = false;
  bool _mexendo = false;

  @override
  void initState() {
    super.initState();
    final token = SupabaseConfig.mapboxAccessToken.trim();
    if (token.isNotEmpty) MapboxOptions.setAccessToken(token);
  }

  void _aoMover(MapContentGestureContext gesto) {
    final mexendo = gesto.gestureState != GestureState.ended;
    if (mounted && _mexendo != mexendo) setState(() => _mexendo = mexendo);
  }

  void _aoMudarCamera(CameraChangedEventData evento) {
    final centro = evento.cameraState.center.coordinates;
    _escolhido = LocalNoMapa(
      latitude: centro.lat.toDouble(),
      longitude: centro.lng.toDouble(),
    );
  }

  void _aoCarregar(StyleLoadedEventData _) {
    final mapa = _mapa;
    if (mapa != null) unawaited(Mapa3D.preparar(mapa));
    if (mounted) {
      setState(() {
        _pronto = true;
        _semMapa = false;
      });
    }
  }

  void _confirmar() => Navigator.of(context).pop(_escolhido);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      title: const Text('Selecionar no mapa'),
      centerTitle: true,
      actions: [
        TextButton(
          onPressed: _confirmar,
          child: const Text(
            'OK',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
    body: Stack(
      children: [
        Positioned.fill(
          child: MapWidget(
            key: const ValueKey('delivery-location-picker-map'),
            styleUri: Mapa3D.estilo,
            viewport: _partida,
            onMapCreated: (mapa) => _mapa = mapa,
            onStyleLoadedListener: _aoCarregar,
            onScrollListener: _aoMover,
            onCameraChangeListener: _aoMudarCamera,
            onMapLoadErrorListener: (_) {
              // Um pedaço do mapa que falhou não impede de escolher o local.
              if (mounted && !_pronto) setState(() => _semMapa = true);
            },
          ),
        ),
        IgnorePointer(
          child: Center(child: PinoDeEntrega(alto: _mexendo)),
        ),
        Positioned(
          left: 16,
          right: 16,
          top: 16,
          child: _semMapa
              ? const _Aviso(
                  icone: Icons.wifi_off_rounded,
                  cor: AppCores.vermelho,
                  texto:
                      'Não foi possível carregar o mapa. '
                      'Confira sua conexão e tente de novo.',
                )
              : const _Aviso(
                  icone: Icons.open_with_rounded,
                  texto: 'Arraste o mapa até o pino ficar no endereço.',
                ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 16,
          child: SafeArea(
            top: false,
            child: ElevatedButton.icon(
              onPressed: _confirmar,
              icon: const Icon(Icons.check_circle),
              label: const Text('Confirmar localização'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppCores.verde,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                textStyle: AppTexto.corpo(16, peso: FontWeight.w800),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Aviso extends StatelessWidget {
  const _Aviso({
    required this.icone,
    required this.texto,
    this.cor = AppCores.preto,
  });

  final IconData icone;
  final String texto;
  final Color cor;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    elevation: 8,
    shadowColor: Colors.black38,
    borderRadius: BorderRadius.circular(24),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Icon(icone, color: cor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              texto,
              style: AppTexto.corpo(14, cor: cor, peso: FontWeight.w700),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Pino do endereço: sobe enquanto o mapa se move e cai quando ele para.
class PinoDeEntrega extends StatelessWidget {
  const PinoDeEntrega({super.key, required this.alto});

  final bool alto;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 60,
    height: 120,
    child: Stack(
      alignment: Alignment.bottomCenter,
      children: [
        // A sombra marca o ponto exato, no meio da tela.
        Positioned(
          bottom: 56,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: alto ? 20 : 12,
            height: alto ? 9 : 6,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: alto ? .22 : .4),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        AnimatedPositioned(
          duration: Duration(milliseconds: alto ? 160 : 420),
          curve: alto ? Curves.easeOut : Curves.bounceOut,
          bottom: alto ? 72 : 55,
          child: const Icon(
            Icons.location_on_rounded,
            size: 54,
            color: AppCores.vermelho,
          ),
        ),
      ],
    ),
  );
}
