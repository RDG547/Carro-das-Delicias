import '../widgets/efeitos.dart';
import '../widgets/product_image_viewer.dart';
import '../utils/product_links.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/cart_service.dart';
import '../services/catalog_sync_service.dart';
import '../services/app_settings_service.dart';
import '../providers/admin_status_provider.dart';
import '../services/favorites_service.dart';
import '../utils/constants.dart';
import '../utils/app_snackbar.dart';
import '../utils/product_action_helper.dart';
import '../utils/product_variant_utils.dart';
import '../widgets/favorite_heart_animation.dart';
import '../widgets/adaptive_dropdown_menu.dart';
import '../widgets/cartao_produto.dart';
import '../widgets/category_icon_widget.dart';
import '../widgets/flavor_icon_widget.dart';
import '../widgets/scroll_down_indicator.dart';
import '../theme/app_theme.dart';

class ProductDetailScreen extends StatefulWidget {
  final Map<String, dynamic> produto;

  const ProductDetailScreen({super.key, required this.produto});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  int _quantidade = 1;
  final _cartService = CartService();
  final _favoritesService = FavoritesService();
  final _observacoesController = TextEditingController();
  static const int _imageCarouselInitialPage = 10000;
  late final PageController _pageController;
  final ScrollController _scrollController = ScrollController();
  int _currentImageIndex = 0;
  bool _showScrollIndicator = true;
  bool _isScrollIndicatorAnimating = false;
  bool _keyboardVisible = false;
  late final AnimationController _scrollIndicatorController;
  late Map<String, dynamic> _produto;
  bool _refreshingProduct = false;
  bool _refreshAgain = false;
  Timer? _similarProductsRefreshDebounce;
  late final VoidCallback _catalogSyncListener;
  bool _hasScrolledDown = false;
  // Tamanho selecionado (para produtos com múltiplos tamanhos)
  Map<String, dynamic>? _selectedSize;
  Map<String, dynamic>? _selectedFlavor;

  // Cache de produtos semelhantes para evitar recarregar
  List<Map<String, dynamic>>? _cachedSimilarProducts;

