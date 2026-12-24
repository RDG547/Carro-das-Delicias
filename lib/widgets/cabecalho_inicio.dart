import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'app_menu.dart';
import 'kombi.dart';

/// Topo da vitrine: a saudação na barra e a Kombi na rua. Ao rolar, encolhe
/// até sobrar só a barra.
class CabecalhoInicio extends SliverPersistentHeaderDelegate {
  CabecalhoInicio({
    required this.topo,
    required this.escala,
    required this.saudacao,
    required this.menu,
    required this.aoRastrear,
  });

  final double topo;
  final double escala;
  final String saudacao;
  final Widget menu;
  final VoidCallback aoRastrear;

  static const _barra = 48.0, _queda = 14.0;

  double get _cena => max(90, 58 + 28 * escala);

  /// Quanto o topo encolhe até ficar só a barra.
  double get recuo => maxExtent - minExtent;

  @override
  double get maxExtent => topo + _barra + _cena + _queda;

  @override
  double get minExtent => topo + _barra;

  @override
  bool shouldRebuild(CabecalhoInicio o) =>
      o.topo != topo ||
      o.escala != escala ||
      o.saudacao != saudacao ||
      o.menu != menu;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    final k = (shrinkOffset / recuo).clamp(0.0, 1.0);
    final visivel = (1 - k * 1.7).clamp(0.0, 1.0);

    return ClipPath(
      clipper: FormaKombi(queda: _queda * (1 - k)),
      child: ColoredBox(
        color: AppCores.preto,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: _queda * (1 - k),
              height: _cena,
              child: IgnorePointer(
                ignoring: visivel < .5,
                child: Opacity(
                  opacity: visivel,
                  child: _Cena(aoRastrear: aoRastrear, avanco: k),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: ColoredBox(
                color: AppCores.preto,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, topo, 8, 0),
                  child: SizedBox(
                    height: _barra,
                    child: Row(
                      children: [
                        Expanded(child: Saudacao(saudacao)),
                        menu,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Boa noite, Ana!" no lugar do nome do app.
class Saudacao extends StatelessWidget {
  const Saudacao(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(
      texto,
      maxLines: 1,
      style: AppTexto.titulo(20, cor: Colors.white),
    ),
  );
}

/// Busca que gruda embaixo do topo depois que as categorias passam.
class BuscaFixa extends SliverPersistentHeaderDelegate {
  const BuscaFixa({required this.busca});

  final Widget busca;

  static const altura = 64.0;

  @override
  double get maxExtent => altura;

  @override
  double get minExtent => altura;

  @override
  bool shouldRebuild(BuscaFixa o) => o.busca != busca;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        decoration: BoxDecoration(
          color: AppCores.fundo,
          boxShadow: overlaps ? AppCores.sombra : const [],
        ),
        child: busca,
      );
}

/// Campo de busca dos produtos.
class CampoDeBusca extends StatelessWidget {
  const CampoDeBusca({
    super.key,
    required this.texto,
    required this.foco,
    required this.aoLimpar,
  });

  final TextEditingController texto;
  final FocusNode foco;
  final VoidCallback aoLimpar;

  @override
  Widget build(BuildContext context) => TextField(
    controller: texto,
    focusNode: foco,
    // Sem isto o campo continua ativo e o teclado volta sozinho quando a
    // janela de tamanhos, o produto ou o carrinho se fecha.
    onTapOutside: (_) => foco.unfocus(),
    autocorrect: false,
    enableSuggestions: false,
    textInputAction: TextInputAction.search,
    style: AppTexto.corpo(14),
    decoration: InputDecoration(
      hintText: 'Bolo, rocambole, empada...',
      prefixIcon: const Icon(Icons.search_rounded, color: AppCores.preto),
      contentPadding: const EdgeInsets.symmetric(vertical: 14),
      suffixIcon: ValueListenableBuilder<TextEditingValue>(
        valueListenable: texto,
        builder: (context, valor, _) => valor.text.trim().isEmpty
            ? const SizedBox.shrink()
            : IconButton(
                tooltip: 'Limpar busca',
                icon: const Icon(Icons.close_rounded),
                onPressed: aoLimpar,
              ),
      ),
      filled: true,
      fillColor: AppCores.cinza,
      border: _borda(Colors.transparent),
      enabledBorder: _borda(Colors.transparent),
      focusedBorder: _borda(AppCores.preto),
    ),
  );

  static OutlineInputBorder _borda(Color cor) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(18),
    borderSide: BorderSide(color: cor, width: 2),
  );
}

class _Cena extends StatelessWidget {
  const _Cena({required this.aoRastrear, required this.avanco});

  final VoidCallback aoRastrear;
  final double avanco;

  @override
  Widget build(BuildContext context) {
    final largura = MediaQuery.sizeOf(context).width;
    final kombi = min(largura * .38, 156.0);

    return ValueListenableBuilder<bool>(
      valueListenable: kombiOnlineStatus,
      builder: (context, naRua, _) => Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 6,
            height: 4,
            child: EstradaAnimada(rodando: naRua),
          ),
          Positioned(
            right: 12 - avanco * 120,
            bottom: 9,
            // Estacionada no canto; na rua, vem um pouco para a frente.
            child: AnimatedSlide(
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeInOutCubic,
              offset: Offset(naRua ? -.09 : 0, 0),
              child: KombiBuzina(largura: kombi, rodando: naRua),
            ),
          ),
          Positioned(
            left: 20,
            right: kombi + 34,
            top: 0,
            bottom: 14,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _Situacao(naRua: naRua, aoTocar: aoRastrear),
            ),
          ),
        ],
      ),
    );
  }
}

/// Diz se a Kombi está na rua e leva ao mapa.
class _Situacao extends StatelessWidget {
  const _Situacao({required this.naRua, required this.aoTocar});

  final bool naRua;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: naRua ? Colors.white : const Color(0x33FFFFFF),
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: aoTocar,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                LuzAoVivo(acesa: naRua),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    naRua ? 'Kombi na rua' : 'Rastrear Kombi',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTexto.corpo(
                      13,
                      cor: naRua ? AppCores.preto : Colors.white,
                      peso: FontWeight.w700,
                      altura: 1.15,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: naRua ? AppCores.preto : Colors.white,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Kombi que dá um pulo e buzina quando alguém toca nela.
class KombiBuzina extends StatefulWidget {
  const KombiBuzina({super.key, required this.largura, this.rodando = true});

  final double largura;
  final bool rodando;

  @override
  State<KombiBuzina> createState() => _KombiBuzinaState();
}

class _KombiBuzinaState extends State<KombiBuzina>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () {
      HapticFeedback.lightImpact();
      _c.forward(from: 0);
    },
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, kombi) {
        final t = _c.value;
        final pulo = (sin(t * pi * 4) * (1 - t)).abs() * 9;
        final fala = t == 0 || t > .85 ? 0.0 : min(1.0, t * 7);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Transform.translate(offset: Offset(0, -pulo), child: kombi),
            if (fala > 0)
              Positioned(
                right: -4,
                top: -16,
                child: Transform.scale(
                  scale: Curves.easeOutBack.transform(fala),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(9, 4, 9, 4),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppCores.preto, width: 1.5),
                    ),
                    child: Text('Bi-bi!', style: AppTexto.titulo(12)),
                  ),
                ),
              ),
          ],
        );
      },
      child: Kombi(largura: widget.largura, rodando: widget.rodando),
    ),
  );
}
