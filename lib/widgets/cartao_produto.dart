import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/constants.dart';
import '../utils/product_variant_utils.dart';
import 'category_icon_widget.dart';
import 'product_image_viewer.dart';

/// Preço que aparece no cartão: menor tamanho disponível e o desconto, se houver.
class PrecoProduto {
  const PrecoProduto({this.atual, this.anterior, this.varios = false});

  factory PrecoProduto.de(Map<String, dynamic> produto) {
    final tamanhos = ProductVariantUtils.extractSizes(produto['tamanhos']);
    final anterior = ProductVariantUtils.toDouble(produto['preco_anterior']);
    double? atual;
    if (tamanhos.isEmpty) {
      atual = ProductVariantUtils.toDouble(produto['preco']);
    } else {
      for (final t in tamanhos) {
        final p = ProductVariantUtils.toDouble(t['preco']) ?? 0;
        if (p > 0 && (atual == null || p < atual)) atual = p;
      }
    }
    return PrecoProduto(
      atual: atual,
      anterior: atual != null && anterior != null && anterior > atual
          ? anterior
          : null,
      varios: tamanhos.length > 1,
    );
  }

  final double? atual;
  final double? anterior;
  final bool varios;

  int? get desconto => anterior == null || atual == null
      ? null
      : ((anterior! - atual!) / anterior! * 100).toInt();
}

enum FormatoCartao { grade, destaque }

/// Cartão de produto usado em todas as vitrines do app. Só desenha: quem usa
/// decide o que cada toque faz.
class CartaoProduto extends StatelessWidget {
  const CartaoProduto({
    super.key,
    required this.produto,
    required this.aoAbrir,
    this.aoSegurar,
    this.aoComprar,
    this.aoCarrinho,
    this.aoFavoritar,
    this.favorito = false,
    this.formato = FormatoCartao.grade,
    this.rotuloComprar = 'Comprar',
  });

  final Map<String, dynamic> produto;
  final VoidCallback aoAbrir;
  final VoidCallback? aoSegurar;
  final VoidCallback? aoComprar;
  final VoidCallback? aoCarrinho;
  final VoidCallback? aoFavoritar;
  final bool favorito;
  final FormatoCartao formato;
  final String rotuloComprar;

