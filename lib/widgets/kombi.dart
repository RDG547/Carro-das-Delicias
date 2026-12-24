import 'dart:math';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Kombi vista de lado, com alto-falante no teto.
///
/// [andar] vai de 0 a 1 a cada volta da roda. [som] mostra as ondas do
/// alto-falante e só deve ligar quando a Kombi estiver na rua.
class KombiPintura extends CustomPainter {
  const KombiPintura({
    required this.andar,
    this.som = false,
    this.lataria = AppCores.goiaba,
  });

  final double andar;
  final bool som;
  final Color lataria;

  @override
  void paint(Canvas c, Size s) {
    // Desenhada numa folha de 200 x 124 e ajustada ao espaço.
    final k = min(s.width / 200, s.height / 124);
    c.save();
    c.translate((s.width - 200 * k) / 2, s.height - 124 * k);
    c.scale(k);

    Paint p(Color cor) => Paint()..color = cor;
    final traco = Paint()
      ..color = AppCores.cafe
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final giro = andar * 2 * pi;

    c.drawOval(
      const Rect.fromLTWH(14, 113, 172, 9),
      p(const Color(0x33000000)),
    );
    c.save();
    c.translate(0, som ? sin(giro * 2) * 1.1 : 0);

    // alto-falante
    c.drawRect(const Rect.fromLTWH(113, 12, 5, 12), p(AppCores.cafe));
    final corneta = Path()
      ..moveTo(104, 5)
      ..lineTo(116, 5)
      ..lineTo(134, -3)
      ..lineTo(134, 21)
      ..lineTo(116, 13)
      ..lineTo(104, 13)
      ..close();
    c.drawPath(corneta, p(const Color(0xFFD9D1C5)));
    c.drawPath(corneta, traco..strokeWidth = 2.4);
    if (som) {
      for (var i = 0; i < 3; i++) {
        final f = (andar * 1.5 + i / 3) % 1;
        c.drawArc(
          Rect.fromCircle(center: const Offset(133, 9), radius: 9 + f * 26),
          -.62,
          1.24,
          false,
          Paint()
            ..color = AppCores.cafe.withValues(alpha: .75 * (1 - f))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    // lataria: teto branco, saia colorida
    final corpo = Path()
      ..moveTo(12, 96)
      ..lineTo(12, 44)
      ..quadraticBezierTo(13, 23, 34, 23)
      ..lineTo(158, 23)
      ..quadraticBezierTo(172, 23, 177, 37)
      ..lineTo(185, 58)
      ..quadraticBezierTo(188, 66, 188, 76)
      ..lineTo(188, 96)
      ..quadraticBezierTo(188, 103, 181, 103)
      ..lineTo(19, 103)
      ..quadraticBezierTo(12, 103, 12, 96)
      ..close();
    c.save();
    c.clipPath(corpo);
    c.drawRect(const Rect.fromLTWH(0, 0, 200, 124), p(Colors.white));
    c.drawPath(
      Path()
        ..moveTo(0, 63)
        ..lineTo(148, 63)
        ..quadraticBezierTo(170, 64, 200, 90)
        ..lineTo(200, 124)
        ..lineTo(0, 124)
        ..close(),
      p(lataria),
    );
    c.drawRect(const Rect.fromLTWH(0, 97, 200, 8), p(const Color(0xFFD9D1C5)));
    c.restore();

    // vidros
    final vidro = p(const Color(0xFFBFE3EE));
    for (final r in const [
      Rect.fromLTWH(22, 33, 30, 23),
      Rect.fromLTWH(58, 33, 34, 23),
    ]) {
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(6));
      c.drawRRect(rr, vidro);
      c.drawRRect(rr, traco..strokeWidth = 2.6);
    }
    final frente = Path()
      ..moveTo(142, 33)
      ..lineTo(157, 33)
      ..quadraticBezierTo(165, 33, 168, 41)
      ..lineTo(174, 56)
      ..lineTo(142, 56)
      ..close();
    c.drawPath(frente, vidro);
    c.drawPath(frente, traco);

    // balcão com toldo
    c.drawRect(const Rect.fromLTWH(98, 36, 38, 22), p(const Color(0xFF3A2A20)));
    for (final (x, cor) in const [
      (106.0, Color(0xFFF2B36B)),
      (117.0, Color(0xFFE8D2A8)),
      (128.0, Color(0xFFB8693A)),
    ]) {
      c.drawArc(
        Rect.fromCenter(center: Offset(x, 58), width: 10, height: 14),
        pi,
        pi,
        true,
        p(cor),
      );
    }
    c.drawRect(const Rect.fromLTWH(95, 57, 44, 4), p(AppCores.cafe));
    for (var i = 0; i < 6; i++) {
      final x = 95 + i * 7.34;
      c.drawPath(
        Path()
          ..moveTo(x, 29)
          ..lineTo(x + 7.34, 29)
          ..lineTo(x + 7.34, 39)
          ..arcToPoint(Offset(x, 39), radius: const Radius.circular(3.67))
          ..close(),
        p(i.isEven ? AppCores.amarelo : Colors.white),
      );
    }
    c.drawLine(const Offset(95, 29), const Offset(139, 29), traco);

    // porta, farol e contorno
    c.drawLine(
      const Offset(140, 63),
      const Offset(140, 96),
      traco..strokeWidth = 2,
    );
    c.drawLine(const Offset(148, 74), const Offset(155, 74), traco);
    c.drawCircle(const Offset(183, 78), 5.5, p(const Color(0xFFFFF3C4)));
    c.drawCircle(const Offset(183, 78), 5.5, traco);
    c.drawPath(corpo, traco..strokeWidth = 3);
    c.restore();

    // rodas
    for (final x in const [48.0, 150.0]) {
      c.drawCircle(Offset(x, 101), 17, p(AppCores.cafe));
      c.drawCircle(Offset(x, 101), 9, p(Colors.white));
      c.save();
      c.translate(x, 101);
      c.rotate(giro);
      for (var i = 0; i < 4; i++) {
        c.rotate(pi / 2);
        c.drawCircle(const Offset(0, -5.4), 1.5, p(AppCores.cafe));
      }
      c.restore();
    }
    c.restore();
  }

  @override
  bool shouldRepaint(KombiPintura o) =>
      o.andar != andar || o.som != som || o.lataria != lataria;
}

/// Kombi que anda enquanto [rodando]; respeita "reduzir animações".
class Kombi extends StatefulWidget {
  const Kombi({super.key, this.largura = 150, this.rodando = true, this.som});

  final double largura;
  final bool rodando;
  final bool? som;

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
        height: widget.largura * .62,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) => CustomPaint(
            painter: KombiPintura(
              andar: _c.value,
              som: widget.som ?? widget.rodando,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Espera com a Kombi andando na estrada.
class KombiCarregando extends StatefulWidget {
  const KombiCarregando({super.key, this.texto = 'Carregando...'});

  final String texto;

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
        const Kombi(largura: 168),
        SizedBox(
          width: 200,
          height: 6,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => CustomPaint(painter: _Estrada(_c.value)),
          ),
        ),
        const SizedBox(height: 18),
        Text(widget.texto, style: AppTexto.titulo(19)),
      ],
    ),
  );
}

class _Estrada extends CustomPainter {
  const _Estrada(this.t);

  final double t;

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = AppCores.cafe
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    c.clipRect(Offset.zero & s);
    for (var x = -40.0 - t * 40; x < s.width; x += 40) {
      c.drawLine(Offset(x, 3), Offset(x + 22, 3), p);
    }
  }

  @override
  bool shouldRepaint(_Estrada o) => o.t != t;
}
