import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/cart_service.dart';
import '../theme/app_theme.dart';
import '../utils/constants.dart';
import 'category_icon_widget.dart';
import 'kombi.dart';

/// Pontos que os efeitos precisam conhecer: onde foi o último toque, onde está
/// o carrinho da barra de navegação e quando um item chega nele.
abstract final class Efeitos {
  static Offset ultimoToque = Offset.zero;
  static final alvoCarrinho = GlobalKey();
  static final itemPousou = ValueNotifier<int>(0);
  static final observador = ObservadorDePaginas();

  static bool parado(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// Centro do carrinho da barra, ou nulo se outra página estiver por cima.
  static Offset? centroDoCarrinho() {
    final contexto = alvoCarrinho.currentContext;
    if (contexto == null) return null;
    final topo = observador.topo;
    if (topo != null && ModalRoute.of(contexto) != topo) return null;
    final caixa = contexto.findRenderObject();
    if (caixa is! RenderBox || !caixa.hasSize) return null;
    return caixa.localToGlobal(caixa.size.center(Offset.zero));
  }
}

/// Sabe qual página está na frente, sem contar diálogos e menus.
class ObservadorDePaginas extends NavigatorObserver {
  final _paginas = <Route<dynamic>>[];

  Route<dynamic>? get topo => _paginas.isEmpty ? null : _paginas.last;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) _paginas.add(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _paginas.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _paginas.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : _paginas.indexOf(oldRoute);
    if (i >= 0) _paginas.removeAt(i);
    if (newRoute is PageRoute) {
      _paginas.insert(i < 0 ? _paginas.length : i, newRoute);
    }
  }
}

/// Fica por cima do app inteiro e desenha o produto voando até o carrinho.
class CamadaEfeitos extends StatefulWidget {
  const CamadaEfeitos({super.key, required this.child});

  final Widget child;

  @override
  State<CamadaEfeitos> createState() => _CamadaEfeitosState();
}

class _CamadaEfeitosState extends State<CamadaEfeitos> {
  late final StreamSubscription<ItemAdicionado> _escuta;
  final _voos = <_DadosVoo>[];
  bool _bolha = false;
  Timer? _fechaBolha;
  int _proximo = 0;

  @override
  void initState() {
    super.initState();
    _escuta = CartService().aoAdicionar.listen(_lancar);
  }

  @override
  void dispose() {
    unawaited(_escuta.cancel());
    _fechaBolha?.cancel();
    super.dispose();
  }

  void _lancar(ItemAdicionado item) {
    if (!mounted) return;
    // Refazer um pedido grande não enche a tela de fotos.
    if (Efeitos.parado(context) || _voos.length > 5) {
      Efeitos.itemPousou.value++;
      return;
    }
    final tela = MediaQuery.sizeOf(context);
    final alvo = Efeitos.centroDoCarrinho();
    final margem = MediaQuery.viewPaddingOf(context).bottom;
    final origem = Efeitos.ultimoToque == Offset.zero
        ? tela.center(Offset.zero)
        : Efeitos.ultimoToque;

    _fechaBolha?.cancel();
    setState(() {
      _bolha = alvo == null;
      for (var i = 0; i < min(item.quantidade, 3); i++) {
        _voos.add(
          _DadosVoo(
            id: _proximo++,
            item: item,
            de: origem,
            ate: alvo ?? Offset(tela.width - 52, tela.height - 168 - margem),
            espera: Duration(milliseconds: 110 * i),
          ),
        );
      }
    });
  }

  void _pousou() {
    Efeitos.itemPousou.value++;
    unawaited(HapticFeedback.lightImpact());
  }

