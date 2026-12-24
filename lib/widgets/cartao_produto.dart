import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/constants.dart';
import '../utils/product_variant_utils.dart';
import 'category_icon_widget.dart';
import 'efeitos.dart';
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

/// Etiquetas do produto, cada uma com a sua cor e o seu ícone.
enum TipoEtiqueta {
  indisponivel('Indisponível', Icons.block_rounded, AppCores.apoio),
  desconto('OFERTA', Icons.sell_rounded, AppCores.vermelho),
  maisVendido(
    'Mais vendido',
    Icons.local_fire_department_rounded,
    AppCores.laranja,
  ),
  novo('Novo', Icons.auto_awesome_rounded, AppCores.azul);

  const TipoEtiqueta(this.texto, this.icone, this.cor);

  final String texto;
  final IconData icone;
  final Color cor;

  static List<TipoEtiqueta> de(Map<String, dynamic> produto) => [
    if (produto['ativo'] == false) indisponivel,
    if ((PrecoProduto.de(produto).desconto ?? 0) > 0) desconto,
    if (produto['mais_vendido'] == true) maisVendido,
    if (produto['novidade'] == true) novo,
  ];
}

/// [lista] ocupa a linha inteira do cardápio; [destaque] vai nas faixas que
/// correm para o lado.
enum FormatoCartao { lista, destaque }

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
    this.formato = FormatoCartao.lista,
    this.rotuloComprar = 'Comprar',
    this.iconeComprar = Icons.shopping_bag,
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
  final IconData iconeComprar;

  static const _cinza = <double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0,
  ];

  /// Altura do cartão de destaque, já com o texto ampliado.
  static double alturaDestaque(BuildContext context) {
    final texto = MediaQuery.textScalerOf(context).scale(100) / 100;
    return 138 + 80 + 90 * texto;
  }

  bool get _disponivel => produto['ativo'] != false;
  bool get _coracaoNaFoto =>
      aoFavoritar != null && formato == FormatoCartao.destaque;

  @override
  Widget build(BuildContext context) {
    final cartao = Material(
      color: AppCores.cartao,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppCores.linha),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: aoAbrir,
        onLongPress: aoSegurar,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: formato == FormatoCartao.destaque ? _destaque() : _lista(),
        ),
      ),
    );
    if (_disponivel) return Toque(child: cartao);
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix(_cinza),
      child: Opacity(opacity: .8, child: cartao),
    );
  }

  Widget _lista() => Column(
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox.square(dimension: 108, child: _foto()),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_etiquetas.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Wrap(
                                  spacing: 5,
                                  runSpacing: 5,
                                  children: _etiquetas,
                                ),
                              ),
                            _nome(linhas: 3),
                            const SizedBox(height: 4),
                            _sabores(),
                          ],
                        ),
                      ),
                    ),
                    if (aoFavoritar != null)
                      BotaoFavorito(favorito: favorito, aoTocar: aoFavoritar!),
                  ],
                ),
                _descricao(linhas: 3),
                const SizedBox(height: 6),
                _preco(18),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      _acoes(),
    ],
  );

  Widget _destaque() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: _foto()),
      const SizedBox(height: 8),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _nome(linhas: 1),
            const SizedBox(height: 4),
            _sabores(),
            _descricao(linhas: 2),
            const SizedBox(height: 4),
            _preco(18),
          ],
        ),
      ),
      const SizedBox(height: 8),
      _acoes(),
    ],
  );

  List<Widget> get _etiquetas {
    final desconto = PrecoProduto.de(produto).desconto;
    return [
      for (final tipo in TipoEtiqueta.de(produto))
        Etiqueta.tipo(
          tipo,
          texto: tipo == TipoEtiqueta.desconto ? '$desconto% OFF' : null,
        ),
    ];
  }

  TextDecoration get _risco =>
      _disponivel ? TextDecoration.none : TextDecoration.lineThrough;

  Widget _nome({required int linhas}) => Text(
    produto['nome']?.toString() ?? 'Produto sem nome',
    maxLines: linhas,
    overflow: TextOverflow.ellipsis,
    style: AppTexto.titulo(16).copyWith(decoration: _risco),
  );

  Widget _descricao({required int linhas}) {
    final texto = produto['descricao']?.toString().trim() ?? '';
    if (texto.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        texto,
        maxLines: linhas,
        overflow: TextOverflow.ellipsis,
        style: AppTexto.corpo(12, cor: AppCores.apoio),
      ),
    );
  }

  /// Categoria e quantidade de sabores; o que não couber ao lado vai para a
  /// linha de baixo.
  Widget _sabores() => CategoriaESabores(
    categoria: produto['categoria_nome']?.toString() ?? '',
    icone: produto['categoria_icone']?.toString() ?? '🍰',
    sabores: ProductVariantUtils.extractFlavors(produto['sabores']).length,
  );

  Widget _preco(double tamanho) {
    final preco = PrecoProduto.de(produto);
    if (preco.atual == null) {
      return Text(
        'Sem preço',
        style: AppTexto.corpo(14, cor: AppCores.apoio, peso: FontWeight.w600),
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
                style: AppTexto.corpo(11, cor: AppCores.apoio, altura: 1),
              ),
            ),
          Text(
            CurrencyFormatter.format(preco.atual),
            style: AppTexto.titulo(tamanho, cor: AppCores.verde),
          ),
          if (preco.anterior != null)
            Padding(
              padding: const EdgeInsets.only(left: 7, bottom: 2),
              child: Text(
                CurrencyFormatter.format(preco.anterior),
                style: AppTexto.corpo(
                  12,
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
    final semFoto = SemFoto(produto: produto);

    return Stack(
      fit: StackFit.expand,
      children: [
        ProductPhotoTap(
          images: fotos,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: fotos.isEmpty
                ? semFoto
                : Image.network(
                    fotos.first,
                    fit: BoxFit.cover,
                    cacheWidth: formato == FormatoCartao.destaque ? 960 : 480,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, _, _) => semFoto,
                    frameBuilder: (_, filho, quadro, imediato) => imediato
                        ? filho
                        : ColoredBox(
                            color: Colors.grey[100]!,
                            child: AnimatedOpacity(
                              opacity: quadro == null ? 0 : 1,
                              duration: const Duration(milliseconds: 320),
                              child: filho,
                            ),
                          ),
                  ),
          ),
        ),
        if (formato == FormatoCartao.destaque)
          Positioned(
            left: 6,
            top: 6,
            right: _coracaoNaFoto ? 44 : 6,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final etiqueta in _etiquetas)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: FittedBox(fit: BoxFit.scaleDown, child: etiqueta),
                  ),
              ],
            ),
          ),
        if (_coracaoNaFoto)
          Positioned(
            right: 2,
            top: 2,
            child: BotaoFavorito(favorito: favorito, aoTocar: aoFavoritar!),
          ),
      ],
    );
  }

  Widget _acoes() {
    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final texto = AppTexto.corpo(12, peso: FontWeight.w700);
    const respiro = EdgeInsets.symmetric(horizontal: 6);
    Widget rotulo(IconData icone, String texto) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 16),
          const SizedBox(width: 6),
          Text(texto),
        ],
      ),
    );

    return SizedBox(
      height: 36,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (aoComprar != null)
            Expanded(
              child: ElevatedButton(
                onPressed: aoComprar,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppCores.preto,
                  foregroundColor: Colors.white,
                  padding: respiro,
                  shape: forma,
                  textStyle: texto,
                ),
                child: rotulo(iconeComprar, rotuloComprar),
              ),
            ),
          if (aoComprar != null && aoCarrinho != null) const SizedBox(width: 8),
          if (aoCarrinho != null)
            formato == FormatoCartao.lista
                ? Expanded(
                    child: OutlinedButton(
                      onPressed: aoCarrinho,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: AppCores.preto),
                        padding: respiro,
                        shape: forma,
                        textStyle: texto,
                      ),
                      child: rotulo(
                        Icons.add_shopping_cart_rounded,
                        'Carrinho',
                      ),
                    ),
                  )
                : SizedBox(
                    width: 42,
                    child: IconButton(
                      tooltip: 'Adicionar ao carrinho',
                      onPressed: aoCarrinho,
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppCores.preto,
                        side: const BorderSide(color: AppCores.preto),
                        padding: EdgeInsets.zero,
                        shape: forma,
                      ),
                      icon: const Icon(
                        Icons.add_shopping_cart_rounded,
                        size: 17,
                      ),
                    ),
                  ),
        ],
      ),
    );
  }
}

