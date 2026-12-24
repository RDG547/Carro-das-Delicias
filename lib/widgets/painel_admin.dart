import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/constants.dart';
import 'efeitos.dart';
import 'kombi.dart';

/// Um dos números do topo do painel; o toque abre a aba dele.
class ContadorAdmin {
  const ContadorAdmin(this.titulo, this.valor, this.icone, this.aoTocar);

  final String titulo;
  final int valor;
  final IconData icone;
  final VoidCallback aoTocar;
}

/// Topo do painel: a Kombi na estrada, o botão de ficar online e os totais.
class CabecalhoAdmin extends StatelessWidget {
  const CabecalhoAdmin({
    super.key,
    required this.online,
    required this.aoAlternar,
    required this.contadores,
  });

  final ValueListenable<bool> online;
  final VoidCallback aoAlternar;
  final List<ContadorAdmin> contadores;

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: const FormaKombi(queda: 14),
    child: Material(
      color: AppCores.preto,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          children: [
            ValueListenableBuilder<bool>(
              valueListenable: online,
              builder: (_, ligada, _) => _situacao(ligada),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Row(
                children: [
                  for (final c in contadores) Expanded(child: _Contador(c)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _situacao(bool ligada) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.2,
    child: SizedBox(
      height: 72,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 4,
            child: EstradaAnimada(rodando: ligada),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeInOutCubic,
            left: ligada ? 26 : 14,
            bottom: 2,
            child: Kombi(largura: 92, rodando: ligada),
          ),
          Positioned.fill(
            left: 130,
            right: 12,
            bottom: 8,
            child: Row(
              children: [
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    layoutBuilder: (atual, antigos) => Stack(
                      alignment: Alignment.centerLeft,
                      children: [...antigos, ?atual],
                    ),
                    child: Column(
                      key: ValueKey(ligada),
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            LuzAoVivo(acesa: ligada),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                ligada ? 'Kombi online' : 'Kombi offline',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTexto.titulo(16, cor: Colors.white),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          ligada
                              ? 'Compartilhando localização em tempo real'
                              : 'Rastreamento desativado',
                          maxLines: 2,
                          style: AppTexto.corpo(
                            12,
                            cor: Colors.white70,
                            altura: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Semantics(
                  label: 'Kombi online',
                  child: Switch(
                    value: ligada,
                    onChanged: (_) => aoAlternar(),
                    thumbColor: const WidgetStatePropertyAll(Colors.white),
                    trackColor: WidgetStateProperty.resolveWith(
                      (e) => e.contains(WidgetState.selected)
                          ? Colors.green
                          : const Color(0xFF5A5A5A),
                    ),
                    trackOutlineColor: const WidgetStatePropertyAll(
                      Colors.transparent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Contador extends StatelessWidget {
  const _Contador(this.c);

  final ContadorAdmin c;

  @override
  Widget build(BuildContext context) => Toque(
    child: InkWell(
      onTap: c.aoTocar,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(c.icone, color: Colors.white70, size: 17),
                  const SizedBox(width: 5),
                  NumeroAnimado(
                    c.valor,
                    style: AppTexto.titulo(18, cor: Colors.white),
                  ),
                ],
              ),
              const SizedBox(height: 1),
              Text(c.titulo, style: AppTexto.corpo(12, cor: Colors.white70)),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Abas em forma de pílula.
class AbasAdmin extends StatelessWidget {
  const AbasAdmin({super.key, required this.controller, required this.abas});

  final TabController controller;
  final List<(IconData, String)> abas;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: TabBar(
      controller: controller,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      labelPadding: const EdgeInsets.symmetric(horizontal: 14),
      indicator: BoxDecoration(
        color: AppCores.preto,
        borderRadius: BorderRadius.circular(22),
      ),
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: Colors.transparent,
      splashBorderRadius: BorderRadius.circular(22),
      labelColor: Colors.white,
      unselectedLabelColor: AppCores.apoio,
      labelStyle: AppTexto.corpo(14, peso: FontWeight.w700),
      unselectedLabelStyle: AppTexto.corpo(14, peso: FontWeight.w500),
      tabs: [
        for (final (icone, nome) in abas)
          Tab(
            height: 40,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icone, size: 18),
                const SizedBox(width: 6),
                Text(nome),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Título das partes do painel, com espaço para uma ação ao lado.
class TituloAdmin extends StatelessWidget {
  const TituloAdmin(this.texto, {super.key, this.acao});

  final String texto;
  final Widget? acao;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Expanded(child: Text(texto, style: AppTexto.titulo(18))),
        ?acao,
      ],
    ),
  );
}

/// Busca das listas do painel, com os botões da aba ao lado.
class BarraAdmin extends StatelessWidget {
  const BarraAdmin({
    super.key,
    required this.controller,
    required this.dica,
    this.aoMudar,
    this.botoes = const [],
  });

  final TextEditingController controller;
  final String dica;
  final ValueChanged<String>? aoMudar;
  final List<Widget> botoes;

  OutlineInputBorder _borda(Color cor) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(24),
    borderSide: BorderSide(color: cor, width: 1.6),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
    child: Row(
      children: [
        Expanded(
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (_, valor, _) => TextField(
              controller: controller,
              onChanged: aoMudar,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: dica,
                filled: true,
                fillColor: AppCores.cinza,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 13),
                enabledBorder: _borda(Colors.transparent),
                focusedBorder: _borda(AppCores.preto),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: AppCores.preto,
                ),
                suffixIcon: valor.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Limpar busca',
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () {
                          controller.clear();
                          aoMudar?.call('');
                        },
                      ),
              ),
            ),
          ),
        ),
        for (final b in botoes) ...[const SizedBox(width: 8), b],
      ],
    ),
  );
}

class BotaoAdmin extends StatelessWidget {
  const BotaoAdmin({
    super.key,
    required this.icone,
    required this.dica,
    required this.aoTocar,
    this.cheio = false,
  });

  final IconData icone;
  final String dica;
  final VoidCallback aoTocar;
  final bool cheio;

  @override
  Widget build(BuildContext context) => Toque(
    child: IconButton(
      tooltip: dica,
      onPressed: aoTocar,
      style: IconButton.styleFrom(
        backgroundColor: cheio ? AppCores.preto : Colors.white,
        foregroundColor: cheio ? Colors.white : AppCores.preto,
        side: BorderSide(color: cheio ? AppCores.preto : AppCores.linha),
        fixedSize: const Size(46, 46),
      ),
      icon: Icon(icone, size: cheio ? 25 : 22),
    ),
  );
}

/// Faturamento de hoje e total, com as vendas dos últimos sete dias.
class CartaoFaturamento extends StatelessWidget {
  const CartaoFaturamento({
    super.key,
    required this.hoje,
    required this.total,
    required this.dias,
  });

  final double hoje;
  final double total;

  /// Do mais antigo para hoje.
  final List<(DateTime, double)> dias;

  static const _nomes = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];

  @override
  Widget build(BuildContext context) {
    final maior = dias.fold(0.0, (m, d) => max(m, d.$2));
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        color: AppCores.preto,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(flex: 3, child: _valor('Faturamento hoje', hoje, 26)),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: _valor('Faturamento total', total, 18)),
            ],
          ),
          const SizedBox(height: 16),
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.1,
            child: SizedBox(
              height: 78,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (i, (dia, valor)) in dias.indexed)
                    Expanded(
                      child: Tooltip(
                        triggerMode: TooltipTriggerMode.tap,
                        message: CurrencyFormatter.format(valor),
                        child: _barra(
                          i == dias.length - 1
                              ? 'hoje'
                              : _nomes[dia.weekday - 1],
                          maior == 0 ? 0 : valor / maior,
                          i == dias.length - 1,
                          i,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _valor(String nome, double valor, double tamanho) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(nome, style: AppTexto.corpo(12, cor: Colors.white70)),
      const SizedBox(height: 2),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: PrecoAnimado(
          valor,
          style: AppTexto.titulo(tamanho, cor: AppCores.verdeClaro),
        ),
      ),
    ],
  );

  Widget _barra(String nome, double parte, bool hoje, int i) => Column(
    mainAxisAlignment: MainAxisAlignment.end,
    children: [
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: parte),
        duration: Duration(milliseconds: 500 + 70 * i),
        curve: Curves.easeOutBack,
        builder: (_, p, _) => Container(
          height: 4 + 52 * max(p, 0),
          margin: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: hoje ? AppCores.verdeClaro : const Color(0xFF6E6E6E),
            borderRadius: BorderRadius.circular(5),
          ),
        ),
      ),
      const SizedBox(height: 5),
      Text(
        nome,
        maxLines: 1,
        style: AppTexto.corpo(
          11,
          cor: hoje ? Colors.white : Colors.white70,
          peso: hoje ? FontWeight.w700 : FontWeight.w400,
          altura: 1.1,
        ),
      ),
    ],
  );
}

/// Quadro com um número do resumo.
class CartaoNumero extends StatelessWidget {
  const CartaoNumero({
    super.key,
    required this.titulo,
    required this.valor,
    required this.icone,
    required this.cor,
    this.aoTocar,
  });

  final String titulo;
  final Widget valor;
  final IconData icone;
  final Color cor;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) => Toque(
    escala: aoTocar == null ? 1 : .975,
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppCores.linha),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: aoTocar,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: cor.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icone, color: cor, size: 19),
              ),
              const SizedBox(height: 10),
              FittedBox(fit: BoxFit.scaleDown, child: valor),
              const SizedBox(height: 2),
              Text(
                titulo,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTexto.corpo(12, cor: AppCores.apoio, altura: 1.2),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Pedidos por situação: uma barra repartida e os números embaixo.
class ResumoSituacoes extends StatelessWidget {
  const ResumoSituacoes({super.key, required this.partes});

  final List<(String, int, Color)> partes;

  @override
  Widget build(BuildContext context) {
    final cheias = partes.where((p) => p.$2 > 0).toList();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.linha),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Resumo por status', style: AppTexto.titulo(15)),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 12,
              child: cheias.isEmpty
                  ? const ColoredBox(
                      color: AppCores.cinza,
                      child: SizedBox.expand(),
                    )
                  : Row(
                      children: [
                        for (final (i, p) in cheias.indexed) ...[
                          if (i > 0) const SizedBox(width: 2),
                          Expanded(
                            flex: p.$2,
                            child: ColoredBox(
                              color: p.$3,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (final (nome, quantos, cor) in partes)
                Expanded(
                  child: Column(
                    children: [
                      NumeroAnimado(
                        quantos,
                        style: AppTexto.titulo(20, cor: cor),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          nome,
                          style: AppTexto.corpo(12, cor: AppCores.apoio),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class AcaoRapida extends StatelessWidget {
  const AcaoRapida({
    super.key,
    required this.texto,
    required this.icone,
    required this.cor,
    required this.aoTocar,
  });

  final String texto;
  final IconData icone;
  final Color cor;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => Toque(
    child: Material(
      color: AppCores.cinza,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: aoTocar,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
                child: Icon(icone, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  texto,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTexto.corpo(
                    14,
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
  );
}

/// Pílula de situação, com a cor e o ícone dela.
class PilulaAdmin extends StatelessWidget {
  const PilulaAdmin(this.texto, {super.key, required this.cor, this.icone});

  final String texto;
  final Color cor;
  final IconData? icone;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(icone == null ? 10 : 7, 4, 10, 4),
    decoration: BoxDecoration(
      color: cor.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icone != null) ...[
          Icon(icone, color: cor, size: 15),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            texto,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTexto.corpo(
              12,
              cor: cor,
              peso: FontWeight.w700,
              altura: 1.1,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Filtro em pílula com a quantidade ao lado.
class FiltroAdmin extends StatelessWidget {
  const FiltroAdmin({
    super.key,
    required this.texto,
    required this.quantos,
    required this.icone,
    required this.marcado,
    required this.aoTocar,
    this.cor = AppCores.preto,
  });

  final String texto;
  final int quantos;
  final IconData icone;
  final bool marcado;
  final VoidCallback aoTocar;
  final Color cor;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: marcado,
    child: Toque(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        decoration: BoxDecoration(
          color: marcado ? AppCores.preto : AppCores.cinza,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: aoTocar,
            borderRadius: BorderRadius.circular(22),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icone, size: 17, color: marcado ? Colors.white : cor),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      texto,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTexto.corpo(
                        13,
                        cor: marcado ? Colors.white : AppCores.preto,
                        peso: FontWeight.w600,
                        altura: 1.15,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$quantos',
                    style: AppTexto.corpo(
                      12,
                      cor: marcado ? Colors.white70 : AppCores.apoio,
                      peso: FontWeight.w700,
                      altura: 1.15,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Lista vazia que ainda deixa puxar para atualizar.
class VazioAdmin extends StatelessWidget {
  const VazioAdmin({super.key, required this.titulo, required this.texto});

  final String titulo;
  final String texto;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    physics: const AlwaysScrollableScrollPhysics(),
    slivers: [
      SliverFillRemaining(
        hasScrollBody: false,
        child: AvisoAdmin(titulo: titulo, texto: texto),
      ),
    ],
  );
}

class AvisoAdmin extends StatelessWidget {
  const AvisoAdmin({super.key, required this.titulo, required this.texto});

  final String titulo;
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(28, 24, 28, 90),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Kombi(largura: 140, rodando: false),
        Container(height: 3, width: 180, color: AppCores.preto),
        const SizedBox(height: 18),
        Text(titulo, textAlign: TextAlign.center, style: AppTexto.titulo(17)),
        const SizedBox(height: 6),
        Text(
          texto,
          textAlign: TextAlign.center,
          style: AppTexto.corpo(14, cor: AppCores.apoio),
        ),
      ],
    ),
  );
}