  void _terminou(_DadosVoo voo) {
    if (!mounted) return;
    setState(() => _voos.remove(voo));
    if (_voos.isEmpty && _bolha) {
      _fechaBolha = Timer(const Duration(milliseconds: 700), () {
        if (mounted) setState(() => _bolha = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (e) => Efeitos.ultimoToque = e.position,
    child: Stack(
      textDirection: TextDirection.ltr,
      fit: StackFit.expand,
      children: [
        widget.child,
        IgnorePointer(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                right: 22,
                bottom: 138 + MediaQuery.viewPaddingOf(context).bottom,
                child: AnimatedScale(
                  scale: _bolha ? 1 : 0,
                  duration: const Duration(milliseconds: 260),
                  curve: _bolha ? Curves.easeOutBack : Curves.easeIn,
                  child: const _BolhaCarrinho(),
                ),
              ),
              for (final voo in _voos)
                _Voo(
                  key: ValueKey(voo.id),
                  dados: voo,
                  aoPousar: _pousou,
                  aoTerminar: () => _terminou(voo),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _DadosVoo {
  const _DadosVoo({
    required this.id,
    required this.item,
    required this.de,
    required this.ate,
    required this.espera,
  });

  final int id;
  final ItemAdicionado item;
  final Offset de, ate;
  final Duration espera;
}

class _Voo extends StatefulWidget {
  const _Voo({
    super.key,
    required this.dados,
    required this.aoPousar,
    required this.aoTerminar,
  });

  final _DadosVoo dados;
  final VoidCallback aoPousar, aoTerminar;

  @override
  State<_Voo> createState() => _VooState();
}

class _VooState extends State<_Voo> with SingleTickerProviderStateMixin {
  static const _fimDoVoo = .74;
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1050),
  );
  Timer? _partida;
  bool _avisou = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (!_avisou && _c.value >= _fimDoVoo) {
        _avisou = true;
        widget.aoPousar();
      }
    });
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.aoTerminar();
    });
    _partida = Timer(widget.dados.espera, _c.forward);
  }

  @override
  void dispose() {
    _partida?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const lado = 74.0;
    final de = widget.dados.de, ate = widget.dados.ate;
    // Sobe antes de descer, como quem joga o doce dentro da sacola.
    final curva = Offset(
      (de.dx + ate.dx) / 2,
      min(de.dy, ate.dy) - 90 - (de - ate).distance * .18,
    );

    return AnimatedBuilder(
      animation: _c,
      builder: (context, foto) {
        final t = _c.value;
        if (t == 0) return const SizedBox.shrink();
        if (t >= _fimDoVoo) {
          final k = (t - _fimDoVoo) / (1 - _fimDoVoo);
          return Positioned(
            left: ate.dx - 48,
            top: ate.dy - 48,
            child: CustomPaint(
              size: const Size.square(96),
              painter: _Migalhas(k, widget.dados.id),
            ),
          );
        }
        final surge = Curves.easeOutBack.transform(min(1, t / .16));
        final v = Curves.easeInOutCubic.transform(
          ((t - .1) / (_fimDoVoo - .1)).clamp(0, 1),
        );
        final p = Offset(
          _bezier(de.dx, curva.dx, ate.dx, v),
          _bezier(de.dy, curva.dy, ate.dy, v),
        );
        return Positioned(
          left: p.dx - lado / 2,
          top: p.dy - lado / 2,
          child: Transform.rotate(
            angle: v * pi * 1.2 * (ate.dx >= de.dx ? 1 : -1),
            child: Transform.scale(
              scale: surge * (1 - .72 * Curves.easeIn.transform(v)),
              child: foto,
            ),
          ),
        );
      },
      child: _FotoRedonda(item: widget.dados.item, lado: lado),
    );
  }

  static double _bezier(double a, double b, double c, double t) =>
      (1 - t) * (1 - t) * a + 2 * (1 - t) * t * b + t * t * c;
}

class _FotoRedonda extends StatelessWidget {
  const _FotoRedonda({required this.item, required this.lado});

  final ItemAdicionado item;
  final double lado;

  @override
  Widget build(BuildContext context) {
    final icone = Center(
      child: CategoryIconWidget(
        icone: item.icone ?? '🍰',
        categoryName: item.categoria,
        size: lado * .5,
      ),
    );
    return Container(
      width: lado,
      height: lado,
      padding: const EdgeInsets.all(3),
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ClipOval(
        child: item.foto == null || item.foto!.isEmpty
            ? icone
            : Image.network(
                item.foto!,
                fit: BoxFit.cover,
                cacheWidth: 240,
                errorBuilder: (_, _, _) => icone,
              ),
      ),
    );
  }
}

/// Anel e migalhas de quando o produto cai no carrinho.
class _Migalhas extends CustomPainter {
  const _Migalhas(this.t, this.semente);

  final double t;
  final int semente;

  static const _cores = [
    Color(0xFFF6B73C),
    Color(0xFFD84315),
    Color(0xFF7B4B2A),
    AppCores.verde,
  ];

  @override
  void paint(Canvas c, Size s) {
    final m = s.center(Offset.zero);
    final abre = Curves.easeOutCubic.transform(t);
    c.drawCircle(
      m,
      10 + 24 * abre,
      Paint()
        ..color = AppCores.preto.withValues(alpha: (1 - t) * .55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * (1 - t) + .5,
    );
    final r = Random(semente);
    for (var i = 0; i < 10; i++) {
      final a = i / 10 * 2 * pi + r.nextDouble() * .5;
      final d = (20 + r.nextDouble() * 22) * abre;
      c.drawCircle(
        m + Offset(cos(a) * d, sin(a) * d + 14 * t * t),
        (2 + r.nextDouble() * 2.2) * (1 - t),
        Paint()..color = _cores[i % _cores.length],
      );
    }
  }

  @override
  bool shouldRepaint(_Migalhas o) => o.t != t;
}

/// Carrinho que aparece por um instante nas telas sem barra de navegação.
class _BolhaCarrinho extends StatelessWidget {
  const _BolhaCarrinho();

  @override
  Widget build(BuildContext context) => PuloAoPousar(
    child: Container(
      width: 60,
      height: 60,
      decoration: const BoxDecoration(
        color: AppCores.preto,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x55000000),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: const Icon(
        Icons.shopping_cart_rounded,
        color: Colors.white,
        size: 26,
      ),
    ),
  );
}

/// Dá um pulinho toda vez que um produto cai no carrinho.
class PuloAoPousar extends StatefulWidget {
  const PuloAoPousar({super.key, required this.child});

  final Widget child;

  @override
  State<PuloAoPousar> createState() => _PuloAoPousarState();
}

class _PuloAoPousarState extends State<PuloAoPousar>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  @override
  void initState() {
    super.initState();
    Efeitos.itemPousou.addListener(_pular);
  }

  void _pular() => _c.forward(from: 0);

  @override
  void dispose() {
    Efeitos.itemPousou.removeListener(_pular);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, filho) {
      final t = _c.value;
      final onda = sin(t * pi * 3) * (1 - t);
      return Transform.rotate(
        angle: onda * .22,
        child: Transform.scale(scale: 1 + .34 * onda.abs(), child: filho),
      );
    },
    child: widget.child,
  );
}

/// Encolhe de leve enquanto o dedo está em cima.
class Toque extends StatefulWidget {
  const Toque({super.key, required this.child, this.escala = .975});

