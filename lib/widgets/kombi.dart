import 'dart:math';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Kombi branca vista de lado, lisa como a da logo.
///
/// [andar] vai de 0 a 1 a cada volta da roda.
class KombiPintura extends CustomPainter {
  const KombiPintura({required this.andar});

  final double andar;

  @override
  void paint(Canvas c, Size s) {
    // Desenhada numa folha de 200 x 104 e ajustada ao espaço.
    final k = min(s.width / 200, s.height / 104);
    c.save();
    c.translate((s.width - 200 * k) / 2, s.height - 104 * k);
    c.scale(k);

    final preto = Paint()..color = AppCores.preto;
    final branco = Paint()..color = Colors.white;
    Paint traco(double largura) => Paint()
      ..color = AppCores.preto
      ..style = PaintingStyle.stroke
      ..strokeWidth = largura
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final giro = andar * 2 * pi;

    c.save();
    c.translate(0, andar == 0 ? 0 : sin(giro * 2) * .8);

    // lataria
    final corpo = Path()
      ..moveTo(10, 72)
      ..lineTo(10, 30)
      ..quadraticBezierTo(10, 4, 36, 4)
      ..lineTo(154, 4)
      ..quadraticBezierTo(174, 4, 179, 22)
      ..lineTo(183, 40)
      ..quadraticBezierTo(189, 46, 189, 58)
      ..lineTo(189, 76)
      ..quadraticBezierTo(189, 84, 181, 84)
      ..lineTo(18, 84)
      ..quadraticBezierTo(10, 84, 10, 76)
      ..close();
    c.drawPath(corpo, branco);

    // vidros
    for (final x in const [23.0, 63.0, 103.0]) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, 15, 34, 23),
          const Radius.circular(6),
        ),
        preto,
      );
    }
    c.drawPath(
      Path()
        ..moveTo(149, 15)
        ..lineTo(158, 15)
        ..quadraticBezierTo(167, 15, 169, 24)
        ..lineTo(172, 38)
        ..lineTo(149, 38)
        ..quadraticBezierTo(143, 38, 143, 32)
        ..lineTo(143, 21)
        ..quadraticBezierTo(143, 15, 149, 15)
        ..close(),
      preto,
    );

    // farol e contorno
    c.drawCircle(const Offset(181, 58), 4.6, preto);
    c.drawCircle(const Offset(181, 58), 2.2, branco);
    c.drawPath(corpo, traco(2.6));
    c.restore();

    // rodas: o aro branco de fora separa o pneu quando o fundo é preto
    for (final x in const [48.0, 150.0]) {
      final centro = Offset(x, 84);
      c.drawCircle(centro, 19, branco);
      c.drawCircle(centro, 16.5, preto);
      c.drawCircle(centro, 8, branco);
      c.save();
      c.translate(x, 84);
      c.rotate(giro);
      for (var i = 0; i < 4; i++) {
        c.rotate(pi / 2);
        c.drawCircle(const Offset(0, -4.8), 1.3, preto);
      }
      c.restore();
    }
    c.restore();
  }

  @override
  bool shouldRepaint(KombiPintura o) => o.andar != andar;
}

/// Kombi que anda enquanto [rodando]; respeita "reduzir animações".
class Kombi extends StatefulWidget {
  const Kombi({super.key, this.largura = 150, this.rodando = true});

  static const proporcao = 104 / 200;

  final double largura;
  final bool rodando;

  @override
  State<Kombi> createState() => _KombiState();
}

class _KombiState extends State<Kombi> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  void _ajusta() {
    final anda = widget.rodando && !MediaQuery.disableAnimationsOf(context);
    if (anda && !_c.isAnimating) {
      _c.repeat();
    } else if (!anda && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ajusta();
  }

  @override
  void didUpdateWidget(Kombi oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ajusta();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: SizedBox(
        width: widget.largura,
        height: widget.largura * Kombi.proporcao,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) =>
              CustomPaint(painter: KombiPintura(andar: _c.value)),
        ),
      ),
    ),
  );
}

/// Espera com a Kombi andando na estrada.
class KombiCarregando extends StatefulWidget {
  const KombiCarregando({
    super.key,
    this.texto = 'Carregando...',
    this.cor = AppCores.preto,
  });

  final String texto;

  /// Cor da estrada e do texto: branca quando o fundo é preto.
  final Color cor;

  @override
  State<KombiCarregando> createState() => _KombiCarregandoState();
}

class _KombiCarregandoState extends State<KombiCarregando>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Kombi(largura: 140),
        SizedBox(
          width: 180,
          height: 5,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) =>
                CustomPaint(painter: EstradaPintura(_c.value, widget.cor)),
          ),
        ),
        const SizedBox(height: 18),
        Text(widget.texto, style: AppTexto.titulo(16, cor: widget.cor)),
      ],
    ),
  );
}

/// Estrada que corre enquanto a Kombi está na rua e para quando ela para.
class EstradaAnimada extends StatefulWidget {
  const EstradaAnimada({
    super.key,
    required this.rodando,
    this.cor = Colors.white,
  });

  final bool rodando;
  final Color cor;

  @override
  State<EstradaAnimada> createState() => _EstradaAnimadaState();
}

class _EstradaAnimadaState extends State<EstradaAnimada>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  void _ajustar() {
    final anda = widget.rodando && !MediaQuery.disableAnimationsOf(context);
    if (anda && !_c.isAnimating) _c.repeat();
    if (!anda) _c.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ajustar();
  }

  @override
  void didUpdateWidget(EstradaAnimada antigo) {
    super.didUpdateWidget(antigo);
    _ajustar();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, _) =>
          CustomPaint(painter: EstradaPintura(_c.value, widget.cor)),
    ),
  );
}

/// Luz verde que pulsa quando há algo acontecendo ao vivo.
class LuzAoVivo extends StatefulWidget {
  const LuzAoVivo({super.key, required this.acesa, this.tamanho = 10});

  final bool acesa;
  final double tamanho;

  @override
  State<LuzAoVivo> createState() => _LuzAoVivoState();
}

class _LuzAoVivoState extends State<LuzAoVivo>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  void _ajustar() {
    final pulsa = widget.acesa && !MediaQuery.disableAnimationsOf(context);
    if (pulsa && !_c.isAnimating) _c.repeat();
    if (!pulsa) _c.reset();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ajustar();
  }

  @override
  void didUpdateWidget(LuzAoVivo antigo) {
    super.didUpdateWidget(antigo);
    _ajustar();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cor = widget.acesa ? Colors.green : const Color(0xFFBDBDBD);
    return SizedBox.square(
      dimension: widget.tamanho,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            Transform.scale(
              scale: 1 + _c.value * 1.5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: cor.withValues(alpha: .45 * (1 - _c.value)),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
            ),
          ],
        ),
      ),
    );
  }
}

class EstradaPintura extends CustomPainter {
  const EstradaPintura(this.t, this.cor);

  final double t;
  final Color cor;

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = cor
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    c.clipRect(Offset.zero & s);
    for (var x = -40.0 - t * 40; x < s.width; x += 40) {
      c.drawLine(Offset(x, 3), Offset(x + 22, 3), p);
    }
  }

  @override
  bool shouldRepaint(EstradaPintura o) => o.t != t || o.cor != cor;
}
