import 'dart:math';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_menu.dart';
import 'kombi.dart';

/// Topo da vitrine: saudação, a Kombi e a busca. Ao rolar, encolhe até sobrar
/// só o nome da loja e a busca.
class CabecalhoInicio extends SliverPersistentHeaderDelegate {
  CabecalhoInicio({
    required this.topo,
    required this.escala,
    required this.saudacao,
    required this.menu,
    required this.busca,
    required this.aoRastrear,
  });

  final double topo;
  final double escala;
  final String saudacao;
  final Widget menu;
  final Widget busca;
  final VoidCallback aoRastrear;

  static const _barra = 60.0, _busca = 52.0, _queda = 16.0;

  double get _cena => 96 + 32 * escala;

  @override
  double get maxExtent => topo + _barra + _cena + _busca + 10 + _queda;

  @override
  double get minExtent => topo + _barra + _busca + 6 + _queda;

  @override
  bool shouldRebuild(CabecalhoInicio o) =>
      o.topo != topo ||
      o.escala != escala ||
      o.saudacao != saudacao ||
      o.menu != menu ||
      o.busca != busca;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    final k = (shrinkOffset / (maxExtent - minExtent)).clamp(0.0, 1.0);
    final visivel = (1 - k * 1.7).clamp(0.0, 1.0);

    return ClipPath(
      clipper: const FormaKombi(queda: _queda),
      child: ColoredBox(
        color: AppCores.amarelo,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: _queda + _busca + 10,
              height: _cena,
              child: IgnorePointer(
                ignoring: visivel < .5,
                child: Opacity(
                  opacity: visivel,
                  child: _Cena(
                    saudacao: saudacao,
                    aoRastrear: aoRastrear,
                    avanco: k,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: ColoredBox(
                color: AppCores.amarelo,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, topo, 8, 0),
                  child: SizedBox(
                    height: _barra,
                    child: Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Carro das Delícias',
                              style: AppTexto.titulo(24),
                            ),
                          ),
                        ),
                        menu,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: _queda + 2,
              height: _busca,
              child: busca,
            ),
          ],
        ),
      ),
    );
  }
}

class _Cena extends StatelessWidget {
  const _Cena({
    required this.saudacao,
    required this.aoRastrear,
    required this.avanco,
  });

  final String saudacao;
  final VoidCallback aoRastrear;
  final double avanco;

  @override
  Widget build(BuildContext context) {
    final largura = MediaQuery.sizeOf(context).width;
    final kombi = min(largura * .40, 172.0);

    return ValueListenableBuilder<bool>(
      valueListenable: kombiOnlineStatus,
      builder: (context, naRua, _) => Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 11,
            child: Container(height: 3, color: AppCores.cafe),
          ),
          Positioned(
            right: 12 - avanco * 120,
            bottom: 9,
            child: Kombi(largura: kombi, rodando: naRua),
          ),
          Positioned(
            left: 20,
            right: kombi + 22,
            top: 0,
            bottom: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  saudacao,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTexto.titulo(25),
                ),
                const SizedBox(height: 8),
                Semantics(
                  button: true,
                  child: Material(
                    color: naRua ? AppCores.cafe : const Color(0x1F1E1511),
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: aoRastrear,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(11, 8, 12, 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.circle,
                              size: 9,
                              color: naRua
                                  ? const Color(0xFF6FE39A)
                                  : AppCores.apoio,
                            ),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                naRua ? 'Kombi na rua' : 'Rastrear Kombi',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTexto.corpo(
                                  13.5,
                                  cor: naRua ? Colors.white : AppCores.cafe,
                                  peso: FontWeight.w700,
                                  altura: 1.15,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