  final Widget child;
  final double escala;

  @override
  State<Toque> createState() => _ToqueState();
}

class _ToqueState extends State<Toque> {
  bool _apertado = false;

  void _mudar(bool valor) {
    if (mounted && _apertado != valor) setState(() => _apertado = valor);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _mudar(true),
    onPointerUp: (_) => _mudar(false),
    onPointerCancel: (_) => _mudar(false),
    child: AnimatedScale(
      scale: _apertado ? widget.escala : 1,
      duration: Duration(milliseconds: _apertado ? 90 : 260),
      curve: _apertado ? Curves.easeOut : Curves.easeOutBack,
      child: widget.child,
    ),
  );
}

/// Surge de baixo para cima na primeira vez que aparece na tela.
class Entrada extends StatefulWidget {
  const Entrada({
    super.key,
    required this.child,
    this.chave,
    this.atraso = Duration.zero,
    this.desvio = 26,
  });

  final Widget child;

  /// Com chave, a animação só acontece uma vez por sessão, mesmo que a lista
  /// recrie o item ao rolar.
  final String? chave;
  final Duration atraso;
  final double desvio;

  static final _vistos = <String>{};

  @override
  State<Entrada> createState() => _EntradaState();
}

class _EntradaState extends State<Entrada> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final _curva = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  Timer? _espera;

