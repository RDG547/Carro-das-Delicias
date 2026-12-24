import 'package:carrodasdelicias/screens/selecionar_no_mapa_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;

MapContentGestureContext _gesto(GestureState estado) =>
    MapContentGestureContext(
      touchPosition: ScreenCoordinate(x: 10, y: 10),
      point: Point(coordinates: Position(-43.4, -22.8)),
      gestureState: estado,
    );

void main() {
  testWidgets('arrastar não leva o mapa de volta e confirma o ponto novo', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (_) async => null,
    );
    LocalNoMapa? escolhido;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              escolhido = await Navigator.of(context).push<LocalNoMapa>(
                MaterialPageRoute(
                  builder: (_) => const SelecionarNoMapaScreen(
                    initialLatitude: -22.88,
                    initialLongitude: -43.46,
                  ),
                ),
              );
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    MapWidget mapa() => tester.widget<MapWidget>(find.byType(MapWidget));
    bool pinoAlto() =>
        tester.widget<PinoDeEntrega>(find.byType(PinoDeEntrega)).alto;
    final partida = mapa().viewport;
    expect((partida! as CameraViewportState).pitch, 0);

    mapa().onScrollListener!(_gesto(GestureState.started));
    await tester.pump();
    expect(pinoAlto(), isTrue);
    // Um viewport diferente faria o mapa voltar para o ponto inicial.
    expect(identical(mapa().viewport, partida), isTrue);

    mapa().onCameraChangeListener!(
      CameraChangedEventData.fromJson({
        'timestamp': 0,
        'cameraState': {
          'center': {
            'type': 'Point',
            'coordinates': [-43.5, -22.9],
          },
          'padding': {'top': 0, 'left': 0, 'bottom': 0, 'right': 0},
          'zoom': 16,
          'bearing': 0,
          'pitch': 0,
        },
      }),
    );
    mapa().onScrollListener!(_gesto(GestureState.ended));
    await tester.pumpAndSettle();
    expect(pinoAlto(), isFalse);
    expect(identical(mapa().viewport, partida), isTrue);

    await tester.tap(find.text('Confirmar localização'));
    await tester.pumpAndSettle();
    expect(escolhido!.latitude, -22.9);
    expect(escolhido!.longitude, -43.5);
  });
}
