import 'dart:io';

import 'package:carrodasdelicias/utils/mapa_3d.dart';
import 'package:carrodasdelicias/utils/trajeto_kombi.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final inicio = DateTime(2026, 12, 24, 10);
  const casa = (lat: -22.88, lng: -43.49);
  // Uns 100 m para o leste.
  const esquina = (lat: -22.88, lng: -43.489024);

  test('a Kombi anda de uma posição até a outra, sem pular', () {
    final trajeto = TrajetoKombi()..ir(casa, inicio);
    expect(trajeto.em(inicio), casa);
    expect(trajeto.andando(inicio), isFalse);

    final chegou = inicio.add(const Duration(seconds: 3));
    trajeto.ir(esquina, chegou);
    expect(trajeto.em(chegou), casa);
    final meio = chegou.add(const Duration(milliseconds: 1500));
    expect(trajeto.andando(meio), isTrue);
    expect(trajeto.em(meio)!.lng, closeTo((casa.lng + esquina.lng) / 2, 1e-6));

    final fim = chegou.add(const Duration(seconds: 3));
    expect(trajeto.em(fim), esquina);
    expect(trajeto.andando(fim), isFalse);
    expect(trajeto.rumoEm(fim), closeTo(90, .5));
  });

  test('tremida do GPS não mexe a Kombi e salto grande muda na hora', () {
    final trajeto = TrajetoKombi()..ir(casa, inicio);
    final depois = inicio.add(const Duration(seconds: 3));
    trajeto.ir((lat: casa.lat + .00001, lng: casa.lng), depois);
    expect(trajeto.em(depois.add(const Duration(seconds: 5))), casa);

    const longe = (lat: -22.95, lng: -43.2);
    trajeto.ir(longe, depois);
    expect(trajeto.em(depois), longe);
    trajeto.esquecer();
    expect(trajeto.em(depois), isNull);
  });

  test('rumo segue a rosa dos ventos', () {
    const norte = (lat: -22.87, lng: -43.49);
    const oeste = (lat: -22.88, lng: -43.50);
    expect(TrajetoKombi.rumo(casa, norte), closeTo(0, .01));
    expect(TrajetoKombi.rumo(casa, esquina), closeTo(90, .01));
    expect(TrajetoKombi.rumo(norte, casa), closeTo(180, .01));
    expect(TrajetoKombi.rumo(casa, oeste), closeTo(270, .01));
  });

  test('desenho acompanha o giro do mapa e existe em todos os ângulos', () {
    expect(TrajetoKombi.desenho(90, 0, 60), 'frente_09');
    expect(TrajetoKombi.desenho(90, 90, 60), 'frente_00');
    expect(TrajetoKombi.desenho(10, 90, 60), 'frente_28');
    expect(TrajetoKombi.desenho(358, 0, 10), 'alto_00');
    for (var giro = 0; giro < 360; giro += 5) {
      for (final inclinacao in [0.0, 60.0]) {
        final nome = TrajetoKombi.desenho(123, giro.toDouble(), inclinacao);
        expect(File('assets/images/kombi3d/$nome.webp').existsSync(), isTrue);
      }
    }
  });

  test('luz do mapa acompanha a hora', () {
    String luz(int hora) => Mapa3D.luz(DateTime(2026, 1, 1, hora));
    expect(
      [luz(5), luz(12), luz(18), luz(22), luz(2)],
      ['dawn', 'day', 'dusk', 'night', 'night'],
    );
  });
}