  @override
  void initState() {
    super.initState();
    final nova = widget.chave == null || Entrada._vistos.add(widget.chave!);
    if (nova) {
      _espera = Timer(widget.atraso, _c.forward);
    } else {
      _c.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Efeitos.parado(context)) _c.value = 1;
  }

  @override
  void dispose() {
    _espera?.cancel();
    _curva.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curva,
    child: AnimatedBuilder(
      animation: _curva,
      builder: (_, filho) => Transform.translate(
        offset: Offset(0, widget.desvio * (1 - _curva.value)),
        child: filho,
      ),
      child: widget.child,
    ),
  );
}

/// Valor em reais que corre até o número novo quando muda.
class PrecoAnimado extends StatelessWidget {
  const PrecoAnimado(this.valor, {super.key, required this.style});

  final double valor;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: valor),
    duration: const Duration(milliseconds: 420),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => Text(CurrencyFormatter.format(v), style: style),
  );
}

/// Número que troca deslizando: para cima quando aumenta.
class NumeroAnimado extends StatelessWidget {
  const NumeroAnimado(this.valor, {super.key, required this.style});

  final int valor;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 240),
    transitionBuilder: (filho, a) => FadeTransition(
      opacity: a,
      child: ScaleTransition(
        scale: Tween(
          begin: .4,
          end: 1.0,
        ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
        child: filho,
      ),
    ),
    child: Text('$valor', key: ValueKey(valor), style: style),
  );
}

/// Festa de quando o pedido é feito: a Kombi chega, recebe os produtos e sai
/// para a rua. Um toque pula para o fim.
class PedidoFeito extends StatefulWidget {
  const PedidoFeito({
    super.key,
    required this.numero,
    this.itens = const [],
    this.titulo = 'Pedido feito!',
  });

  final String titulo;
  final String numero;
  final List<ItemAdicionado> itens;

  static Future<void> mostrar(
    BuildContext context, {
    required String numero,
    List<ItemAdicionado> itens = const [],
    String titulo = 'Pedido feito!',
  }) async {
    if (Efeitos.parado(context)) return;
    await Navigator.of(context, rootNavigator: true).push<void>(
      PageRouteBuilder(
        opaque: false,
        transitionDuration: const Duration(milliseconds: 260),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, _, _) =>
            PedidoFeito(numero: numero, itens: itens, titulo: titulo),
        transitionsBuilder: (_, a, _, filho) =>
            FadeTransition(opacity: a, child: filho),
      ),
    );
  }

  @override
  State<PedidoFeito> createState() => _PedidoFeitoState();
}