  static const _cinza = <double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0,
  ];

  /// Altura do cartão de grade para uma largura, já com o texto ampliado.
  static double alturaGrade(BuildContext context, double largura) {
    final texto = MediaQuery.textScalerOf(context).scale(100) / 100;
    return (largura - 16) * .84 + 90 + 96 * texto;
  }

  static double alturaDestaque(BuildContext context) {
    final texto = MediaQuery.textScalerOf(context).scale(100) / 100;
    return 176 + 88 + 74 * texto;
  }

  bool get _disponivel => produto['ativo'] != false;

  @override
  Widget build(BuildContext context) {
    final cartao = Material(
      color: AppCores.cartao,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: const BorderSide(color: AppCores.linha),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: aoAbrir,
        onLongPress: aoSegurar,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: formato == FormatoCartao.destaque ? _destaque() : _grade(),
        ),
      ),
    );
    if (_disponivel) return cartao;
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix(_cinza),
      child: Opacity(opacity: .8, child: cartao),
    );
  }

  Widget _grade() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: _foto()),
      const SizedBox(height: 10),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _nome(15, linhas: 2, reserva: true),
            const SizedBox(height: 3),
            _sabores(),
            const SizedBox(height: 5),
            _preco(21),
          ],
        ),
      ),
      const SizedBox(height: 9),
      _acoes(),
    ],
  );

  Widget _destaque() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: _foto()),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              produto['nome']?.toString() ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTexto.titulo(20).copyWith(decoration: _risco),
            ),
            const SizedBox(height: 4),
            _sabores(),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 6),
              child: _preco(25),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(width: 172, child: _acoes()),
        ],
      ),
    ],
  );

  TextDecoration get _risco =>
      _disponivel ? TextDecoration.none : TextDecoration.lineThrough;

  Widget _nome(double tamanho, {required int linhas, bool reserva = false}) {
    final estilo = AppTexto.corpo(
      tamanho,
      peso: FontWeight.w700,
      altura: 1.2,
    ).copyWith(decoration: _risco);
    final nome = Text(
      produto['nome']?.toString() ?? 'Produto sem nome',
      maxLines: linhas,
      overflow: TextOverflow.ellipsis,
      style: estilo,
    );
    if (!reserva) return nome;
    // Segura a altura de duas linhas para os preços ficarem alinhados.
    return Stack(
      children: [
        ExcludeSemantics(
          child: Opacity(opacity: 0, child: Text('\n', style: estilo)),
        ),
        nome,
      ],
    );
  }

  Widget _sabores() {
    final n = ProductVariantUtils.extractFlavors(produto['sabores']).length;
    final categoria = produto['categoria_nome']?.toString() ?? '';
    return Text(
      n > 1 ? ProductVariantUtils.flavorCountLabel(n) : categoria,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTexto.corpo(
        13,
        cor: n > 1 ? Paleta.caramelo : AppCores.apoio,
        peso: n > 1 ? FontWeight.w700 : FontWeight.w500,
        altura: 1.2,
      ),
    );
  }

  Widget _preco(double tamanho) {
    final preco = PrecoProduto.de(produto);
    if (preco.atual == null) {
      return Text(
        'Sem preço',
        style: AppTexto.corpo(15, cor: AppCores.apoio, peso: FontWeight.w700),
      );
    }
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (preco.varios)
            Padding(
              padding: const EdgeInsets.only(right: 5, bottom: 2),
              child: Text(
                'a partir de',
                style: AppTexto.corpo(12.5, cor: AppCores.apoio, altura: 1),
              ),
            ),
          Text(
            CurrencyFormatter.format(preco.atual),
            style: AppTexto.titulo(
              tamanho,
              cor: preco.desconto == null ? AppCores.cafe : AppCores.goiaba,
            ),
          ),
          if (preco.anterior != null)
            Padding(
              padding: const EdgeInsets.only(left: 7, bottom: 2),
              child: Text(
                CurrencyFormatter.format(preco.anterior),
                style: AppTexto.corpo(
                  13,
                  cor: AppCores.apoio,
                  altura: 1,
                ).copyWith(decoration: TextDecoration.lineThrough),
              ),
            ),
        ],
      ),
    );
  }

  Widget _foto() {
    final fotos = ProductVariantUtils.productImages(produto);
    final desconto = PrecoProduto.de(produto).desconto;
    final etiqueta = !_disponivel
        ? 'Indisponível'
        : desconto != null && desconto > 0
        ? '-$desconto%'
        : produto['novidade'] == true
        ? 'Novo'
        : produto['mais_vendido'] == true
        ? 'Mais vendido'
        : null;
    final semFoto = SemFoto(produto: produto);

    return Stack(
      fit: StackFit.expand,
      children: [
        ProductPhotoTap(
          images: fotos,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(19),
            child: fotos.isEmpty
                ? semFoto
                : Image.network(
                    fotos.first,
                    fit: BoxFit.cover,
                    cacheWidth: formato == FormatoCartao.destaque ? 960 : 560,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, _, _) => semFoto,
                    frameBuilder: (_, filho, quadro, imediato) => imediato
                        ? filho
                        : ColoredBox(
                            color: Paleta.po[100]!,
                            child: AnimatedOpacity(
                              opacity: quadro == null ? 0 : 1,
                              duration: const Duration(milliseconds: 320),
                              child: filho,
                            ),
                          ),
                  ),
          ),
        ),
        if (etiqueta != null)
          Positioned(
            left: 8,
            top: 8,
            right: aoFavoritar != null ? 52 : 8,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Etiqueta(
                  etiqueta,
                  fundo: desconto != null ? AppCores.goiaba : AppCores.amarelo,
                  cor: desconto != null ? Colors.white : AppCores.cafe,
                ),
              ),
            ),
          ),
        if (aoFavoritar != null)
          Positioned(
            right: 2,
            top: 2,
            child: BotaoFavorito(favorito: favorito, aoTocar: aoFavoritar!),
          ),
      ],
    );
  }

  Widget _acoes() => Row(
    children: [
      if (aoComprar != null)
        Expanded(
          child: SizedBox(
            height: 44,
            child: ElevatedButton(
              onPressed: aoComprar,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppCores.amarelo,
                foregroundColor: AppCores.cafe,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                textStyle: AppTexto.corpo(15, peso: FontWeight.w800),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(rotuloComprar),
              ),
            ),
          ),
        ),
      if (aoComprar != null && aoCarrinho != null) const SizedBox(width: 6),
      if (aoCarrinho != null)
        SizedBox(
          width: 46,
          height: 44,
          child: IconButton(
            tooltip: 'Adicionar ao carrinho',
            onPressed: aoCarrinho,
            style: IconButton.styleFrom(
              backgroundColor: AppCores.cafe,
              foregroundColor: AppCores.amarelo,
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            icon: const Icon(Icons.add_shopping_cart_rounded, size: 20),
          ),
        ),
    ],
  );
}

/// Quadro amarelo com o ícone da categoria, para produto ainda sem foto.
class SemFoto extends StatelessWidget {
  const SemFoto({super.key, required this.produto, this.icone = 58});

  final Map<String, dynamic> produto;
  final double icone;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppCores.amareloClaro,
    child: Center(
      child: CategoryIconWidget(
        icone: produto['categoria_icone']?.toString() ?? '🍰',
        categoryName: produto['categoria_nome']?.toString(),
        size: icone,
      ),
    ),
  );
}

class Etiqueta extends StatelessWidget {
  const Etiqueta(
    this.texto, {
    super.key,
    this.fundo = AppCores.amarelo,
    this.cor = AppCores.cafe,
  });

  final String texto;
  final Color fundo;
  final Color cor;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: fundo,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      texto,
      style: AppTexto.corpo(12.5, cor: cor, peso: FontWeight.w800, altura: 1),
    ),
  );
}

class BotaoFavorito extends StatelessWidget {
  const BotaoFavorito({
    super.key,
    required this.favorito,
    required this.aoTocar,
  });

  final bool favorito;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: favorito ? 'Tirar dos favoritos' : 'Favoritar',
    onPressed: aoTocar,
    style: IconButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: favorito ? AppCores.goiaba : AppCores.cafe,
      fixedSize: const Size(36, 36),
      minimumSize: const Size(36, 36),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.padded,
    ),
    icon: AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      transitionBuilder: (filho, a) => ScaleTransition(scale: a, child: filho),
      child: Icon(
        favorito ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        key: ValueKey(favorito),
        size: 20,
      ),
    ),
  );
}

/// Título de seção com um atalho opcional à direita.
class TituloSecao extends StatelessWidget {
  const TituloSecao(this.texto, {super.key, this.direita});

  final String texto;
  final Widget? direita;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 16, 12),
    child: Row(
      children: [
        Expanded(child: Text(texto, style: AppTexto.titulo(23))),
        ?direita,
      ],
    ),
  );
}
