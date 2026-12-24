import '../services/app_sound_service.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/cart_service.dart';
import '../utils/constants.dart';
import '../widgets/app_menu.dart';
import '../widgets/aviso_vazio.dart';
import '../widgets/base_screen.dart';
import '../widgets/cart_item_card.dart';
import '../widgets/main_navigation_provider.dart';
import 'checkout_screen.dart';
import '../theme/app_theme.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> with WidgetsBindingObserver {
  final _cartService = CartService();
  final Map<String, TextEditingController> _observationControllers = {};
  bool _isAdmin = false;
  bool _keyboardVisible = false;

  String get _cartItemCountLabel {
    final count = _cartService.totalItems;
    return '$count ${count == 1 ? 'item' : 'itens'}';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _keyboardVisible = _isKeyboardVisibleFromWindow();
    _cartService.addListener(_onCartChanged);
    _initializeControllers();
    // Atrasa a verificação para depois do primeiro build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAdminStatus();
    });
  }

  Future<void> _checkAdminStatus() async {
    if (_isAdmin) return; // Já verificado, evita verificações desnecessárias

    try {
      final user = Supabase.instance.client.auth.currentUser;
      debugPrint('🔍 Cart - Verificando admin status - user: ${user?.id}');

      if (user == null) {
        debugPrint('⚠️ Cart - Usuário não autenticado');
        return;
      }

      final response = await Supabase.instance.client
          .from('profiles')
          .select('role')
          .eq('id', user.id)
          .maybeSingle();

      debugPrint('📊 Cart - Resposta da query: $response');

      if (mounted && response != null) {
        final isAdmin = response['role'] == 'admin';
        debugPrint('✅ Cart - is_admin definido como: $isAdmin');
        if (_isAdmin != isAdmin) {
          setState(() => _isAdmin = isAdmin);
        }
      } else {
        debugPrint('⚠️ Cart - Response null ou widget desmontado');
      }
    } catch (e) {
      debugPrint('❌ Cart - Erro ao verificar status admin: $e');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cartService.removeListener(_onCartChanged);
    _disposeControllers();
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

  void _onCartChanged() {
    if (mounted) {
      setState(_syncObservationControllers);
    }
  }

  void _initializeControllers() {
    for (final item in _cartService.items) {
      _observationControllers[item.cartKey] = TextEditingController(
        text: item.observacoes ?? '',
      );
    }
  }

  void _disposeControllers() {
    for (final controller in _observationControllers.values) {
      controller.dispose();
    }
    _observationControllers.clear();
  }

  void _syncObservationControllers() {
    final currentKeys = _cartService.items.map((item) => item.cartKey).toSet();
    _observationControllers.removeWhere((key, controller) {
      if (currentKeys.contains(key)) return false;
      controller.dispose();
      return true;
    });

    for (final item in _cartService.items) {
      _observationControllers.putIfAbsent(
        item.cartKey,
        () => TextEditingController(text: item.observacoes ?? ''),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundo,
      resizeToAvoidBottomInset: false,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(BaseScreen.alturaCabecalho),
        child: CabecalhoTela(
          titulo: 'Meu carrinho',
          // Navega de volta para Home usando MainNavigationProvider
          aoVoltar: () =>
              MainNavigationProvider.of(context)?.navigateToPage?.call(0),
          acoes: [
            if (_cartService.items.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: _showClearCartDialog,
                tooltip: 'Limpar carrinho',
              ),
            AppMenu(isGuestMode: false, isAdmin: _isAdmin),
          ],
        ),
      ),
      body: _cartService.isEmpty
          ? _buildEmptyCart()
          : Stack(
              children: [
                _buildCartContent(),
                // Botão de finalizar fixo - fica atrás da navbar
                if (!_keyboardVisible)
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: _buildCheckoutButton(),
                  ),
              ],
            ),
    );
  }

  Widget _buildEmptyCart() {
    return AvisoVazio(
      titulo: 'Seu carrinho está vazio',
      texto: 'Adicione alguns deliciosos produtos\npara começar seu pedido!',
      botao: 'Ver produtos',
      icone: Icons.restaurant_menu_rounded,
      aoTocar: () => MainNavigationProvider.of(
        context,
      )?.navigateToPage?.call(0), // Navega para tela de início
    );
  }

  Widget _buildCartContent() {
    return ListView.builder(
      addRepaintBoundaries: true,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 14,
        bottom: _keyboardVisible
            ? MediaQuery.viewInsetsOf(context).bottom + 16
            : 176 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      itemCount: _cartService.items.length,
      itemBuilder: (context, index) {
        final item = _cartService.items[index];
        return _buildCartItem(item, index);
      },
    );
  }

  Widget _buildCartItem(CartItem item, int index) {
    return CartItemCard(
      item: item,
      cartService: _cartService,
      observationController: _observationControllers[item.cartKey]!,
    );
  }

  Widget _buildCheckoutButton() {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(20, 18, 20, 16 + bottomInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: AppCores.sombra,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Resumo do pedido
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Total do pedido',
                    style: AppTexto.corpo(14, peso: FontWeight.w700),
                  ),
                  Text(
                    _cartItemCountLabel,
                    style: AppTexto.corpo(12, cor: AppCores.apoio),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    CurrencyFormatter.format(_cartService.total),
                    style: AppTexto.titulo(20),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Botão de finalizar pedido
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton.icon(
              onPressed: _goToCheckout,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppCores.preto,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              icon: const Icon(Icons.payment_rounded, size: 24),
              label: Text(
                'Finalizar pedido',
                style: AppTexto.corpo(
                  16,
                  cor: Colors.white,
                  peso: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showClearCartDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Limpar carrinho'),
        content: const Text(
          'Tem certeza que deseja remover todos os itens do carrinho?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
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
            onPressed: () {
              _cartService.clearCart();
              AppSoundService.cartCleared();
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/icons/menu/delete_button.png',
                  width: 18,
                  height: 18,
                  color: Colors.white,
                ),
                const SizedBox(width: 4),
                const Text('Limpar'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _goToCheckout() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const CheckoutScreen()),
    );
  }
}