class _PedidoFeitoState extends State<PedidoFeito>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3900),
  );
  bool _saiu = false;

  @override
  void initState() {
    super.initState();
    unawaited(HapticFeedback.mediumImpact());
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) _sair();
    });
    _c.forward();
  }

  void _sair() {
    if (_saiu || !mounted) return;
    _saiu = true;
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _trecho(double de, double ate, [Curve curva = Curves.linear]) =>
      curva.transform(((_c.value - de) / (ate - de)).clamp(0, 1));

  @override
  Widget build(BuildContext context) {
    final itens = widget.itens.take(3).toList();
    return Semantics(
      liveRegion: true,
      label: '${widget.titulo} Pedido ${widget.numero}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _sair,
        child: Material(
          color: AppCores.preto,
          child: LayoutBuilder(
            builder: (context, tela) {
              final largura = tela.maxWidth, altura = tela.maxHeight;
              final kombi = min(largura * .62, 300.0);
              final chao = altura * .6;
              return AnimatedBuilder(
                animation: _c,
                builder: (context, _) {
                  final chega = _trecho(0, .24, Curves.easeOutCubic);
                  final parte = _trecho(.78, 1, Curves.easeInCubic);
                  final x =
                      -kombi +
                      (largura / 2 + kombi / 2) * chega +
                      (largura / 2 + kombi) * parte;
                  final certo = _trecho(.5, .64, Curves.elasticOut);
                  final texto = _trecho(.52, .64, Curves.easeOutCubic);
                  var tranco = 0.0;
                  for (var i = 0; i < itens.length; i++) {
                    final k = _trecho(.38 + i * .06, .48 + i * .06);
                    tranco += sin(k * pi) * 7;
                  }
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _Confete(_trecho(.5, 1), altura * .3),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: altura * .2,
                        child: Column(
                          children: [
                            Transform.scale(
                              scale: certo,
                              child: Container(
                                width: 84,
                                height: 84,
                                decoration: const BoxDecoration(
                                  color: AppCores.verde,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.check_rounded,
                                  color: Colors.white,
                                  size: 54,
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            Opacity(
                              opacity: texto,
                              child: Transform.translate(
                                offset: Offset(0, 18 * (1 - texto)),
                                child: Column(
                                  children: [
                                    Text(
                                      widget.titulo,
                                      style: AppTexto.titulo(
                                        30,
                                        cor: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Pedido ${widget.numero}',
                                      style: AppTexto.corpo(
                                        16,
                                        cor: Colors.white70,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      for (var i = 0; i < itens.length; i++)
                        _queda(
                          itens[i],
                          _trecho(.26 + i * .06, .42 + i * .06),
                          largura / 2 + (i - (itens.length - 1) / 2) * 34,
                          chao - kombi * Kombi.proporcao * .82,
                        ),
                      Positioned(
                        left: x,
                        top: chao - kombi * Kombi.proporcao + tranco,
                        child: Kombi(largura: kombi),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: chao,
                        height: 5,
                        child: CustomPaint(
                          painter: EstradaPintura(
                            (_c.value * 9) % 1,
                            Colors.white,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  /// Produto caindo pelo teto da Kombi.
  Widget _queda(ItemAdicionado item, double t, double x, double teto) {
    if (t <= 0 || t >= 1) return const SizedBox.shrink();
    const lado = 62.0;
    final y = Curves.easeInQuad.transform(t) * (teto + lado * .5) - lado;
    return Positioned(
      left: x - lado / 2,
      top: y,
      child: Transform.rotate(
        angle: (t - .5) * 1.4,
        child: Transform.scale(
          scale: t > .86 ? (1 - t) / .14 : 1,
          child: _FotoRedonda(item: item, lado: lado),
        ),
      ),
    );
  }
}

class _Confete extends CustomPainter {
  const _Confete(this.t, this.origem);

  final double t;
  final double origem;

  static const _cores = [
    Color(0xFFF6B73C),
    Color(0xFFE5533D),
    Color(0xFF5BC27E),
    Color(0xFF5AA9E6),
    Colors.white,
  ];

  @override
  void paint(Canvas c, Size s) {
    if (t <= 0 || t >= 1) return;
    final r = Random(7);
    for (var i = 0; i < 70; i++) {
      final a = -pi / 2 + (r.nextDouble() - .5) * 2.6;
      final v = s.width * (.5 + r.nextDouble() * .9);
      final x = s.width / 2 + cos(a) * v * t;
      final y =
          origem +
          sin(a) * v * t +
          s.height * (.75 + r.nextDouble() * .3) * t * t;
      c.save();
      c.translate(x, y);
      c.rotate(r.nextDouble() * 6 + t * 9 * (r.nextBool() ? 1 : -1));
      final l = 6 + r.nextDouble() * 7;
      c.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: l,
          height: l * .55 * cos(t * 16 + i).abs() + 1,
        ),
        Paint()
          ..color = _cores[i % _cores.length].withValues(
            alpha: t > .75 ? (1 - t) * 4 : 1,
          ),
      );
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_Confete o) => o.t != t;
}