/// Quadro cinza com o ícone da categoria, para produto ainda sem foto.
class SemFoto extends StatelessWidget {
  const SemFoto({super.key, required this.produto, this.icone = 58});

  final Map<String, dynamic> produto;
  final double icone;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppCores.cinza,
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
    this.icone,
    this.fundo = AppCores.preto,
    this.cor = Colors.white,
  });

  Etiqueta.tipo(TipoEtiqueta tipo, {super.key, String? texto})
    : texto = texto ?? tipo.texto,
      icone = tipo.icone,
      fundo = tipo.cor,
      cor = Colors.white;

  const Etiqueta.sabores(int quantos, {super.key})
    : texto = '$quantos sabores',
      icone = Icons.local_dining_rounded,
      fundo = AppCores.roxo,
      cor = Colors.white;

  const Etiqueta.sabor(String nome, {super.key})
    : texto = 'Sabor: $nome',
      icone = Icons.local_dining_rounded,
      fundo = AppCores.roxoClaro,
      cor = AppCores.roxo;

  final String texto;
  final IconData? icone;
  final Color fundo;
  final Color cor;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(icone == null ? 8 : 6, 4, 8, 4),
    decoration: BoxDecoration(
      color: fundo,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icone != null) ...[
          Icon(icone, size: 13, color: cor),
          const SizedBox(width: 3),
        ],
        Flexible(
          child: Text(
            texto,
            style: AppTexto.corpo(
              11,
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

/// Categoria do produto com a etiqueta de sabores, quando há mais de um.
class CategoriaESabores extends StatelessWidget {
  const CategoriaESabores({
    super.key,
    required this.categoria,
    required this.icone,
    required this.sabores,
  });

  final String categoria;
  final String icone;
  final int sabores;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 5,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      if (categoria.isNotEmpty)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CategoryIconWidget(icone: icone, categoryName: categoria, size: 14),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                categoria,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTexto.corpo(12, peso: FontWeight.w500, altura: 1.2),
              ),
            ),
          ],
        ),
      if (sabores > 1) Etiqueta.sabores(sabores),
    ],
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
      foregroundColor: favorito ? AppCores.vermelho : AppCores.preto,
      fixedSize: const Size(32, 32),
      minimumSize: const Size(32, 32),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.padded,
    ),
    icon: AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      transitionBuilder: (filho, a) => ScaleTransition(scale: a, child: filho),
      child: Icon(
        favorito ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        key: ValueKey(favorito),
        size: 18,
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
        Expanded(child: Text(texto, style: AppTexto.titulo(20))),
        ?direita,
      ],
    ),
  );
}
