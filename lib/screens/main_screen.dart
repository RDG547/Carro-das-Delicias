import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/main_navigation_service.dart';
import '../widgets/main_navigation_provider.dart';
import '../providers/admin_status_provider.dart';
import 'home_screen.dart';
import 'descontos_screen.dart';
import 'cart_screen.dart';
import 'pedidos_screen.dart';
import 'profile_screen.dart';
import 'kombi_tracking_screen.dart';
import 'admin_screen.dart';
import 'support_legal_screen.dart';
import '../widgets/cart_navbar_menu.dart';
import '../widgets/app_page_view.dart';
import '../theme/app_theme.dart';

class MainScreen extends StatefulWidget {
  final bool isGuestMode;

  const MainScreen({super.key, this.isGuestMode = false});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with WidgetsBindingObserver {
  int _currentIndex = 0;
  late PageController _pageController;
  bool _isAdmin = false;
  bool _isLoadingAdminStatus = true;
  bool _showNavbar = true; // Controla se a navbar deve ser exibida
  bool _keyboardVisible = false;
  final GlobalKey<CartNavbarMenuState> _cartMenuKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _keyboardVisible = _isKeyboardVisibleFromWindow();
    _pageController = PageController();
    MainNavigationService.attach(_navigateToPageDirect);
    _checkAdminStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    MainNavigationService.detach();
    _pageController.dispose();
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

  Future<void> _checkAdminStatus() async {
    if (widget.isGuestMode) {
      setState(() {
        _isAdmin = false;
        _isLoadingAdminStatus = false;
      });
      return;
    }

    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) {
      try {
        final response = await Supabase.instance.client
            .from('profiles')
            .select('role')
            .eq('id', user.id)
            .single();

        if (mounted) {
          setState(() {
            _isAdmin = response['role'] == 'admin';
            _isLoadingAdminStatus = false;
          });
        }
      } catch (e) {
        debugPrint('Erro ao verificar status admin: $e');
        if (mounted) {
          setState(() {
            _isAdmin = false;
            _isLoadingAdminStatus = false;
          });
        }
      }
    } else {
      if (mounted) {
        setState(() {
          _isAdmin = false;
          _isLoadingAdminStatus = false;
        });
      }
    }
  }

  void navigateToHome() {
    _onTabTapped(0);
  }

  void _navigateToPageDirect(int pageIndex) {
    if (pageIndex >= 8) return;
    AppPageView.navigateTo(_pageController, pageIndex);
  }

  void _onTabTapped(int index) {
    // Abrir menu do carrinho quando clicar (índice 2)
    if (index == 2) {
      _cartMenuKey.currentState?.toggleMenuFromOutside();
      return;
    }

    // Mapeamento dos índices da navbar para o PageView
    // NavBar:   0=Início, 1=Descontos, 2=Carrinho(menu), 3=Pedidos, 4=Perfil
    // PageView: 0=Início, 1=Descontos,                    2=Pedidos, 3=Perfil
    int pageIndex;
    if (index < 2) {
      pageIndex = index; // 0->0, 1->1
    } else if (index == 3) {
      pageIndex = 2; // Pedidos: NavBar 3 -> PageView 2
    } else {
      pageIndex = 3; // Perfil: NavBar 4 -> PageView 3
    }

    setState(() {
      _currentIndex = index;
    });
    _navigateToPageDirect(pageIndex);
  }

