import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/cart_service.dart';
import '../services/catalog_sync_service.dart';
import '../services/favorites_service.dart';
import '../services/main_navigation_service.dart';
import '../screens/cart_screen.dart';
import '../screens/product_detail_screen.dart';
import '../utils/app_snackbar.dart';
import '../utils/product_action_helper.dart';
import 'main_navigation_provider.dart';
import 'cartao_produto.dart';
import 'favorite_heart_animation.dart';
import '../providers/admin_status_provider.dart';
import 'edit_product_dialog.dart';
import '../theme/app_theme.dart';

/// Botão animado com efeito de escala ao pressionar
class AnimatedButton extends StatefulWidget {
  final String text;
  final VoidCallback? onPressed;
  final bool isLoading;
  final Color? backgroundColor;
  final Color? textColor;
  final IconData? icon;

  const AnimatedButton({
    super.key,
    required this.text,
    this.onPressed,
    this.isLoading = false,
    this.backgroundColor,
    this.textColor,
    this.icon,
  });

  @override
  State<AnimatedButton> createState() => _AnimatedButtonState();
}

class _AnimatedButtonState extends State<AnimatedButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 150),
      vsync: this,
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.95,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails details) {
    _controller.forward();
  }

  void _onTapUp(TapUpDetails details) {
    _controller.reverse();
  }

  void _onTapCancel() {
    _controller.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: widget.onPressed != null ? _onTapDown : null,
      onTapUp: widget.onPressed != null ? _onTapUp : null,
      onTapCancel: widget.onPressed != null ? _onTapCancel : null,
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) {
          return Transform.scale(
            scale: _scaleAnimation.value,
            child: SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: widget.isLoading ? null : widget.onPressed,
                style: ElevatedButton.styleFrom(
                  backgroundColor: widget.backgroundColor ?? Paleta.cafe,
                  foregroundColor: widget.textColor ?? Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 2,
                ),
                child: widget.isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.icon != null) ...[
                            Icon(widget.icon),
                            const SizedBox(width: 8),
                          ],
                          Text(
                            widget.text,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Campo de texto animado com validação visual
class AnimatedTextField extends StatefulWidget {
  final TextEditingController controller;
  final String labelText;
  final String? hintText;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String?)? validator;

  const AnimatedTextField({
    super.key,
    required this.controller,
    required this.labelText,
    this.hintText,
    this.prefixIcon,
    this.suffixIcon,
    this.obscureText = false,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.validator,
  });

  @override
  State<AnimatedTextField> createState() => _AnimatedTextFieldState();
}

class _AnimatedTextFieldState extends State<AnimatedTextField>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _focusAnimation;
  final FocusNode _focusNode = FocusNode();
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );
    _focusAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

    _focusNode.addListener(() {
      setState(() {
        _isFocused = _focusNode.hasFocus;
      });
      if (_focusNode.hasFocus) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _focusAnimation,
      builder: (context, child) {
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: Paleta.cafe.withValues(
                  alpha: 0.1 * _focusAnimation.value,
                ),
                blurRadius: 8 * _focusAnimation.value,
                offset: Offset(0, 2 * _focusAnimation.value),
              ),
            ],
          ),
          child: TextFormField(
            controller: widget.controller,
            focusNode: _focusNode,
            obscureText: widget.obscureText,
            keyboardType: widget.keyboardType,
            textCapitalization: widget.textCapitalization,
            inputFormatters: widget.inputFormatters,
            validator: widget.validator,
            decoration: InputDecoration(
              labelText: widget.labelText,
              hintText: widget.hintText,
              prefixIcon: widget.prefixIcon != null
                  ? Icon(
                      widget.prefixIcon,
                      color: _isFocused ? Paleta.cafe : Paleta.po[600],
                    )
                  : null,
              suffixIcon: widget.suffixIcon,
            ),
          ),
        );
      },
    );
  }
}

/// Card animado para exibir produtos
class AnimatedProductCard extends StatefulWidget {
  final Map<String, dynamic> produto;
  final VoidCallback? onTap;
  final VoidCallback? onProductDeleted;
  final bool showAddToCart;
  final bool? isAdmin; // Parâmetro opcional para forçar status de admin

  const AnimatedProductCard({
    super.key,
    required this.produto,
    this.onTap,
    this.onProductDeleted,
    this.showAddToCart = true,
    this.isAdmin,
  });