  @override
  void initState() {
    super.initState();
    _produto = Map<String, dynamic>.from(widget.produto);
    WidgetsBinding.instance.addObserver(this);
    _keyboardVisible = _isKeyboardVisibleFromWindow();
    _scrollIndicatorController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _scrollController.addListener(() {
      if (_scrollController.offset > 50 && !_hasScrolledDown) {
        _hasScrolledDown = true;
      }
      if (_scrollController.offset > 50 && _showScrollIndicator) {
        _hideScrollIndicator();
      }
    });
    // Se o produto tem tamanhos, selecionar o primeiro por padrão
    final tamanhos = ProductVariantUtils.extractSizes(_produto['tamanhos']);
    if (tamanhos.isNotEmpty) {
      _selectedSize = tamanhos.first;
    }
    final sabores = ProductVariantUtils.extractFlavors(_produto['sabores']);
    if (sabores.isNotEmpty) {
      _selectedFlavor = sabores.first;
    }
    _pageController = PageController(
      initialPage: _alignedImagePage(
        ProductVariantUtils.productImages(
          _produto,
          selectedFlavor: _selectedFlavor,
        ).length,
      ),
    );
    _favoritesService.addListener(_onFavoritesChanged);
    _favoritesService.loadFavorites();
    _catalogSyncListener = () {
      _scheduleSimilarProductsRefresh();
    };
    CatalogSyncService.instance.addListener(_catalogSyncListener);
    CatalogSyncService.instance.start();
    AppSettingsService.showProductsWithoutPhotos.addListener(
      _catalogSyncListener,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduleScrollIndicatorAvailabilityChecks();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _favoritesService.removeListener(_onFavoritesChanged);
    CatalogSyncService.instance.removeListener(_catalogSyncListener);
    _similarProductsRefreshDebounce?.cancel();
    AppSettingsService.showProductsWithoutPhotos.removeListener(
      _catalogSyncListener,
    );
    _observacoesController.dispose();
    _pageController.dispose();
    _scrollController.dispose();
    _scrollIndicatorController.dispose();
    super.dispose();
  }

  bool _isKeyboardVisibleFromWindow() {
    return WidgetsBinding.instance.platformDispatcher.views.any(
      (view) => view.viewInsets.bottom > 0,
    );
  }

  @override
  void didChangeMetrics() {
    final keyboardVisible = _isKeyboardVisibleFromWindow();
    if (keyboardVisible == _keyboardVisible || !mounted) return;
    setState(() {
      _keyboardVisible = keyboardVisible;
    });
  }

  void _onFavoritesChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _scheduleSimilarProductsRefresh() {
    _similarProductsRefreshDebounce?.cancel();
    _similarProductsRefreshDebounce = Timer(
      const Duration(milliseconds: 250),
      _refreshProduct,
    );
  }

  Map<String, dynamic>? _updatedSelection(
    List<Map<String, dynamic>> options,
    Map<String, dynamic>? selected,
  ) {
    if (options.isEmpty) return null;
    return options
            .where(
              (option) =>
                  ProductVariantUtils.optionName(option) ==
                  ProductVariantUtils.optionName(selected),
            )
            .firstOrNull ??
        options.first;
  }

  Future<void> _refreshProduct() async {
    if (!mounted) return;
    if (_refreshingProduct) {
      _refreshAgain = true;
      return;
    }
    _refreshingProduct = true;
    try {
      final row = await Supabase.instance.client
          .from('produtos')
          .select('*, categorias:categoria_id(nome, icone)')
          .eq('id', _produto['id'])
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        if (row == null) {
          _produto = {..._produto, 'ativo': false};
        } else {
          _produto = Map<String, dynamic>.from(row);
          final category = row['categorias'];
          if (category is Map) {
            _produto['categoria_nome'] = category['nome'];
            _produto['categoria_icone'] = category['icone'];
          }
          _selectedSize = _updatedSelection(
            ProductVariantUtils.extractSizes(row['tamanhos']),
            _selectedSize,
          );
          _selectedFlavor = _updatedSelection(
            ProductVariantUtils.extractFlavors(row['sabores']),
            _selectedFlavor,
          );
        }
        _cachedSimilarProducts = null;
        _currentImageIndex = 0;
      });
      _scheduleScrollIndicatorAvailabilityChecks();
    } catch (error) {
      debugPrint('Não foi possível atualizar o produto: $error');
    } finally {
      _refreshingProduct = false;
      if (_refreshAgain && mounted) {
        _refreshAgain = false;
        _scheduleSimilarProductsRefresh();
      }
    }
  }

  void _scheduleScrollIndicatorAvailabilityChecks() {
    const delays = [0, 120, 320];
    for (final delay in delays) {
      Future.delayed(Duration(milliseconds: delay), () {
        if (mounted) {
          _updateScrollIndicatorAvailability();
        }
      });
    }
  }

  bool _isFavorite(Map<String, dynamic> produto) {
    return _favoritesService.isFavorite(produto['id'].toString());
  }

  bool _isProductAvailable(Map<String, dynamic> produto) {
    return produto['ativo'] != false &&
        AppSettingsService.isProductVisible(
          produto,
          isAdmin: AdminStatusProvider.of(context)?.isAdmin ?? false,
        );
  }

  void _showUnavailableProductMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Produto indisponível no momento. Aguarde a disponibilidade.',
        ),
        backgroundColor: Colors.orange,
      ),
    );
  }

  void _hideScrollIndicator() {
    if (!_showScrollIndicator) return;

    _scrollIndicatorController.stop(canceled: true);
    _scrollIndicatorController.value = 0;
    setState(() {
      _showScrollIndicator = false;
    });
  }

  void _startScrollIndicatorHint() {
    if (_isScrollIndicatorAnimating ||
        !_showScrollIndicator ||
        _hasScrolledDown) {
      return;
    }

    _isScrollIndicatorAnimating = true;
    unawaited(() async {
      try {
        while (mounted && _showScrollIndicator && !_hasScrolledDown) {
          await _scrollIndicatorController.forward(from: 0).orCancel;
          if (!mounted || !_showScrollIndicator || _hasScrolledDown) {
            break;
          }
          await _scrollIndicatorController.reverse().orCancel;
        }
      } on TickerCanceled {
        // Interrupcao esperada quando o indicador e ocultado.
      } finally {
        _isScrollIndicatorAnimating = false;
        if (mounted) {
          _scrollIndicatorController.value = 0;
        }
      }
    }());
  }

  void _updateScrollIndicatorAvailability() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      if (_hasScrolledDown) return;

      final canScroll = _scrollController.position.maxScrollExtent > 24;
      if (canScroll) {
        if (!_showScrollIndicator) {
          setState(() {
            _showScrollIndicator = true;
          });
        }
        _startScrollIndicatorHint();
      } else if (!canScroll && _showScrollIndicator) {
        _hideScrollIndicator();
      }
    });
  }

  void _showAddedToCartSnackBar(String message) {
    AppSnackBar.showCartAdded(
      context,
      message: message,
      onViewCart: () => Navigator.of(context).pop('go_to_cart'),
      bottomSpacing: 8,
    );
  }

  static int _alignedImagePage(int imageCount, {int imageIndex = 0}) {
    if (imageCount <= 1) return 0;
    final safeIndex = imageIndex.clamp(0, imageCount - 1);
    return _imageCarouselInitialPage -
        (_imageCarouselInitialPage % imageCount) +
        safeIndex;
  }

  Future<void> _toggleFavorite(Map<String, dynamic> produto) async {
    final productId = produto['id'].toString();
    final wasFavorite = _favoritesService.isFavorite(productId);
    final overlay = Overlay.of(context, rootOverlay: true);
    FavoriteHeartAnimation.showWithOverlay(overlay, isFavoriting: !wasFavorite);
    await _favoritesService.toggleFavorite(productId);
    if (mounted) {
      AppSnackBar.showBottom(
        context,
        duration: const Duration(seconds: 2),
        backgroundColor: wasFavorite ? Colors.grey.shade700 : Colors.red,
        bottomSpacing: 8,
        content: Row(
          children: [
            Icon(
              wasFavorite ? Icons.heart_broken : Icons.favorite,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                wasFavorite
                    ? 'Removido dos favoritos'
                    : '${produto['nome']} adicionado aos favoritos!',
              ),
            ),
          ],
        ),
      );
    }
  }

  Widget _botaoFlutuante({
    required IconData icone,
    required String dica,
    required VoidCallback aoTocar,
    Color cor = AppCores.preto,
  }) => Center(
    child: IconButton(
      tooltip: dica,
      onPressed: aoTocar,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: cor,
        fixedSize: const Size(42, 42),
      ),
      icon: Icon(icone, size: 22),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final favorito = _isFavorite(_produto);
    return Scaffold(
      backgroundColor: AppCores.fundo,
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          CustomScrollView(
            controller: _scrollController,
            slivers: [
              // App Bar com imagem do produto
              SliverAppBar(
                expandedHeight: (MediaQuery.sizeOf(context).height * .38).clamp(
                  240.0,
                  360.0,
                ),
                pinned: true,
                leadingWidth: 62,
                flexibleSpace: Stack(
                  fit: StackFit.expand,
                  children: [
                    FlexibleSpaceBar(background: _buildProductImage()),
                    // cobre o fio que sobrava entre a foto e o conteúdo
                    const Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 3,
                      child: ColoredBox(color: AppCores.fundo),
                    ),
                  ],
                ),
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(26),
                  child: Container(
                    height: 27,
                    decoration: const BoxDecoration(
                      color: AppCores.fundo,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(30),
                      ),
                    ),
                  ),
                ),
                leading: _botaoFlutuante(
                  icone: Icons.arrow_back_rounded,
                  dica: 'Voltar',
                  aoTocar: () => Navigator.pop(context),
                ),
                actions: [
                  _botaoFlutuante(
                    icone: favorito
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    dica: favorito ? 'Tirar dos favoritos' : 'Favoritar',
                    cor: favorito ? AppCores.vermelho : AppCores.preto,
                    aoTocar: () => _toggleFavorite(_produto),
                  ),
                  const SizedBox(width: 8),
                  _botaoFlutuante(
                    icone: Icons.share_rounded,
                    dica: 'Compartilhar',
                    aoTocar: _shareProduct,
                  ),
                  const SizedBox(width: 10),
                ],
              ),

              // Conteúdo principal
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (i, bloco) in [
                        _buildProductHeader(),
                        const SizedBox(height: 16),
                        _buildPriceAndQuantity(),
                        const SizedBox(height: 24),
                        _buildSizeSelector(),
                        _buildFlavorSection(),
                        _buildDescription(),
                        const SizedBox(height: 24),
                        _buildItemObservationsField(),
                        const SizedBox(height: 28),
                        _buildSimilarProducts(),
                      ].indexed)
                        Entrada(
                          key: ValueKey('bloco-$i'),
                          atraso: Duration(milliseconds: 90 + 35 * i),
                          child: bloco,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (_showScrollIndicator && !_keyboardVisible)
            Positioned(
              bottom: 16,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: ScrollDownIndicator(
                  animation: _scrollIndicatorController,
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: _keyboardVisible ? null : _buildBottomBar(),
    );
  }

  Widget _buildProductImage() {
    final imagens = ProductVariantUtils.productImages(
      _produto,
      selectedFlavor: _selectedFlavor,
    );

    // Se não houver imagens, mostrar placeholder
    if (imagens.isEmpty) {
      return _buildPlaceholderImage();
    }

    // Se houver apenas uma imagem, mostrar diretamente
    if (imagens.length == 1) {
      return GestureDetector(
        onTap: () => _showImageFullScreen(imagens),
        child: Container(
          width: double.infinity,
          height: double.infinity,
          color: Colors.grey[100],
          // A foto chega de perto, também ao trocar de sabor.
          child: TweenAnimationBuilder<double>(
            key: ValueKey(imagens[0]),
            tween: Tween(begin: 1.14, end: 1),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeOutCubic,
            builder: (_, escala, foto) => ClipRect(
              child: Transform.scale(scale: escala, child: foto),
            ),
            child: Image.network(
              imagens[0],
              fit: BoxFit.cover,
              cacheWidth: 1200,
              filterQuality: FilterQuality.medium,
              errorBuilder: (context, error, stackTrace) =>
                  _buildPlaceholderImage(),
            ),
          ),
        ),
      );
    }

    // Se houver múltiplas imagens, usar PageView
    final effectiveCurrentImageIndex = _currentImageIndex % imagens.length;
    return Stack(
      children: [
        PageView.builder(
          controller: _pageController,
          onPageChanged: (index) {
            setState(() {
              _currentImageIndex = index % imagens.length;
            });
          },
          itemBuilder: (context, index) {
            final imageIndex = index % imagens.length;
            return GestureDetector(
              onTap: () =>
                  _showImageFullScreen(imagens, initialIndex: imageIndex),
              child: Container(
                width: double.infinity,
                height: double.infinity,
                color: Colors.grey[100],
                child: Image.network(
                  imagens[imageIndex],
                  fit: BoxFit.cover,
                  cacheWidth: 1200,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (context, error, stackTrace) =>
                      _buildPlaceholderImage(),
                ),
              ),
            );
          },
        ),

        // Indicador de página
        Positioned(
          bottom: 40,
          left: 0,
          right: 0,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              imagens.length,
              (index) => Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: effectiveCurrentImageIndex == index
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 4,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPlaceholderImage() => SemFoto(produto: _produto, icone: 120);

  Widget _buildProductHeader() {
    final categoria = _produto['categoria_nome']?.toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (categoria != null)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CategoryIconWidget(
                    icone: _produto['categoria_icone'] ?? '📦',
                    categoryName: categoria,
                    size: 20,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    categoria,
                    style: AppTexto.corpo(
                      14,
                      cor: AppCores.apoio,
                      peso: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            if (_produto['mais_vendido'] == true)
              Etiqueta.tipo(TipoEtiqueta.maisVendido),
            if (_produto['novidade'] == true) Etiqueta.tipo(TipoEtiqueta.novo),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          _produto['nome'] ?? 'Produto sem nome',
          style: AppTexto.titulo(28),
        ),
      ],
    );
  }

  Widget _tituloBloco(String texto) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(texto, style: AppTexto.titulo(20)),
  );

  Widget _opcao({
    required bool selecionada,
    required VoidCallback aoTocar,
    required Widget child,
  }) => Semantics(
    button: true,
    selected: selecionada,
    child: AnimatedScale(
      scale: selecionada ? 1.04 : 1,
      duration: const Duration(milliseconds: 460),
      curve: Curves.elasticOut,
      child: Material(
        color: selecionada ? AppCores.cinza : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: selecionada ? AppCores.preto : AppCores.linha,
            width: selecionada ? 2 : 1.2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            aoTocar();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: child,
          ),
        ),
      ),
    ),
  );

  Widget _buildSizeSelector() {
    final tamanhos = ProductVariantUtils.extractSizes(_produto['tamanhos']);

    // Se não tem tamanhos, não mostrar nada
    if (tamanhos.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _tituloBloco('Escolha o tamanho'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tamanho in tamanhos)
                _opcao(
                  selecionada: _isSameOption(_selectedSize, tamanho),
                  aoTocar: () => setState(() => _selectedSize = tamanho),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tamanho['nome'] ?? '',
                        style: AppTexto.corpo(14, peso: FontWeight.w700),
                      ),
                      Text(
                        CurrencyFormatter.format(
                          ProductVariantUtils.toDouble(tamanho['preco']) ?? 0.0,
                        ),
                        style: AppTexto.corpo(
                          13,
                          cor: AppCores.verde,
                          peso: FontWeight.w600,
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

  void _selectFlavor(Map<String, dynamic> value) {
    setState(() {
      _selectedFlavor = value;
      _currentImageIndex = 0;
    });
    if (_pageController.hasClients) {
      final imageCount = ProductVariantUtils.productImages(
        _produto,
        selectedFlavor: value,
      ).length;
      _pageController.jumpToPage(_alignedImagePage(imageCount));
    }
  }

  Widget _buildFlavorSection() {
    final sabores = ProductVariantUtils.extractFlavors(_produto['sabores']);
    if (sabores.isEmpty) return const SizedBox.shrink();
    final selecionado = _matchingOption(sabores, _selectedFlavor);

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(child: _tituloBloco('Escolha o sabor')),
              if (sabores.length > 1) ...[
                const SizedBox(width: 10),
                Etiqueta.sabores(sabores.length),
              ],
            ],
          ),
          if (sabores.length > 8)
            _buildFlavorSelector(sabores: sabores)
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final sabor in sabores)
                  _opcao(
                    selecionada: _isSameOption(selecionado, sabor),
                    aoTocar: () => _selectFlavor(sabor),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (ProductVariantUtils.optionIcon(sabor)
                            case final icone?) ...[
                          FlavorIconWidget(icon: icone, size: 24),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(
                            ProductVariantUtils.optionName(sabor) ?? 'Sabor',
                            style: AppTexto.corpo(14, peso: FontWeight.w700),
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

  Widget _buildFlavorSelector({required List<Map<String, dynamic>> sabores}) {
    final selectedFlavor = _matchingOption(sabores, _selectedFlavor);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            return AdaptiveDropdownMenu<Map<String, dynamic>>(
              items: sabores,
              selectedItem: selectedFlavor,
              menuWidth: constraints.maxWidth,
              itemHeight: 56,
              maxVisibleItems: 5,
              onSelected: _selectFlavor,
              buttonBuilder: (context, isOpen) =>
                  _buildFlavorMenuField(selectedFlavor, isOpen: isOpen),
              itemBuilder: (context, sabor, isSelected) {
                final nome = ProductVariantUtils.optionName(sabor) ?? 'Sabor';
                final icon = ProductVariantUtils.optionIcon(sabor);
                return Container(
                  color: isSelected ? AppCores.roxoClaro : Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      if (icon != null) ...[
                        FlavorIconWidget(icon: icon, size: 24),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(nome, overflow: TextOverflow.ellipsis),
                      ),
                      if (isSelected)
                        Icon(
                          Icons.check_rounded,
                          color: AppCores.roxo,
                          size: 20,
                        ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }

  Widget _buildFlavorMenuField(
    Map<String, dynamic>? selectedFlavor, {
    bool isOpen = false,
  }) {
    final selectedName =
        ProductVariantUtils.optionName(selectedFlavor) ?? 'Escolha';
    final selectedIcon = ProductVariantUtils.optionIcon(selectedFlavor);

    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.preto, width: 1.5),
      ),
      child: Row(
        children: [
          if (selectedIcon != null) ...[
            FlavorIconWidget(icon: selectedIcon, size: 24),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              selectedName,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, color: AppCores.preto),
            ),
          ),
          Icon(
            isOpen
                ? Icons.keyboard_arrow_up_rounded
                : Icons.keyboard_arrow_down_rounded,
            color: AppCores.apoio,
          ),
        ],
      ),
    );
  }

  Map<String, dynamic>? _matchingOption(
    List<Map<String, dynamic>> options,
    Map<String, dynamic>? selected,
  ) {
    if (options.isEmpty) return null;
    if (selected == null) return options.first;

    for (final option in options) {
      if (_isSameOption(selected, option)) {
        return option;
      }
    }
    return options.first;
  }

  bool _isSameOption(Map<String, dynamic>? a, Map<String, dynamic>? b) {
    if (a == null || b == null) return false;
    final aName = ProductVariantUtils.optionName(a);
    final bName = ProductVariantUtils.optionName(b);
    return aName != null && aName == bName;
  }

  Widget _buildPriceAndQuantity() {
    final preco = PrecoProduto.de(_produto);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (preco.varios && preco.atual != null)
                Text(
                  'A partir de',
                  style: AppTexto.corpo(12, cor: AppCores.apoio),
                ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: preco.atual == null
                    ? Text('Sem preço', style: AppTexto.titulo(22))
                    : PrecoAnimado(
                        preco.atual!,
                        style: AppTexto.titulo(22, cor: AppCores.verde),
                      ),
              ),
              if (preco.anterior != null)
                Row(
                  children: [
                    Text(
                      CurrencyFormatter.format(preco.anterior),
                      style: AppTexto.corpo(
                        13,
                        cor: AppCores.apoio,
                      ).copyWith(decoration: TextDecoration.lineThrough),
                    ),
                    const SizedBox(width: 8),
                    Etiqueta.tipo(
                      TipoEtiqueta.desconto,
                      texto: '${preco.desconto}% OFF',
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        _buildQuantitySelector(),
      ],
    );
  }

  Widget _buildDescription() {
    final description = _produto['descricao']?.toString() ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tituloBloco('Descrição'),
        Text(
          description.isNotEmpty
              ? description
              : 'Este delicioso produto é preparado com ingredientes especiais e muito carinho para proporcionar uma experiência única.',
          style: AppTexto.corpo(16, cor: AppCores.apoio, altura: 1.5),
        ),
      ],
    );
  }

  Widget _buildQuantitySelector() => Semantics(
    label: 'Quantidade: $_quantidade',
    child: Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppCores.linha, width: 1.2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildQuantityButton(
            icon: Icons.remove_rounded,
            tooltip: 'Diminuir quantidade',
            onPressed: _quantidade > 1
                ? () => setState(() => _quantidade--)
                : null,
          ),
          SizedBox(
            width: 42,
            child: Center(
              child: NumeroAnimado(_quantidade, style: AppTexto.titulo(18)),
            ),
          ),
          _buildQuantityButton(
            icon: Icons.add_rounded,
            tooltip: 'Aumentar quantidade',
            onPressed: () => setState(() => _quantidade++),
          ),
        ],
      ),
    ),
  );

  Widget _buildQuantityButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: AppCores.preto,
      foregroundColor: Colors.white,
      disabledBackgroundColor: Colors.grey[200],
      disabledForegroundColor: Colors.grey[500],
      fixedSize: const Size(36, 36),
      minimumSize: const Size(36, 36),
    ),
    icon: Icon(icon, size: 20),
  );

  Widget _buildItemObservationsField() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _tituloBloco('Observações'),
      TextField(
        controller: _observacoesController,
        onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        maxLines: 3,
        decoration: const InputDecoration(
          hintText: 'Escreva uma observação... (opcional)',
        ),
      ),
    ],
  );

  Widget _buildSimilarProducts() {
    final categoriaId = _produto['categoria_id'];
    final produtoAtualId = _produto['id'];

    if (categoriaId == null) {
      return const SizedBox.shrink();
    }

    // Se já carregou produtos, usar cache
    if (_cachedSimilarProducts != null) {
      _scheduleScrollIndicatorAvailabilityChecks();
      return _buildSimilarProductsWidget(_cachedSimilarProducts!);
    }

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _fetchSimilarProducts(categoriaId, produtoAtualId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(20.0),
              child: CircularProgressIndicator(),
            ),
          );
        }

        if (snapshot.hasError) {
          debugPrint(
            'Erro ao carregar produtos semelhantes: ${snapshot.error}',
          );
          return const SizedBox.shrink();
        }

        final produtos = snapshot.data ?? [];
        // Armazenar em cache
        _cachedSimilarProducts = produtos;
        _scheduleScrollIndicatorAvailabilityChecks();

        return _buildSimilarProductsWidget(produtos);
      },
    );
  }

  Widget _buildSimilarProductsWidget(List<Map<String, dynamic>> produtos) {
    if (produtos.isEmpty) return const SizedBox.shrink();

    const largura = 210.0;
    final tela = MediaQuery.sizeOf(context).width;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tituloBloco('Veja também'),
        SizedBox(
          height: CartaoProduto.alturaDestaque(context),
          child: OverflowBox(
            minWidth: tela,
            maxWidth: tela,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: produtos.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) => SizedBox(
                width: largura,
                child: _buildSimilarProductCard(produtos[index]),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<List<Map<String, dynamic>>> _fetchSimilarProducts(
    int categoriaId,
    int produtoAtualId,
  ) async {
    final isAdmin = AdminStatusProvider.of(context)?.isAdmin ?? false;
    try {
      debugPrint('📡 Buscando produtos semelhantes da categoria $categoriaId');
      final supabase = Supabase.instance.client;
      final response = await supabase
          .from('produtos')
          .select('*')
          .eq('categoria_id', categoriaId)
          .neq('id', produtoAtualId)
          .order('updated_at', ascending: false)
          .order('created_at', ascending: false)
          .limit(10);

      final produtos =
          (response as List)
              .cast<Map<String, dynamic>>()
              .where(
                (product) => AppSettingsService.isProductVisible(
                  product,
                  isAdmin: isAdmin,
                ),
              )
              .toList()
            ..sort((a, b) {
              final aPriority = a['ativo'] == false ? 1 : 0;
              final bPriority = b['ativo'] == false ? 1 : 0;
              return aPriority.compareTo(bPriority);
            });
      debugPrint('✅ Encontrados ${produtos.length} produtos semelhantes');
      return produtos;
    } catch (e) {
      debugPrint('❌ Erro ao buscar produtos semelhantes: $e');
    }
    return [];
  }

  Future<void> _openSimilar(Map<String, dynamic> produto) async {
    if (!_isProductAvailable(produto)) {
      _showUnavailableProductMessage();
      return;
    }

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ProductDetailScreen(produto: produto),
      ),
    );
    if (result == 'go_to_cart' && mounted) {
      Navigator.of(context).pop('go_to_cart');
    }
  }

  Future<void> _addSimilarToCart(Map<String, dynamic> produto) async {
    if (!_isProductAvailable(produto)) {
      _showUnavailableProductMessage();
      return;
    }

    try {
      await ProductActionHelper.addToCart(
        context: context,
        cartService: _cartService,
        produto: produto,
        onViewCart: () => Navigator.of(context).pop('go_to_cart'),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao adicionar: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Widget _buildSimilarProductCard(Map<String, dynamic> produto) {
    // São da mesma categoria: aproveita o nome e o ícone já carregados.
    final completo = {
      ...produto,
      'categoria_nome': produto['categoria_nome'] ?? _produto['categoria_nome'],
      'categoria_icone':
          produto['categoria_icone'] ?? _produto['categoria_icone'],
    };
    return CartaoProduto(
      produto: completo,
      aoAbrir: () => _openSimilar(completo),
      aoComprar: () => _addSimilarToCart(completo),
      formato: FormatoCartao.destaque,
      rotuloComprar: 'Adicionar',
      iconeComprar: Icons.add_shopping_cart_rounded,
      favorito: _isFavorite(produto),
      aoFavoritar: () => _toggleFavorite(produto),
    );
  }

  Widget _buildBottomBar() {
    final precoUnitario =
        ProductVariantUtils.toDouble(
          _selectedSize != null ? _selectedSize!['preco'] : _produto['preco'],
        ) ??
        0.0;
    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: AppCores.sombra,
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            SizedBox(
              width: 62,
              height: 52,
              child: IconButton(
                tooltip: 'Adicionar ao carrinho',
                onPressed: _addToCart,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppCores.preto,
                  side: const BorderSide(color: AppCores.preto, width: 1.4),
                  shape: forma,
                ),
                icon: const Icon(Icons.add_shopping_cart_rounded, size: 24),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: _buyNow,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppCores.preto,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    shape: forma,
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.shopping_bag, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'Comprar',
                        style: AppTexto.corpo(
                          16,
                          cor: Colors.white,
                          peso: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: PrecoAnimado(
                            precoUnitario * _quantidade,
                            style: AppTexto.titulo(
                              18,
                              cor: AppCores.verdeClaro,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showImageFullScreen(List<String> imageUrls, {int initialIndex = 0}) {
    showDialog(
      context: context,
      barrierColor: AppCores.preto.withValues(alpha: 0.92),
      builder: (context) => ProductImageViewerDialog(
        imageUrls: imageUrls,
        initialIndex: initialIndex,
      ),
    );
  }

  Future<void> _addToCart() async {
    try {
      if (!_isProductAvailable(_produto)) {
        _showUnavailableProductMessage();
        return;
      }

      final produtoParaCarrinho = ProductVariantUtils.applySelections(
        _produto,
        selectedSize: _selectedSize,
        selectedFlavor: _selectedFlavor,
      );
      if (ProductVariantUtils.toDouble(produtoParaCarrinho['preco']) == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Produto sem preço não pode ser adicionado ao carrinho',
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      await _cartService.addItem(
        produtoParaCarrinho,
        quantidade: _quantidade,
        observacoes: _observacoesController.text,
      );

      if (mounted) {
        final suffix = ProductVariantUtils.selectionSuffix(
          sizeName: ProductVariantUtils.optionName(_selectedSize),
          flavorName: ProductVariantUtils.optionName(_selectedFlavor),
        );
        _showAddedToCartSnackBar(
          '${_produto['nome']}$suffix adicionado ao carrinho!',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao adicionar ao carrinho: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
          ),
        );
      }
    }
  }

  Future<void> _buyNow() async {
    try {
      if (!_isProductAvailable(_produto)) {
        _showUnavailableProductMessage();
        return;
      }

      final produtoParaCarrinho = ProductVariantUtils.applySelections(
        _produto,
        selectedSize: _selectedSize,
        selectedFlavor: _selectedFlavor,
      );
      if (ProductVariantUtils.toDouble(produtoParaCarrinho['preco']) == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Produto sem preço não pode ser comprado'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      // Adiciona ao carrinho com flag isBuyNow = true
      await _cartService.addItem(
        produtoParaCarrinho,
        quantidade: _quantidade,
        observacoes: _observacoesController.text,
        isBuyNow: true,
      );

      if (mounted) {
        // Navega direto para o checkout
        final result = await Navigator.pushNamed(context, '/checkout');

        // Se o usuário voltou do checkout sem finalizar (result == null),
        // remove o item do carrinho
        if (result == null && mounted) {
          await _cartService.clearBuyNowItems();
        }
      }
    } catch (e) {
      debugPrint('Erro ao processar compra: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao processar compra: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _shareProduct() async {
    final produto = _produto;
    final nome = produto['nome'] ?? 'Produto delicioso';
    final precoAtual = ProductVariantUtils.toDouble(produto['preco']);
    final preco = precoAtual != null
        ? CurrencyFormatter.format(precoAtual)
        : 'Consulte o preço';

    // Gerar link do produto para deep linking
    final produtoId = produto['id'] ?? '';
    final deepLink = ProductLinks.forProduct(produtoId).toString();

    final texto =
        '''
🍰 Carro das Delícias 🍰

Confira este delicioso produto:

$nome
💰 $preco

👉 Veja mais detalhes e faça seu pedido:
$deepLink

Entre em contato conosco para fazer seu pedido!
    '''
            .trim();

    final box = context.findRenderObject() as RenderBox?;
    final shareOrigin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    try {
      // Compartilhar usando o sistema nativo (WhatsApp, Facebook, etc.)
      await SharePlus.instance.share(
        ShareParams(
          text: texto,
          subject: 'Produto: $nome',
          sharePositionOrigin: shareOrigin,
        ),
      );
    } catch (e) {
      // Em caso de erro, mostrar mensagem
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao compartilhar: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