  void _onPageChanged(int index) {
    // Ajustar índice ao mudar página
    // PageView: 0=Início, 1=Descontos, 2=Pedidos, 3=Perfil, 4=Carrinho, 5=Rastrear Kombi, 6=Admin, 7=Ajuda
    // NavBar: 0=Início, 1=Descontos, 2=Carrinho(menu), 3=Pedidos, 4=Perfil
    setState(() {
      if (index == 6) {
        // Admin (6): oculta navbar e desativa seleção
        _currentIndex = -1;
        _showNavbar = false;
      } else if (index == 4) {
        // Carrinho (4): oculta navbar para não cobrir controles próprios.
        _currentIndex = -1;
        _showNavbar = false;
      } else if (index == 5 || index == 7) {
        // Rastreamento e Ajuda/Políticas ficam fora das abas principais,
        // mas mantêm a navbar como atalho global.
        _currentIndex = -1;
        _showNavbar = true;
      } else {
        // Mapeamento dos índices do PageView para NavBar
        // PageView: 0=Início, 1=Descontos, 2=Pedidos, 3=Perfil
        // NavBar:   0=Início, 1=Descontos, 3=Pedidos, 4=Perfil
        if (index <= 1) {
          _currentIndex = index; // 0->0, 1->1
        } else if (index == 2) {
          _currentIndex = 3; // Pedidos: PageView 2 -> NavBar 3
        } else if (index == 3) {
          _currentIndex = 4; // Perfil: PageView 3 -> NavBar 4
        }
        _showNavbar = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final view = View.of(context);
    final rawBottomInset = view.viewPadding.bottom / view.devicePixelRatio;
    final navbarBottomOffset = _keyboardVisible ? 16.0 : 16.0 + rawBottomInset;
    final shouldShowNavbar =
        _showNavbar && !(_keyboardVisible && _currentIndex == 4);

    return Scaffold(
      backgroundColor: AppCores.fundo,
      body: Stack(
        children: [
          // PageView ocupa toda a tela, navbar fica por cima
          AdminStatusProvider(
            isAdmin: _isAdmin,
            isLoading: _isLoadingAdminStatus,
            child: MainNavigationProvider(
              navigateToHome: navigateToHome,
              navigateToPage: (navBarIndex) {
                // Converter índice da navbar para índice do PageView
                // NavBar:   0=Início, 1=Descontos, 2=Carrinho(menu), 3=Pedidos, 4=Perfil
                // PageView: 0=Início, 1=Descontos, 2=Pedidos,         3=Perfil
                int pageIndex;
                if (navBarIndex < 2) {
                  pageIndex = navBarIndex; // 0->0, 1->1
                } else if (navBarIndex == 2) {
                  return; // Carrinho abre menu na navbar
                } else if (navBarIndex == 3) {
                  pageIndex = 2; // Pedidos: NavBar 3 -> PageView 2
                } else {
                  pageIndex = 3; // Perfil: NavBar 4 -> PageView 3
                }

                _navigateToPageDirect(pageIndex);
              },
              navigateToPageDirect: (pageIndex) {
                // Navega diretamente para o índice do PageView (usado para Carrinho)
                _navigateToPageDirect(pageIndex);
              },
              child: AppPageView(
                controller: _pageController,
                onPageChanged: _onPageChanged,
                children: [
                  HomeScreen(isGuestMode: widget.isGuestMode), // índice 0
                  const DescontosScreen(), // índice 1
                  const PedidosScreen(), // índice 2
                  ProfileScreen(isGuestMode: widget.isGuestMode), // índice 3
                  const CartScreen(), // índice 4 (sem navbar)
                  const KombiTrackingScreen(), // índice 5 (com navbar)
                  const AdminScreen(), // índice 6 (apenas para admin, sem navbar)
                  const SupportLegalScreen(), // índice 7 (com navbar)
                ],
              ),
            ),
          ),
          // Navbar principal
          if (shouldShowNavbar)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, navbarBottomOffset),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppCores.cafe,
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x40301A0A),
                        blurRadius: 24,
                        offset: Offset(0, 10),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(30),
                    child: _buildCustomNavbar(),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCustomNavbar() {
    return SizedBox(
      height: 60,
      child: Row(
        children: [
          _buildNavbarItem(
            index: 0,
            label: 'Início',
            icon: Icons.storefront_outlined,
            activeIcon: Icons.storefront_rounded,
          ),
          _buildNavbarItem(
            index: 1,
            label: 'Descontos',
            icon: Icons.sell_outlined,
            activeIcon: Icons.sell_rounded,
          ),
          _buildNavbarItem(
            index: 2,
            label: 'Carrinho',
            customIcon: CartNavbarMenu(key: _cartMenuKey),
          ),
          _buildNavbarItem(
            index: 3,
            label: 'Pedidos',
            icon: Icons.receipt_long_outlined,
            activeIcon: Icons.receipt_long_rounded,
          ),
          _buildNavbarItem(
            index: 4,
            label: 'Perfil',
            icon: Icons.person_outline_rounded,
            activeIcon: Icons.person_rounded,
          ),
        ],
      ),
    );
  }

  Widget _buildNavbarItem({
    required int index,
    required String label,
    IconData? icon,
    IconData? activeIcon,
    Widget? customIcon,
  }) {
    final selected = _currentIndex == index;
    final color = selected ? AppCores.amarelo : const Color(0xFFD9CFC3);
    final iconWidget =
        customIcon ?? Icon(selected ? activeIcon ?? icon : icon, size: 24);

    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _onTabTapped(index),
            child: IconTheme(
              data: IconThemeData(color: color, size: 24),
              child: SizedBox(
                height: 60,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedScale(
                      scale: selected ? 1.12 : 1,
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOutBack,
                      child: SizedBox(
                        height: 25,
                        child: Center(child: iconWidget),
                      ),
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        textAlign: TextAlign.center,
                        style: AppTexto.corpo(
                          11.5,
                          cor: color,
                          peso: selected ? FontWeight.w800 : FontWeight.w600,
                          altura: 1.1,
                        ),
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
}
