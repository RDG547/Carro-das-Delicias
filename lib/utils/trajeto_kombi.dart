import 'dart:math';

/// Ponto do mapa, em graus.
typedef PontoNoMapa = ({double lat, double lng});

/// Leva a Kombi de uma posição recebida até a próxima sem pulos, virando para
/// o lado em que ela anda.
class TrajetoKombi {
  /// Antes do primeiro movimento, a Kombi aparece de lado e de frente.
  static const _rumoInicial = 120.0;
  static const _quadros = 36;

  /// Tremida normal do GPS com a Kombi parada.
  static const _parada = 4.0;
  static const _pulo = 1500.0;

  PontoNoMapa? _de;
  PontoNoMapa? _para;
  double _rumoDe = _rumoInicial;
  double _rumoPara = _rumoInicial;
  DateTime? _saida;
  Duration _tempo = Duration.zero;

  Duration get tempo => _tempo;

  void ir(PontoNoMapa destino, DateTime agora) {
    final aqui = em(agora);
    final antes = _saida;
    if (aqui == null || antes == null) return _surgir(destino, agora);

    final metros = distancia(aqui, destino);
    if (metros < _parada) return;
    if (metros > _pulo) return _surgir(destino, agora);

    _rumoDe = rumoEm(agora);
    _rumoPara = rumo(aqui, destino);
    _de = aqui;
    _para = destino;
    _tempo = Duration(
      milliseconds: agora.difference(antes).inMilliseconds.clamp(900, 4500),
    );
    _saida = agora;
  }

  void _surgir(PontoNoMapa ponto, DateTime agora) {
    _de = _para = ponto;
    _tempo = Duration.zero;
    _saida = agora;
  }

  void esquecer() {
    _de = _para = null;
    _saida = null;
    _tempo = Duration.zero;
    _rumoDe = _rumoPara = _rumoInicial;
  }

  double _parte(DateTime agora, Duration total) {
    final saida = _saida;
    if (saida == null || total == Duration.zero) return 1;
    return (agora.difference(saida).inMicroseconds / total.inMicroseconds)
        .clamp(0.0, 1.0);
  }

  bool andando(DateTime agora) => _parte(agora, _tempo) < 1;

  PontoNoMapa? em(DateTime agora) {
    final de = _de, para = _para;
    if (de == null || para == null) return null;
    final p = _parte(agora, _tempo);
    return (
      lat: de.lat + (para.lat - de.lat) * p,
      lng: de.lng + (para.lng - de.lng) * p,
    );
  }

  double rumoEm(DateTime agora) {
    final p = _parte(agora, _tempo * .4);
    final volta = (_rumoPara - _rumoDe + 540) % 360 - 180;
    return (_rumoDe + volta * p * p * (3 - 2 * p)) % 360;
  }

  /// Desenho da Kombi vista por quem olha o mapa girado e inclinado assim.
  static String desenho(double rumo, double giro, double inclinacao) {
    final i = ((rumo - giro) / (360 / _quadros)).round() % _quadros;
    final vista = inclinacao >= 35 ? 'frente' : 'alto';
    return '${vista}_${i.toString().padLeft(2, '0')}';
  }

  static double distancia(PontoNoMapa a, PontoNoMapa b) {
    const raio = 6371000.0;
    final lat = _rad((a.lat + b.lat) / 2);
    final x = _rad(b.lng - a.lng) * cos(lat);
    final y = _rad(b.lat - a.lat);
    return sqrt(x * x + y * y) * raio;
  }

  /// Rumo de [a] para [b]: 0 é o norte e 90 é o leste.
  static double rumo(PontoNoMapa a, PontoNoMapa b) {
    final x = (b.lng - a.lng) * cos(_rad((a.lat + b.lat) / 2));
    return (atan2(x, b.lat - a.lat) * 180 / pi) % 360;
  }

  static double _rad(double graus) => graus * pi / 180;
}