  @override
  State<AnimatedProductCard> createState() => _AnimatedProductCardState();
}

class _AnimatedProductCardState extends State<AnimatedProductCard> {
  final _cartService = CartService();
  final _favoritesService = FavoritesService();
  bool _isOpeningProductEditor = false;
  bool get _isProductAvailable => widget.produto['ativo'] != false;

  void _showUnavailableProductMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Produto indisponível no momento. Aguarde a disponibilidade.',
        ),
        backgroundColor: Paleta.caramelo,
      ),
    );
  }

  void _openCartPage() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      if (MainNavigationService.navigateToCart()) {
        return;
      }

      final provider = MainNavigationProvider.of(context);
      if (provider?.navigateToPageDirect != null) {
        provider!.navigateToPageDirect!(MainNavigationService.cartPageIndex);
        return;
      }

      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (context) => const CartScreen()));
    });
  }

  Future<void> _buyNow() async {
    try {
      if (!_isProductAvailable) {
        _showUnavailableProductMessage();
        return;
      }

      await ProductActionHelper.buyNow(
        context: context,
        cartService: _cartService,
        produto: widget.produto,
      );
    } catch (e) {
      debugPrint('❌ Erro em _buyNow: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao processar compra: $e'),
            backgroundColor: Paleta.goiaba,
          ),
        );
      }
    }
  }

  Future<void> _addToCart() async {
    if (!_isProductAvailable) {
      _showUnavailableProductMessage();
      return;
    }

    await ProductActionHelper.addToCart(
      context: context,
      cartService: _cartService,
      produto: widget.produto,
      onViewCart: _openCartPage,
      avoidAdminFab: widget.isAdmin == true,
    );
  }

  void _goToProductDetail() async {
    try {
      if (!_isProductAvailable) {
        _showUnavailableProductMessage();
        return;
      }

      debugPrint(
        '🔗 Navegando para detalhes do produto: ${widget.produto['nome']}',
      );
      final result = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ProductDetailScreen(produto: widget.produto),
        ),
      );
      if (result == 'go_to_cart' && mounted) {
        _openCartPage();
      }
    } catch (e) {
      debugPrint('❌ Erro ao navegar para detalhes: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao abrir detalhes do produto: $e'),
            backgroundColor: Paleta.goiaba,
          ),
        );
      }
    }
  }

  Future<void> _showAdminOptions() async {
    final rootContext = Navigator.of(context, rootNavigator: true).context;
    final action = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: Paleta.po[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Text(
                widget.produto['nome'],
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              ListTile(
                leading: const Icon(Icons.edit, color: Paleta.anil),
                title: const Text('Editar Produto'),
                onTap: () {
                  Navigator.pop(context, 'edit');
                },
              ),
              const Divider(),
              ListTile(
                leading: Image.asset(
                  'assets/icons/menu/delete_button.png',
                  width: 24,
                  height: 24,
                  color: Paleta.goiaba,
                ),
                title: const Text('Excluir Produto'),
                onTap: () {
                  Navigator.pop(context, 'delete');
                },
              ),
              const SizedBox(height: 10),
            ],
          ),
        );
      },
    );
    if (action == 'edit' && rootContext.mounted) {
      await _showEditProductDialog(rootContext);
    } else if (action == 'delete' && mounted) {
      await _showDeleteConfirmation();
    }
  }

  Future<void> _showEditProductDialog(BuildContext dialogContext) async {
    if (_isOpeningProductEditor) return;
    _isOpeningProductEditor = true;
    final produto = Map<String, dynamic>.from(widget.produto);
    try {
      // Use the root navigator so refreshing a filtered card cannot close it.
      final response = await Supabase.instance.client
          .from('categorias')
          .select()
          .order('ordem', ascending: true)
          .order('id')
          .timeout(const Duration(seconds: 10));

      final categorias = List<Map<String, dynamic>>.from(response);

      if (!dialogContext.mounted) return;

      await showDialog<void>(
        context: dialogContext,
        useRootNavigator: true,
        builder: (context) => EditProductDialog(
          produto: produto,
          categorias: categorias,
          onProductUpdated: () {
            CatalogSyncService.instance.notifyCatalogChanged();
            // Recarregar a página atual
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Produto atualizado com sucesso!'),
                  backgroundColor: Paleta.folha,
                ),
              );
            }
          },
        ),
      );
    } catch (e) {
      if (dialogContext.mounted) {
        ScaffoldMessenger.of(dialogContext).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível abrir o produto. Tente novamente.'),
            backgroundColor: Paleta.goiaba,
          ),
        );
      }
    } finally {
      _isOpeningProductEditor = false;
    }
  }

  Future<void> _showDeleteConfirmation() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar Exclusão'),
        content: Text(
          'Tem certeza que deseja excluir o produto "${widget.produto['nome']}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/icons/menu/cancel_button.png',
                  width: 18,
                  height: 18,
                ),
                const SizedBox(width: 4),
                const Text('Cancelar'),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Paleta.goiaba,
              foregroundColor: Colors.white,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/icons/menu/delete_button.png',
                  width: 18,
                  height: 18,
                  color: Paleta.cafe,
                ),
                const SizedBox(width: 4),
                const Text('Excluir'),
              ],
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _deleteProduct();
    }
  }

  // Verifica se o erro é de conexão de rede
  bool _isConnectionError(dynamic error) {
    if (error == null) return false;
    final errorString = error.toString().toLowerCase();
    return errorString.contains('socketexception') ||
        errorString.contains('no route to host') ||
        errorString.contains('connection refused') ||
        errorString.contains('connection timed out') ||
        errorString.contains('failed host lookup') ||
        errorString.contains('network is unreachable') ||
        errorString.contains('errno = 113') ||
        errorString.contains('errno = 111') ||
        errorString.contains('clientexception');
  }

  void _showConnectionErrorSnackbar() {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              Icon(Icons.wifi_off, color: Colors.white),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Sem conexão com o servidor. Verifique sua internet.',
                ),
              ),
            ],
          ),
          backgroundColor: Paleta.caramelo,
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

  Future<void> _deleteProduct() async {
    try {
      await Supabase.instance.client
          .from('produtos')
          .delete()
          .eq('id', widget.produto['id']);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Produto excluído com sucesso!'),
            backgroundColor: Paleta.folha,
          ),
        );

        // Notificar o pai para recarregar a lista de produtos
        widget.onProductDeleted?.call();
      }
    } catch (e) {
      if (mounted) {
        if (_isConnectionError(e)) {
          _showConnectionErrorSnackbar();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Erro ao excluir produto: $e'),
              backgroundColor: Paleta.goiaba,
            ),
          );
        }
      }
    }
  }

  Future<void> _toggleFavorite() async {
    final productId = widget.produto['id'].toString();
    final wasFavorite = _favoritesService.isFavorite(productId);
    final productName = widget.produto['nome'];
    FavoriteHeartAnimation.showWithOverlay(
      Overlay.of(context, rootOverlay: true),
      isFavoriting: !wasFavorite,
    );
    await _favoritesService.toggleFavorite(productId);
    if (!mounted) return;
    setState(() {});

    AppSnackBar.showBottom(
      context,
      duration: const Duration(seconds: 2),
      backgroundColor: wasFavorite ? Paleta.po.shade700 : Paleta.goiaba,
      avoidAdminFab: widget.isAdmin == true,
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
                  : '$productName adicionado aos favoritos!',
            ),
          ),
        ],
      ),
    );
  }

  void _handleTap() {
    if (!_isProductAvailable) {
      _showUnavailableProductMessage();
    } else if (widget.onTap != null) {
      widget.onTap!();
    } else {
      _goToProductDetail();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin =
        widget.isAdmin ?? AdminStatusProvider.of(context)?.isAdmin ?? false;
    final canBuy = widget.showAddToCart && widget.produto['preco'] != null;

    return CartaoProduto(
      produto: widget.produto,
      aoAbrir: _handleTap,
      aoSegurar: isAdmin ? _showAdminOptions : null,
      aoComprar: !canBuy
          ? null
          : _isProductAvailable
          ? _buyNow
          : _showUnavailableProductMessage,
      aoCarrinho: !canBuy
          ? null
          : _isProductAvailable
          ? _addToCart
          : _showUnavailableProductMessage,
      favorito: _favoritesService.isFavorite(widget.produto['id'].toString()),
      aoFavoritar: _toggleFavorite,
    );
  }
}
