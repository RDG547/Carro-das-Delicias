import 'dart:async';
import 'dart:math' show max, min;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/efeitos.dart';
import '../widgets/base_screen.dart';
import '../widgets/cabecalho_inicio.dart';
import '../widgets/cartao_produto.dart';
import '../widgets/kombi.dart';
import '../widgets/animated_widgets.dart';
import '../widgets/form_dialogs.dart';
import '../widgets/edit_product_dialog.dart';
import '../widgets/category_icon_widget.dart';
import '../widgets/favorite_heart_animation.dart';
import '../widgets/app_menu.dart';
import '../utils/custom_fab_location.dart';
import '../utils/app_snackbar.dart';
import '../utils/product_action_helper.dart';
import '../utils/scroll_indicator_layout.dart';
import '../services/favorites_service.dart';
import '../services/cart_service.dart';
import '../services/catalog_sync_service.dart';
import '../services/app_settings_service.dart';
import '../utils/flavor_icon_assets.dart';
import '../services/fuzzy_search_service.dart';
import '../services/main_navigation_service.dart';
import '../widgets/main_navigation_provider.dart';
import '../widgets/scroll_down_indicator.dart';
import 'cart_screen.dart';
import 'product_detail_screen.dart';
import '../theme/app_theme.dart';

// CurrencyInputFormatter para formatação de preços
class CurrencyInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    String newText = newValue.text.replaceAll(RegExp(r'[^\d]'), '');

    if (newText.isEmpty) {
      return const TextEditingValue(
        text: 'R\$ 0,00',
        selection: TextSelection.collapsed(offset: 7),
      );
    }

    double value = double.parse(newText) / 100;
    String formatted = 'R\$ ${value.toStringAsFixed(2).replaceAll('.', ',')}';

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final bool isGuestMode;

  const HomeScreen({super.key, this.isGuestMode = false});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

enum ProductSortOption { latest, alphabetical }

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final _searchFocusNode = FocusNode();
  final _searchQueryNotifier = ValueNotifier<String>('');
  final _selectedCategoryNotifier = ValueNotifier<String>('Todos');
  final _sortOptionNotifier = ValueNotifier<ProductSortOption>(
    ProductSortOption.latest,
  );
  Timer? _searchDebounce;
  Timer? _catalogRefreshDebounce;
  Timer? _realtimeReconnectTimer;
  late final VoidCallback _catalogSyncListener;

  // Getters para compatibilidade
  String get _searchQuery => _searchQueryNotifier.value;
  String get _selectedCategory => _selectedCategoryNotifier.value;
  ProductSortOption get _sortOption => _sortOptionNotifier.value;

  // Cache para resultados filtrados
  List<Map<String, dynamic>>? _cachedFilteredProducts;
  String _lastSearchQuery = '';
  String _lastSelectedCategory = '';
  ProductSortOption _lastSortOption = ProductSortOption.latest;

  List<Map<String, dynamic>> _produtos = [];
  List<Map<String, dynamic>> _categorias = [];
  bool _isLoading = true;
  bool _isOpeningProductEditor = false;
  bool _catalogLoadInProgress = false;
  bool _catalogReloadRequested = false;
  bool _isAdmin = false;
  bool _isOfflineMode = false;
  bool _adminStatusChecked = false;
  bool _hasScrolledDown = false; // Flag para controlar primeira rolagem
  bool _showScrollIndicator = true;
  bool _isScrollIndicatorAnimating = false;
  final _menuKey = GlobalKey();
  final _favoritesService = FavoritesService();
  final _cartService = CartService();
  RealtimeChannel? _productsChannel;
  RealtimeChannel? _categoriesChannel;
  late final AudioPlayer _audioPlayer;
  late final AnimationController _scrollIndicatorController;

  // Referência centralizada ao mapa de overrides de ícones
  static const Map<String, String> _categoryIconOverrides =
      CategoryIconWidget.categoryIconOverrides;
  // Getter para categorias com favoritos dinâmico
  List<Map<String, dynamic>> get _categoriasComFavoritos {
    final categorias = List<Map<String, dynamic>>.from(_categorias);

    // Adicionar categoria Favoritos se o usuário tiver favoritos
    if (_favoritesService.totalFavorites > 0) {
      categorias.insert(0, {
        'nome': 'Favoritos',
        'icone': '❤️',
        'id': 'favoritos',
      });
    }

    return categorias;
  }

  // Debug helper - só funciona em debug mode
  void _debugLog(String message) {
    if (kDebugMode) {
      debugPrint('[HomeScreen] $message');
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

  // Mostra snackbar de erro de conexão
  void _showConnectionErrorSnackbar() {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Row(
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
          backgroundColor: Colors.orange,
          action: SnackBarAction(
            label: 'Tentar novamente',
            textColor: Colors.white,
            onPressed: _refreshData,
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }

  void _hideScrollIndicator() {
    if (!_showScrollIndicator) return;

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _hideScrollIndicator();
      });
      return;
    }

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

      final canScroll = _scrollController.position.maxScrollExtent > 24;
      if (canScroll && !_hasScrolledDown) {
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

  // Verificar se consegue conectar com o Supabase
  Future<bool> _checkSupabaseConnection() async {
    try {
      _debugLog('🔍 Testando conectividade com Supabase...');
      final supabase = Supabase.instance.client;

      // Tentar uma consulta simples com timeout mais rápido
      await supabase
          .from('categorias')
          .select('count')
          .limit(1)
          .timeout(const Duration(seconds: 3));

      _debugLog('✅ Conectividade OK - dados online disponíveis');
      return true;
    } catch (e) {
      _debugLog('❌ Falha na conectividade: $e');
      _debugLog('🔧 Possíveis causas: DNS, firewall, ou rede indisponível');
      return false;
    }
  }

  // Mostrar erro de conectividade sem dados fictícios
  void _showConnectivityError() {
    _debugLog('❌ Sem conectividade - não carregando dados fictícios');

    if (mounted) {
      setState(() {
        _categorias = [];
        _produtos = [];
        _isLoading = false;
        _isOfflineMode = true;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.wifi_off, color: Colors.white),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Sem conexão com a internet. Verifique sua conexão.',
                ),
              ),
            ],
          ),
          backgroundColor: Colors.red,
          action: SnackBarAction(
            label: 'Tentar novamente',
            textColor: Colors.white,
            onPressed: _loadData,
          ),
          duration: const Duration(seconds: 8),
        ),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _audioPlayer = AudioPlayer();
    _scrollIndicatorController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _scrollController.addListener(() {
      if (_scrollController.offset > 50 && _showScrollIndicator) {
        _hideScrollIndicator();
      }
    });
    // Configurar volume máximo
    _audioPlayer.setVolume(1.0);
    _searchController.addListener(_onSearchChanged);
    _searchFocusNode.addListener(_subirBusca);

    // Invalidar cache quando categoria muda
    _selectedCategoryNotifier.addListener(_onCategoryChanged);
    _sortOptionNotifier.addListener(_onCategoryChanged);

    // Carregar favoritos e escutar mudanças
    _favoritesService.addListener(_onFavoritesChanged);
    AppSettingsService.showProductsWithoutPhotos.addListener(
      _onFavoritesChanged,
    );
    _favoritesService.loadFavorites();
    _catalogSyncListener = () {
      _scheduleCatalogReload(preserveScrollPosition: true);
    };
    CatalogSyncService.instance.addListener(_catalogSyncListener);

    // Carregar dados após um pequeno delay para garantir que o widget esteja pronto
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
      _setupRealtimeSubscription();
      _scheduleScrollIndicatorAvailabilityChecks();
    });
  }

  void _setupRealtimeSubscription() {
    CatalogSyncService.instance.start();
  }

  void _onFavoritesChanged() {
    if (!mounted) return;
    if (_selectedCategory == 'Favoritos' &&
        _favoritesService.totalFavorites == 0) {
      _selectedCategoryNotifier.value = 'Todos';
    }
    setState(() => _cachedFilteredProducts = null);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Só verificar admin status se não estiver carregando para evitar interferir com scroll
    if (!_isLoading) {
      _checkAdminStatus();
    }
  }

  Future<void> _checkAdminStatus() async {
    if (!widget.isGuestMode && !_isLoading && !_adminStatusChecked) {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        try {
          final response = await Supabase.instance.client
              .from('profiles')
              .select('role')
              .eq('id', user.id)
              .single();

          if (mounted && !_isLoading) {
            final newAdminStatus = response['role'] == 'admin';
            // Só fazer setState se o status realmente mudou
            if (_isAdmin != newAdminStatus) {
              setState(() {
                _isAdmin = newAdminStatus;
                _adminStatusChecked = true;
              });
            } else {
              _adminStatusChecked = true;
            }
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('Erro ao verificar status admin: $e');
          }
          _adminStatusChecked =
              true; // Marcar como verificado mesmo em caso de erro
        }
      } else {
        _adminStatusChecked = true; // Marcar como verificado se não há usuário
      }
    }
  }

  void _onCategoryChanged() {
    _cachedFilteredProducts = null; // Invalidar cache para forçar rebuild
    _scheduleScrollIndicatorAvailabilityChecks();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _audioPlayer.dispose();
    _searchDebounce?.cancel();
    _catalogRefreshDebounce?.cancel();
    _realtimeReconnectTimer?.cancel();
    _scrollIndicatorController.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    _searchFocusNode.dispose();
    _searchQueryNotifier.dispose();
    _selectedCategoryNotifier.dispose();
    _sortOptionNotifier.dispose();
    _favoritesService.removeListener(_onFavoritesChanged);
    AppSettingsService.showProductsWithoutPhotos.removeListener(
      _onFavoritesChanged,
    );
    CatalogSyncService.instance.removeListener(_catalogSyncListener);
    _productsChannel?.unsubscribe();
    _categoriesChannel?.unsubscribe();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    _setupRealtimeSubscription();
    unawaited(
      _loadData(preserveScrollPosition: true, showLoadingIndicator: false),
    );
  }

  void _scheduleCatalogReload({bool preserveScrollPosition = true}) {
    _catalogRefreshDebounce?.cancel();
    _catalogRefreshDebounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      _loadData(
        preserveScrollPosition: preserveScrollPosition,
        showLoadingIndicator: false,
      );
    });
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

  double _scrollIndicatorBottomOffset(BuildContext context) {
    return scrollIndicatorBottomOffset(context);
  }

  void _onSearchChanged() {
    // Cancelar timer anterior se existir
    _searchDebounce?.cancel();

    // Criar novo timer curto para reação mais natural ao digitar
    _searchDebounce = Timer(const Duration(milliseconds: 90), () {
      if (mounted) {
        // Atualizar apenas o valor da busca sem setState - mantém o foco!
        _searchQueryNotifier.value = _searchController.text.trim();
        _updateScrollIndicatorAvailability();
      }
    });
  }

  Future<void> _loadData({
    bool preserveScrollPosition = false,
    bool showLoadingIndicator = true,
  }) async {
    if (_catalogLoadInProgress) {
      _catalogReloadRequested = true;
      return;
    }
    _catalogLoadInProgress = true;
    try {
      await _loadDataInternal(
        preserveScrollPosition: preserveScrollPosition,
        showLoadingIndicator: showLoadingIndicator,
      );
      if (mounted) {
        unawaited(FlavorIconAssets.precacheForProducts(context, _produtos));
      }
    } finally {
      _catalogLoadInProgress = false;
      if (_catalogReloadRequested && mounted) {
        _catalogReloadRequested = false;
        _scheduleCatalogReload(preserveScrollPosition: true);
      }
    }
  }

  Future<void> _loadDataInternal({
    bool preserveScrollPosition = false,
    bool showLoadingIndicator = true,
  }) async {
    // Salvar posição atual do scroll apenas se solicitado
    double? currentScrollPosition;
    if (preserveScrollPosition && _scrollController.hasClients) {
      currentScrollPosition = _scrollController.position.pixels;
    }
    final shouldResetScrollHint =
        !preserveScrollPosition &&
        (!_scrollController.hasClients || _scrollController.offset <= 0);

    setState(() {
      if (showLoadingIndicator) {
        _isLoading = true;
        _produtos.clear();
      }
      _cachedFilteredProducts = null; // Invalidar cache
    });

    // Verificar conectividade primeiro
    final hasConnection = await _checkSupabaseConnection();

    if (!hasConnection) {
      _debugLog('⚠️ Sem conectividade - mostrando erro');
      _showConnectivityError();
      return;
    }

    try {
      final supabase = Supabase.instance.client;
      _debugLog('🔄 Iniciando carregamento de dados...');

      // Executar todas as operações em paralelo para melhorar performance
      final futures = <Future<dynamic>>[];

      // 1. Verificação de admin (não bloqueia o carregamento)
      if (!widget.isGuestMode) {
        final user = supabase.auth.currentUser;
        if (user != null) {
          futures.add(
            supabase
                .from('profiles')
                .select('role')
                .eq('id', user.id)
                .single()
                .catchError((e) => {'role': 'user'}), // fallback
          );
        } else {
          futures.add(Future.value({'role': 'user'}));
        }
      } else {
        futures.add(Future.value({'role': 'user'}));
      }

      // 2. Carregar categorias (com fallback mais robusto)
      futures.add(
        supabase
            .from('categorias')
            .select('*')
            .order('ordem', ascending: true)
            .order('id')
            .then((data) => data as List<dynamic>)
            .catchError((e) {
              _debugLog('⚠️ Erro ao carregar categorias: $e');
              return <dynamic>[];
            }),
      );

      // 3. Carregar todos os produtos com categoria (sem paginação)
      futures.add(
        supabase
            .from('produtos')
            .select('''
              *,
              categorias!inner(
                id,
                nome,
                icone
              )
            ''')
            .order('created_at', ascending: false)
            .then((data) => data as List<dynamic>)
            .catchError((e) {
              _debugLog('⚠️ Erro ao carregar produtos: $e');
              return <dynamic>[];
            }),
      );

      // Executar todas as consultas em paralelo
      _debugLog('📡 Executando consultas ao banco...');
      final results = await Future.wait(futures);
      _debugLog('✅ Consultas concluídas!');

      // Se chegou aqui, a conectividade foi restaurada
      _isOfflineMode = false;

      // Processar resultados
      if (!widget.isGuestMode) {
        final profileResult = results[0] as Map<String, dynamic>;
        _isAdmin = profileResult['role'] == 'admin';
        _debugLog('👤 Role do usuário: ${profileResult['role']}');
      }

      final categoriasResponse = results[1] as List<dynamic>;
      final produtosResponse = results[2] as List<dynamic>;

      _debugLog('📂 Categorias encontradas: ${categoriasResponse.length}');
      _debugLog('🍰 Produtos encontrados: ${produtosResponse.length}');

      if (categoriasResponse.isNotEmpty) {
        _debugLog('📂 Primeira categoria: ${categoriasResponse[0]}');
      }
      if (produtosResponse.isNotEmpty) {
        _debugLog('🍰 Primeiro produto: ${produtosResponse[0]}');
      }

      // Configurar categorias com fallback otimizado
      if (categoriasResponse.isNotEmpty) {
        // Usar a ordem do banco de dados (campo 'ordem')
        List<Map<String, dynamic>> sortedCategorias =
            List<Map<String, dynamic>>.from(categoriasResponse);
        // As categorias já vêm ordenadas do banco pela query .order('ordem', ascending: true).order('id')

        // Aplicar overrides de ícones customizados (apenas se o banco não tem ícone definido)
        for (int i = 0; i < sortedCategorias.length; i++) {
          final nome = sortedCategorias[i]['nome'];
          final iconeAtual = sortedCategorias[i]['icone'];
          final iconeVazio =
              iconeAtual == null || iconeAtual.toString().isEmpty;
          if (iconeVazio && _categoryIconOverrides.containsKey(nome)) {
            sortedCategorias[i] = {
              ...sortedCategorias[i],
              'icone': _categoryIconOverrides[nome],
            };
          } else if (iconeAtual != null &&
              iconeAtual.toString().startsWith('asset:') == false &&
              _categoryIconOverrides.containsKey(nome)) {
            // Se o banco tem um emoji, NÃO sobrescrever - o emoji do admin prevalece
          } else if (iconeVazio) {
            // Categoria sem override e sem ícone - usar default
            sortedCategorias[i] = {
              ...sortedCategorias[i],
              'icone': 'asset:assets/icons/todos_category.svg',
            };
          }
        }

        _categorias = [
          {
            'id': 0,
            'nome': 'Todos',
            'icone': 'asset:assets/icons/todos_category.svg',
          },
          ...sortedCategorias,
        ];
      } else {
        // Se não há categorias no banco, usar apenas "Todos"
        _categorias = [
          {
            'id': 0,
            'nome': 'Todos',
            'icone': 'asset:assets/icons/todos_category.svg',
          },
        ];
        _debugLog('📂 Nenhuma categoria encontrada no banco');
      }

      // Processar produtos com informações da categoria
      if (produtosResponse.isNotEmpty) {
        _produtos = produtosResponse.map<Map<String, dynamic>>((produto) {
          final categoria = produto['categorias'];
          if (categoria != null) {
            final categoriaNome = categoria['nome'] as String?;
            String? categoriaIcone = categoria['icone'];
            // Aplicar override de ícone apenas se o banco não tem ícone definido
            if ((categoriaIcone == null || categoriaIcone.isEmpty) &&
                categoriaNome != null &&
                _categoryIconOverrides.containsKey(categoriaNome)) {
              categoriaIcone = _categoryIconOverrides[categoriaNome];
            }
            return {
              ...produto,
              'categoria_nome': categoriaNome,
              'categoria_icone': categoriaIcone,
            };
          } else {
            // Fallback se não há categoria associada
            return {
              ...produto,
              'categoria_nome': 'Outros',
              'categoria_icone': '🍰',
            };
          }
        }).toList();
        _produtos.sort((a, b) {
          final aPriority = a['ativo'] == false ? 1 : 0;
          final bPriority = b['ativo'] == false ? 1 : 0;
          return aPriority.compareTo(bPriority);
        });

        _debugLog('📊 Produtos processados com categorias:');
        for (int i = 0; i < _produtos.length && i < 3; i++) {
          _debugLog(
            '  • ${_produtos[i]['nome']} → ${_produtos[i]['categoria_nome']}',
          );
        }
      } else {
        // Se não há produtos no banco, deixar vazio
        _produtos = [];
        _debugLog('📭 Nenhum produto encontrado no banco de dados');
      }

      _debugLog('🎉 Carregamento concluído com sucesso!');
      _debugLog('📊 Total de produtos carregados: ${_produtos.length}');
      _debugLog('📂 Total de categorias carregadas: ${_categorias.length}');

      if (mounted) {
        setState(() {
          _isLoading = false;
          _cachedFilteredProducts = null;
          _lastSearchQuery = '';
          _lastSelectedCategory = '';
          _lastSortOption = _sortOption;
          _adminStatusChecked =
              true; // Marcar admin status como verificado após carregamento inicial
        });

        if (shouldResetScrollHint) {
          _hasScrolledDown = false;
        }
        _scheduleScrollIndicatorAvailabilityChecks();

        // Restaurar posição do scroll apenas se foi solicitado e existe
        if (preserveScrollPosition &&
            currentScrollPosition != null &&
            currentScrollPosition > 0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_scrollController.hasClients && mounted) {
              _scrollController.jumpTo(currentScrollPosition!);
            }
          });
        }
      }
    } catch (error) {
      _debugLog('❌ Erro ao carregar dados: $error');
      _debugLog('🔍 Tipo do erro: ${error.runtimeType}');

      // Verificar se é erro de conexão
      final isConnError = _isConnectionError(error);

      if (mounted) {
        setState(() {
          _categorias = [];
          _produtos = [];
          _isLoading = false;
          _isOfflineMode = true;
        });

        if (isConnError) {
          _showConnectionErrorSnackbar();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.error_outline, color: Colors.white),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Erro: ${error.toString().substring(0, error.toString().length > 100 ? 100 : error.toString().length)}',
                    ),
                  ),
                ],
              ),
              backgroundColor: Colors.red,
              action: SnackBarAction(
                label: 'Tentar novamente',
                textColor: Colors.white,
                onPressed: _loadData,
              ),
              duration: const Duration(seconds: 8),
            ),
          );
        }
      }
    }
  }

  // Método de refresh que recarrega completamente os dados
  Future<void> _refreshData() async {
    // Só fazer refresh se não estiver carregando
    if (_isLoading) {
      return;
    }

    debugPrint('🔄 Refresh manual iniciado');

    // Recarregar todos os dados do zero
    await _loadData();

    debugPrint('✅ Refresh manual concluído');
  }

  bool _isProductAvailable(Map<String, dynamic> produto) {
    return produto['ativo'] != false;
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

  List<Map<String, dynamic>> get _visibleProducts => _produtos
      .where(
        (product) =>
            AppSettingsService.isProductVisible(product, isAdmin: _isAdmin),
      )
      .toList();

  List<Map<String, dynamic>> get _filteredProducts {
    // Verificar se precisa reprocessar o cache
    if (_cachedFilteredProducts == null ||
        _lastSearchQuery != _searchQuery ||
        _lastSelectedCategory != _selectedCategory ||
        _lastSortOption != _sortOption) {
      _debugLog(
        '🔍 Filtrando produtos: busca="$_searchQuery", categoria="$_selectedCategory"',
      );

      // Primeiro, filtrar por categoria
      var categoryFiltered = _visibleProducts.where((produto) {
        if (_selectedCategory == 'Todos') return true;
        if (_selectedCategory == 'Favoritos') {
          final productId = produto['id'].toString();
          return _favoritesService.isFavorite(productId);
        }
        return produto['categoria_nome'] == _selectedCategory;
      }).toList();

      // Depois, aplicar busca fuzzy inteligente
      if (_searchQuery.isNotEmpty) {
        _cachedFilteredProducts = FuzzySearchService.searchProducts(
          categoryFiltered,
          _searchQuery,
        );
      } else {
        _cachedFilteredProducts = categoryFiltered;
      }

      final ranked = _cachedFilteredProducts ?? <Map<String, dynamic>>[];
      if (_searchQuery.isNotEmpty) {
        // Mantém a relevância da busca; a ordenação por data não pode sobrescrevê-la.
        _cachedFilteredProducts = [
          ...ranked.where((p) => p['ativo'] != false),
          ...ranked.where((p) => p['ativo'] == false),
        ];
      } else {
        final filteredProducts =
            _cachedFilteredProducts ?? <Map<String, dynamic>>[];
        _cachedFilteredProducts =
            List<Map<String, dynamic>>.from(filteredProducts)..sort((a, b) {
              final availabilityCompare = (a['ativo'] == false ? 1 : 0)
                  .compareTo(b['ativo'] == false ? 1 : 0);
              if (availabilityCompare != 0) {
                return availabilityCompare;
              }

              if (_sortOption == ProductSortOption.alphabetical) {
                return (a['nome'] ?? '').toString().toLowerCase().compareTo(
                  (b['nome'] ?? '').toString().toLowerCase(),
                );
              }

              final aDate = DateTime.tryParse(
                a['created_at']?.toString() ?? '',
              );
              final bDate = DateTime.tryParse(
                b['created_at']?.toString() ?? '',
              );
              if (aDate != null && bDate != null) {
                return bDate.compareTo(aDate);
              }
              return 0;
            });
      }

      // Atualizar cache
      _lastSearchQuery = _searchQuery;
      _lastSelectedCategory = _selectedCategory;
      _lastSortOption = _sortOption;
    }

    return _cachedFilteredProducts ?? <Map<String, dynamic>>[];
  }

  List<Map<String, dynamic>> get _maisVendidos {
    var produtos = _visibleProducts.where((p) => p['mais_vendido'] == true);

    // Filtrar por categoria se não for 'Todos' e não for 'Favoritos'
    if (_selectedCategory != 'Todos' && _selectedCategory != 'Favoritos') {
      produtos = produtos.where(
        (p) => p['categoria_nome'] == _selectedCategory,
      );
    }

    return produtos.take(5).toList();
  }

  List<Map<String, dynamic>> get _novidades {
    var produtos = _visibleProducts.where((p) => p['novidade'] == true);

    // Filtrar por categoria se não for 'Todos' e não for 'Favoritos'
    if (_selectedCategory != 'Todos' && _selectedCategory != 'Favoritos') {
      produtos = produtos.where(
        (p) => p['categoria_nome'] == _selectedCategory,
      );
    }

    return produtos.take(5).toList();
  }

  List<Map<String, dynamic>> _getProdutosEmDestaque() {
    // Produtos em destaque são os que são novidades OU mais vendidos
    var produtos = _visibleProducts.where(
      (p) => p['novidade'] == true || p['mais_vendido'] == true,
    );

    // Filtrar por categoria se não for 'Todos' e não for 'Favoritos'
    if (_selectedCategory != 'Todos' && _selectedCategory != 'Favoritos') {
      produtos = produtos.where(
        (p) => p['categoria_nome'] == _selectedCategory,
      );
    }

    return produtos.take(5).toList();
  }

  /// Constrói o widget do ícone de categoria (suporta SVG asset, PNG asset, URL de imagem e emoji)
  Widget _buildCategoryIconWidget(String? icone, {double size = 24}) {
    if (icone == null) return const SizedBox.shrink();
    if (icone.startsWith('asset:')) {
      final assetPath = icone.replaceFirst('asset:', '');
      if (assetPath.endsWith('.svg')) {
        return SvgPicture.asset(assetPath, width: size, height: size);
      } else {
        return Image.asset(assetPath, width: size, height: size);
      }
    } else if (icone.startsWith('http')) {
      return Image.network(
        icone,
        width: size,
        height: size,
        errorBuilder: (context, error, stackTrace) =>
            const Icon(Icons.broken_image, size: 16),
      );
    } else {
      return Text(icone, style: TextStyle(fontSize: size * 0.67));
    }
  }

  String get _saudacao {
    final hora = DateTime.now().hour;
    final periodo = hora < 5
        ? 'Boa noite'
        : hora < 12
        ? 'Bom dia'
        : hora < 18
        ? 'Boa tarde'
        : 'Boa noite';
    if (widget.isGuestMode) return '$periodo!';
    final dados = Supabase.instance.client.auth.currentUser?.userMetadata;
    final nome = (dados?['full_name'] ?? dados?['name'])?.toString().trim();
    if (nome == null || nome.isEmpty) return '$periodo!';
    return '$periodo, ${nome.split(' ').first}!';
  }

  void _openTracking() {
    MainNavigationProvider.of(context)?.navigateToPageDirect?.call(5);
  }

  // Vitrine de destaques, mais vendidos e novidades.
  List<Widget> _buildSpecialSections() {
    final destaques = _getProdutosEmDestaque();
    if (destaques.isEmpty) return const [];

    final vistos = destaques.map((p) => p['id']).toSet();
    // Uma lista só aparece quando traz algo além do que já está no destaque.
    List<Map<String, dynamic>> extras(List<Map<String, dynamic>> lista) =>
        lista.any((p) => !vistos.contains(p['id'])) ? lista : const [];
    final maisVendidos = extras(_maisVendidos);
    final novidades = extras(_novidades);

    return [
      const SliverToBoxAdapter(child: TituloSecao('Destaques')),
      SliverToBoxAdapter(child: _buildFaixa(destaques)),
      if (maisVendidos.isNotEmpty) ...[
        const SliverToBoxAdapter(child: TituloSecao('Mais vendidos')),
        SliverToBoxAdapter(child: _buildFaixa(maisVendidos)),
      ],
      if (novidades.isNotEmpty) ...[
        const SliverToBoxAdapter(child: TituloSecao('Novidades')),
        SliverToBoxAdapter(child: _buildFaixa(novidades)),
      ],
    ];
  }

  Widget _buildFaixa(List<Map<String, dynamic>> produtos) {
    final largura = MediaQuery.sizeOf(context).width;
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: SizedBox(
        height: CartaoProduto.alturaDestaque(context),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: produtos.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (_, index) => SizedBox(
            width: produtos.length == 1
                ? largura - 32
                : (largura * .56).clamp(210.0, 300.0),
            child: Entrada(
              key: ValueKey('faixa-${produtos[index]['id']}'),
              chave: 'faixa-${produtos[index]['id']}',
              atraso: Duration(milliseconds: 70 * min(index, 3)),
              child: _buildProductCard(produtos[index]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBusca() => TextField(
    controller: _searchController,
    focusNode: _searchFocusNode,
    autocorrect: false,
    enableSuggestions: false,
    textInputAction: TextInputAction.search,
    style: AppTexto.corpo(14),
    decoration: InputDecoration(
      hintText: 'Bolo, rocambole, empada...',
      prefixIcon: const Icon(Icons.search_rounded, color: AppCores.preto),
      contentPadding: const EdgeInsets.symmetric(vertical: 14),
      suffixIcon: ValueListenableBuilder<String>(
        valueListenable: _searchQueryNotifier,
        builder: (context, searchQuery, child) => searchQuery.isEmpty
            ? const SizedBox.shrink()
            : IconButton(
                tooltip: 'Limpar busca',
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  _searchController.clear();
                  _searchQueryNotifier.value = '';
                },
              ),
      ),
      filled: true,
      fillColor: AppCores.cinza,
      border: _bordaBusca(Colors.transparent),
      enabledBorder: _bordaBusca(Colors.transparent),
      focusedBorder: _bordaBusca(AppCores.preto),
    ),
  );

  OutlineInputBorder _bordaBusca(Color cor) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(18),
    borderSide: BorderSide(color: cor, width: 2),
  );

  double get _alturaCategorias =>
      72 + 24 * MediaQuery.textScalerOf(context).scale(100) / 100;

  Widget _buildCategorias() {
    return SizedBox(
      height: _alturaCategorias,
      child: ValueListenableBuilder<String>(
        valueListenable: _selectedCategoryNotifier,
        builder: (context, selecionada, _) {
          final categorias = _categoriasComFavoritos;
          return ListView.builder(
            key: const PageStorageKey<String>('categoriesListView'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: categorias.length,
            itemBuilder: (context, index) {
              final categoria = categorias[index];
              final nome = categoria['nome'].toString();
              final doSistema = nome == 'Todos' || nome == 'Favoritos';
              return _BotaoCategoria(
                nome: nome,
                icone: _buildCategoryIconWidget(categoria['icone'], size: 34),
                selecionada: selecionada == nome,
                aoTocar: () => _selectedCategoryNotifier.value = nome,
                aoSegurar: !doSistema && _isAdmin
                    ? () => _showCategoryAdminOptions(categoria)
                    : null,
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildOrdenacao() => ValueListenableBuilder<ProductSortOption>(
    valueListenable: _sortOptionNotifier,
    builder: (context, ordem, _) => PopupMenuButton<ProductSortOption>(
      tooltip: 'Mudar a ordem',
      initialValue: ordem,
      onSelected: (nova) => _sortOptionNotifier.value = nova,
      itemBuilder: (_) => const [
        PopupMenuItem(
          value: ProductSortOption.latest,
          child: Text('Últimos lançamentos'),
        ),
        PopupMenuItem(
          value: ProductSortOption.alphabetical,
          child: Text('Ordem alfabética'),
        ),
      ],
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppCores.linha),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.swap_vert_rounded, size: 18),
            const SizedBox(width: 5),
            Text(
              ordem == ProductSortOption.latest ? 'Últimos' : 'A a Z',
              style: AppTexto.corpo(12, peso: FontWeight.w700),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buildVazio() => Padding(
    padding: const EdgeInsets.fromLTRB(32, 28, 32, 24),
    child: Column(
      children: [
        Icon(
          _isOfflineMode
              ? Icons.wifi_off_rounded
              : _searchQuery.isNotEmpty
              ? Icons.search_off_rounded
              : Icons.bakery_dining_outlined,
          size: 60,
          color: _isOfflineMode ? AppCores.vermelho : AppCores.apoio,
        ),
        const SizedBox(height: 14),
        Text(
          _isOfflineMode
              ? 'Sem conexão'
              : _searchQuery.isNotEmpty
              ? 'Nenhum produto encontrado'
              : 'Nenhum produto nesta categoria',
          style: AppTexto.titulo(18),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 6),
        Text(
          _isOfflineMode
              ? 'Verifique sua conexão com a internet'
              : _searchQuery.isNotEmpty
              ? 'Tente buscar por outro termo'
              : 'Produtos serão adicionados em breve!',
          style: AppTexto.corpo(14, cor: AppCores.apoio),
          textAlign: TextAlign.center,
        ),
        if (_isOfflineMode) ...[
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Tentar novamente'),
          ),
        ],
      ],
    ),
  );

  Widget _buildLista() => SliverLayoutBuilder(
    builder: (context, limites) {
      final produtos = _filteredProducts;
      return SliverPadding(
        // Em tablet a lista fica no meio, sem esticar o cartão.
        padding: EdgeInsets.symmetric(
          horizontal: max(16, (limites.crossAxisExtent - 720) / 2),
        ),
        sliver: SliverList.separated(
          itemCount: produtos.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final produto = produtos[index];
            return Entrada(
              key: ValueKey('produto-${produto['id']}'),
              chave: 'lista-${produto['id']}',
              child: AnimatedProductCard(
                produto: produto,
                onTap: widget.isGuestMode ? () => _onProductTap(produto) : null,
                onProductDeleted: _refreshData,
                isAdmin: _isAdmin,
              ),
            );
          },
        ),
      );
    },
  );

  CabecalhoInicio _cabecalho() => CabecalhoInicio(
    topo: MediaQuery.paddingOf(context).top,
    escala: MediaQuery.textScalerOf(context).scale(100) / 100,
    saudacao: _saudacao,
    menu: _buildMenu(),
    aoRastrear: _openTracking,
  );

  /// Ao tocar na busca, ela sobe para o topo e sobra espaço para o resultado
  /// acima do teclado.
  void _subirBusca() {
    if (!_searchFocusNode.hasFocus || !_scrollController.hasClients) return;
    final alvo = _cabecalho().recuo + 10 + _alturaCategorias;
    if (_scrollController.offset >= alvo) return;
    _scrollController.animateTo(
      min(alvo, _scrollController.position.maxScrollExtent),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _buildMenu() => AppMenu(
    key: _menuKey,
    isGuestMode: widget.isGuestMode,
    isAdmin: _isAdmin,
    onAdminReturn: _refreshData,
  );

  @override
  Widget build(BuildContext context) {
    return BaseScreen(
      showBackButton: false,
      useSafeArea: false,
      padding: EdgeInsets.zero,
      floatingActionButton: (!widget.isGuestMode && _isAdmin)
          ? FloatingActionButton(
              onPressed: _showAddOptionsDialog,
              child: Image.asset(
                'assets/icons/menu/add_button.png',
                width: 24,
                height: 24,
                color: Colors.white,
              ),
            )
          : null,
      floatingActionButtonLocation: const CustomFabLocation(),
      child: _isLoading
          ? Column(
              children: [
                ColoredBox(
                  color: AppCores.preto,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      MediaQuery.paddingOf(context).top,
                      8,
                      0,
                    ),
                    child: SizedBox(
                      height: BaseScreen.alturaCabecalho,
                      child: Row(
                        children: [
                          Expanded(child: Saudacao(_saudacao)),
                          _buildMenu(),
                        ],
                      ),
                    ),
                  ),
                ),
                const Expanded(
                  child: KombiCarregando(texto: 'Buscando as delícias...'),
                ),
              ],
            )
          : NotificationListener<ScrollNotification>(
              onNotification: (ScrollNotification scrollInfo) {
                if (scrollInfo.metrics.axis != Axis.vertical) return false;
                // Marcar que o usuário já rolou a tela (sem setState para evitar rebuild)
                if (scrollInfo.metrics.pixels > 50 && !_hasScrolledDown) {
                  _hasScrolledDown = true;
                }
                if (scrollInfo.metrics.pixels > 50 && _showScrollIndicator) {
                  _hideScrollIndicator();
                }
                return false; // Permitir que outras notificações continuem
              },
              child: Stack(
                children: [
                  RefreshIndicator(
                    onRefresh: _refreshData,
                    displacement: 60,
                    edgeOffset: MediaQuery.paddingOf(context).top + 120,
                    backgroundColor: AppCores.preto,
                    color: Colors.white,
                    child: CustomScrollView(
                      key: const PageStorageKey<String>('homeScrollView'),
                      controller: _scrollController,
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverPersistentHeader(
                          pinned: true,
                          delegate: _cabecalho(),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 10)),
                        SliverToBoxAdapter(child: _buildCategorias()),
                        SliverPersistentHeader(
                          pinned: true,
                          delegate: BuscaFixa(busca: _buildBusca()),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 14)),
                        ListenableBuilder(
                          listenable: Listenable.merge([
                            _searchQueryNotifier,
                            _selectedCategoryNotifier,
                          ]),
                          builder: (context, _) {
                            // Não mostrar seções em Favoritos ou durante busca
                            final esconde =
                                _searchQuery.isNotEmpty ||
                                _selectedCategory == 'Favoritos';
                            return SliverMainAxisGroup(
                              slivers: esconde
                                  ? const []
                                  : _buildSpecialSections(),
                            );
                          },
                        ),
                        ListenableBuilder(
                          listenable: Listenable.merge([
                            _searchQueryNotifier,
                            _selectedCategoryNotifier,
                          ]),
                          builder: (context, _) => SliverToBoxAdapter(
                            child: TituloSecao(
                              _searchQuery.isNotEmpty
                                  ? 'Resultados da busca'
                                  : _selectedCategory == 'Todos'
                                  ? 'Cardápio completo'
                                  : _selectedCategory,
                              direita: _buildOrdenacao(),
                            ),
                          ),
                        ),
                        ListenableBuilder(
                          listenable: Listenable.merge([
                            _searchQueryNotifier,
                            _selectedCategoryNotifier,
                            _sortOptionNotifier,
                          ]),
                          builder: (context, _) => _filteredProducts.isEmpty
                              ? SliverToBoxAdapter(child: _buildVazio())
                              : _buildLista(),
                        ),
                        SliverToBoxAdapter(
                          child: SizedBox(
                            height:
                                96 +
                                scrollIndicatorBottomOffset(
                                  context,
                                  baseOffset: 0,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_showScrollIndicator)
                    Positioned(
                      bottom: _scrollIndicatorBottomOffset(context),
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
            ),
    );
  }

  Future<void> _onProductTap(Map<String, dynamic> produto) async {
    if (!_isProductAvailable(produto)) {
      _showUnavailableProductMessage();
      return;
    }

    if (widget.isGuestMode) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Faça login para interagir com produtos'),
          action: SnackBarAction(
            label: 'Login',
            textColor: Colors.green,
            onPressed: () {
              Navigator.pushNamedAndRemoveUntil(
                context,
                '/auth',
                (route) => false,
              );
            },
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    } else {
      // Navegar para a tela de detalhes do produto
      try {
        debugPrint('🔗 Navegando para detalhes do produto: ${produto['nome']}');
        final result = await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ProductDetailScreen(produto: produto),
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
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _showAdminOptions(Map<String, dynamic> produto) async {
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
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Text(
                produto['nome'],
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              ListTile(
                leading: const Icon(Icons.edit, color: Colors.blue),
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
                  color: Colors.red,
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
    if (!mounted) return;
    if (action == 'edit') await _showEditProductDialog(produto);
    if (action == 'delete') _showDeleteConfirmation(produto);
  }

  Future<void> _showEditProductDialog(Map<String, dynamic> produto) async {
    if (!mounted || _isOpeningProductEditor) return;
    _isOpeningProductEditor = true;
    try {
      final categories = _categorias.isNotEmpty
          ? List<Map<String, dynamic>>.from(_categorias)
          : List<Map<String, dynamic>>.from(
              await Supabase.instance.client
                  .from('categorias')
                  .select()
                  .order('ordem')
                  .order('id')
                  .timeout(const Duration(seconds: 10)),
            );
      if (!mounted) return;
      final latest =
          _produtos
              .where((p) => p['id'].toString() == produto['id'].toString())
              .firstOrNull ??
          produto;
      await showDialog<void>(
        context: context,
        useRootNavigator: true,
        builder: (_) => EditProductDialog(
          produto: Map<String, dynamic>.from(latest),
          categorias: categories,
          onProductUpdated: () =>
              _scheduleCatalogReload(preserveScrollPosition: true),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível abrir o produto. Tente novamente.'),
          ),
        );
      }
    } finally {
      _isOpeningProductEditor = false;
    }
  }

  Future<void> _showDeleteConfirmation(Map<String, dynamic> produto) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar Exclusão'),
        content: Text(
          'Tem certeza que deseja excluir o produto "${produto['nome']}"?',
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
                  color: Colors.black,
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
      await _deleteProduct(produto);
    }
  }

  Future<void> _deleteProduct(Map<String, dynamic> produto) async {
    try {
      await Supabase.instance.client
          .from('produtos')
          .delete()
          .eq('id', produto['id']);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Produto excluído com sucesso!'),
            backgroundColor: Colors.green,
          ),
        );

        // Recarregar dados
        await _refreshData();
      }
    } catch (e) {
      if (mounted) {
        if (_isConnectionError(e)) {
          _showConnectionErrorSnackbar();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Erro ao excluir produto: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  void _showAddOptionsDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text(
            'O que deseja adicionar?',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black),
          ),
          content: const Text(
            'Selecione uma opção para adicionar ao aplicativo:',
            style: TextStyle(color: Colors.grey),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                _showAddProductDialog();
              },
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.fastfood, color: Colors.orange[600]),
                  const SizedBox(width: 8),
                  const Text(
                    'Produto',
                    style: TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                _showAddCategoryDialog();
              },
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    'assets/icons/menu/add_category.png',
                    width: 24,
                    height: 24,
                  ),
                  const SizedBox(width: 8),
                  const Flexible(
                    child: Text(
                      'Categoria',
                      style: TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  void _showAddProductDialog() {
    showDialog(
      context: context,
      builder: (context) =>
          AddProductDialog(categorias: _categorias, onProductAdded: _loadData),
    );
  }

  void _showAddCategoryDialog() {
    showDialog(
      context: context,
      builder: (context) => AddCategoryDialog(onCategoryAdded: _loadData),
    );
  }

  Future<void> _toggleFavorite(Map<String, dynamic> produto) async {
    final productId = produto['id'].toString();
    final wasFavorite = _favoritesService.isFavorite(productId);
    FavoriteHeartAnimation.showWithOverlay(
      Overlay.of(context, rootOverlay: true),
      isFavoriting: !wasFavorite,
    );
    unawaited(
      _audioPlayer
          .play(
            AssetSource(
              wasFavorite
                  ? 'sounds/favorite_off.wav'
                  : 'sounds/favorite_on.wav',
            ),
            mode: PlayerMode.lowLatency,
          )
          .catchError((_) {}),
    );
    await _favoritesService.toggleFavorite(productId);
    if (!mounted) return;
    setState(() {});

    AppSnackBar.showBottom(
      context,
      duration: const Duration(seconds: 1),
      backgroundColor: wasFavorite ? Colors.grey.shade700 : Colors.red,
      avoidAdminFab: !widget.isGuestMode && _isAdmin,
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
                  : 'Adicionado aos favoritos',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _buyNow(Map<String, dynamic> produto) async {
    if (!_isProductAvailable(produto)) {
      _showUnavailableProductMessage();
      return;
    }
    await ProductActionHelper.buyNow(
      context: context,
      cartService: _cartService,
      produto: produto,
    );
  }

  Future<void> _addToCart(Map<String, dynamic> produto) async {
    if (!_isProductAvailable(produto)) {
      _showUnavailableProductMessage();
      return;
    }
    try {
      await ProductActionHelper.addToCart(
        context: context,
        cartService: _cartService,
        produto: produto,
        onViewCart: _openCartPage,
        avoidAdminFab: !widget.isGuestMode && _isAdmin,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Widget _buildProductCard(Map<String, dynamic> produto) {
    return CartaoProduto(
      produto: produto,
      formato: FormatoCartao.destaque,
      aoAbrir: () => _onProductTap(produto),
      aoSegurar: (!widget.isGuestMode && _isAdmin)
          ? () => _showAdminOptions(produto)
          : null,
      aoComprar: () => _buyNow(produto),
      aoCarrinho: () => _addToCart(produto),
      favorito: _favoritesService.isFavorite(produto['id'].toString()),
      aoFavoritar: () => _toggleFavorite(produto),
    );
  }

  // Métodos de admin para categorias
  void _showCategoryAdminOptions(Map<String, dynamic> categoria) {
    showModalBottomSheet(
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
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: Center(
                      child:
                          categoria['icone'] != null &&
                              categoria['icone'].toString().startsWith('asset:')
                          ? _buildCategoryIconWidget(
                              categoria['icone'],
                              size: 24,
                            )
                          : Text(
                              categoria['icone'] ?? '📦',
                              style: const TextStyle(fontSize: 24),
                            ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      categoria['nome'],
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              ListTile(
                leading: const Icon(Icons.edit, color: Colors.blue),
                title: const Text('Editar Categoria'),
                onTap: () {
                  Navigator.pop(context);
                  _showEditCategoryDialog(categoria);
                },
              ),
              const Divider(),
              ListTile(
                leading: Image.asset(
                  'assets/icons/menu/delete_button.png',
                  width: 24,
                  height: 24,
                  color: Colors.black,
                ),
                title: const Text('Excluir Categoria'),
                onTap: () {
                  Navigator.pop(context);
                  _showDeleteCategoryConfirmation(categoria);
                },
              ),
              const SizedBox(height: 10),
            ],
          ),
        );
      },
    );
  }

  void _showEditCategoryDialog(Map<String, dynamic> categoria) {
    final nomeController = TextEditingController(text: categoria['nome'] ?? '');
    final iconeController = TextEditingController(
      text: categoria['icone'] ?? '',
    );
    bool isAtivo = categoria['ativo'] ?? true;
    final iconeOriginal = categoria['icone'] ?? '📦';

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        key: const Key('edit_category_dialog'),
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Colors.purple, Colors.purple],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                const Icon(Icons.edit, color: Colors.white, size: 28),
                const SizedBox(width: 12),
                SizedBox(
                  width: 28,
                  height: 28,
                  child: CategoryIconWidget(icone: iconeOriginal, size: 24),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Editar ${categoria['nome']}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: MediaQuery.of(context).size.width * 0.8,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 20),
                  // Campo Nome - Obrigatório
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.purple[50],
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.purple[200]!),
                    ),
                    child: TextField(
                      controller: nomeController,
                      decoration: const InputDecoration(
                        labelText: 'Nome da Categoria',
                        labelStyle: TextStyle(
                          color: Colors.purple,
                          fontWeight: FontWeight.w600,
                        ),
                        prefixIcon: Icon(Icons.category, color: Colors.purple),
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.all(16),
                        helperText: 'Obrigatório',
                        helperStyle: TextStyle(color: Colors.purple),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Campo Ícone - Opcional
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.grey[50],
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.grey[300]!),
                    ),
                    child: TextField(
                      controller: iconeController,
                      onChanged: (value) {
                        // Atualizar preview quando o valor mudar
                        setDialogState(() {});
                      },
                      style: const TextStyle(color: AppCores.preto),
                      decoration: InputDecoration(
                        labelText: 'Ícone (Emoji ou asset)',
                        labelStyle: const TextStyle(
                          color: AppCores.preto,
                          fontWeight: FontWeight.w500,
                        ),
                        prefixIcon: Padding(
                          padding: const EdgeInsets.all(12),
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: CategoryIconWidget(
                              icone: iconeController.text.isEmpty
                                  ? iconeOriginal
                                  : iconeController.text,
                              size: 24,
                            ),
                          ),
                        ),
                        hintText: '🍰 ou asset:assets/icons/icone.svg',
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.all(16),
                        helperText:
                            iconeController.text.startsWith('asset:') ||
                                (iconeController.text.isEmpty &&
                                    iconeOriginal.startsWith('asset:'))
                            ? 'Ícone padrão do asset (coloque um emoji para substituir)'
                            : 'Emoji ou caminho do asset',
                        helperStyle: const TextStyle(color: AppCores.apoio),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Preview do ícone
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue[50],
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.blue[200]!),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.preview, color: Colors.blue, size: 20),
                        const SizedBox(width: 8),
                        const Text(
                          'Preview:',
                          style: TextStyle(
                            color: Colors.blue,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.blue[100]!),
                          ),
                          child: CategoryIconWidget(
                            icone: iconeController.text.isEmpty
                                ? iconeOriginal
                                : iconeController.text,
                            size: 32,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  // Configurações da Categoria
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.purple[50],
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.purple[200]!),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.settings,
                              color: Colors.purple,
                              size: 20,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Configurações',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Colors.purple,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Text(
                              'Categoria Ativa',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const Spacer(),
                            Switch(
                              value: isAtivo,
                              activeThumbColor: Colors.purple,
                              onChanged: (value) {
                                setDialogState(() {
                                  isAtivo = value;
                                });
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset(
                          'assets/icons/menu/cancel_button.png',
                          width: 18,
                          height: 18,
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'Cancelar',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      if (nomeController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('O nome da categoria é obrigatório'),
                            backgroundColor: Colors.red,
                          ),
                        );
                        return;
                      }

                      final navigator = Navigator.of(context);
                      final messenger = ScaffoldMessenger.of(context);

                      try {
                        final iconeValue = iconeController.text.trim();
                        final updateData = {
                          'nome': nomeController.text.trim(),
                          'icone': iconeValue.isEmpty
                              ? (iconeOriginal.startsWith('asset:')
                                    ? iconeOriginal
                                    : '')
                              : iconeValue,
                          'ativo': isAtivo,
                        };

                        // Garantir que o ID seja int
                        final catId = categoria['id'];
                        final catIdInt = catId is int
                            ? catId
                            : int.parse(catId.toString());

                        debugPrint(
                          '📝 Atualizando categoria ID: $catIdInt com dados: $updateData',
                        );

                        bool updated = false;
                        try {
                          // Tentar update direto primeiro, com .select() para verificar se realmente atualizou
                          final result = await Supabase.instance.client
                              .from('categorias')
                              .update(updateData)
                              .eq('id', catIdInt)
                              .select();
                          debugPrint('📝 Resultado update direto: $result');
                          updated = (result as List).isNotEmpty;
                        } catch (updateError) {
                          debugPrint('❌ Update direto falhou: $updateError');
                        }

                        if (!updated) {
                          debugPrint(
                            '⚠️ Update direto não atualizou - tentando RPC...',
                          );
                          // Fallback: tentar via RPC que bypassa RLS
                          try {
                            await Supabase.instance.client.rpc(
                              'update_categoria_admin',
                              params: {
                                'categoria_id': catIdInt,
                                'novo_nome': updateData['nome'],
                                'novo_icone': updateData['icone'],
                                'novo_ativo': updateData['ativo'],
                              },
                            );
                            debugPrint('✅ Update via RPC bem-sucedido');
                          } catch (rpcError) {
                            debugPrint('❌ RPC update também falhou: $rpcError');
                            final rpcErrorMsg = rpcError
                                .toString()
                                .toLowerCase();
                            if (rpcErrorMsg.contains('function') &&
                                rpcErrorMsg.contains('does not exist')) {
                              debugPrint(
                                '⚠️ Função update_categoria_admin não existe no Supabase!',
                              );
                              throw Exception(
                                'Função de atualização não encontrada no servidor. '
                                'Execute o SQL update_categoria_admin.sql no Supabase.',
                              );
                            }
                            rethrow;
                          }
                        }

                        if (mounted) {
                          navigator.pop();
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Categoria atualizada com sucesso!',
                              ),
                              backgroundColor: Colors.green,
                            ),
                          );
                          _refreshData();
                        }
                      } catch (e) {
                        if (mounted) {
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text('Erro ao atualizar categoria: $e'),
                              backgroundColor: Colors.red,
                            ),
                          );
                        }
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.purple,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: const Text('Salvar Alterações'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showDeleteCategoryConfirmation(
    Map<String, dynamic> categoria,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar Exclusão'),
        content: Text(
          'Tem certeza que deseja excluir a categoria "${categoria['nome']}"?\n\n'
          '⚠️ Produtos associados a esta categoria poderão ficar sem categoria!',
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
                  color: Colors.black,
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
      await _deleteCategory(categoria);
    }
  }

  Future<void> _deleteCategory(Map<String, dynamic> categoria) async {
    final catId = categoria['id'];
    final catIdInt = catId is int ? catId : int.parse(catId.toString());

    debugPrint(
      '🗑️ [_deleteCategory] Iniciando exclusão - id: $catIdInt, nome: ${categoria['nome']}',
    );

    try {
      // Tentar delete direto primeiro
      debugPrint('🗑️ [_deleteCategory] Tentando delete direto...');
      final deleteResult = await Supabase.instance.client
          .from('categorias')
          .delete()
          .eq('id', catIdInt)
          .select();

      debugPrint(
        '🗑️ [_deleteCategory] Resultado do delete direto: $deleteResult',
      );

      // Se o delete não retornou nada, pode ser que o RLS bloqueou
      if (deleteResult.isEmpty) {
        debugPrint(
          '⚠️ [_deleteCategory] Delete direto retornou vazio - tentando RPC',
        );

        // Fallback: tentar via RPC que bypassa RLS
        try {
          debugPrint(
            '🗑️ [_deleteCategory] Chamando RPC delete_categoria_admin com id: $catIdInt',
          );
          await Supabase.instance.client.rpc(
            'delete_categoria_admin',
            params: {'categoria_id': catIdInt},
          );
          debugPrint('✅ [_deleteCategory] RPC delete bem-sucedido');
        } catch (rpcError) {
          debugPrint('❌ [_deleteCategory] RPC delete falhou: $rpcError');
          final rpcErrorMsg = rpcError.toString().toLowerCase();
          if (rpcErrorMsg.contains('foreign key') ||
              rpcErrorMsg.contains('23503') ||
              rpcErrorMsg.contains('referential integrity')) {
            throw Exception(
              'Não é possível excluir esta categoria porque existem produtos vinculados a ela.',
            );
          }
          // Se há múltiplas funções com o mesmo nome
          if (rpcErrorMsg.contains('could not choose') ||
              rpcErrorMsg.contains('multiple choices')) {
            throw Exception(
              'Erro de configuração no servidor. Contate o administrador.',
            );
          }
          rethrow;
        }
      } else {
        debugPrint('✅ [_deleteCategory] Delete direto bem-sucedido');
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Categoria excluída com sucesso!'),
            backgroundColor: Colors.green,
          ),
        );
        // Resetar categoria selecionada se era a que foi excluída
        if (_selectedCategoryNotifier.value == categoria['nome']) {
          _selectedCategoryNotifier.value = 'Todos';
        }
        _refreshData();
      }
    } catch (e) {
      debugPrint('❌ [_deleteCategory] Erro final: $e');
      if (mounted) {
        if (_isConnectionError(e)) {
          _showConnectionErrorSnackbar();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Erro ao excluir categoria: $e'),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 5),
            ),
          );
        }
      }
    }
  }
}

class _BotaoCategoria extends StatelessWidget {
  const _BotaoCategoria({
    required this.nome,
    required this.icone,
    required this.selecionada,
    required this.aoTocar,
    this.aoSegurar,
  });

  final String nome;
  final Widget icone;
  final bool selecionada;
  final VoidCallback aoTocar;
  final VoidCallback? aoSegurar;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selecionada,
    label: nome,
    excludeSemantics: true,
    onTap: aoTocar,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        aoTocar();
      },
      onLongPress: aoSegurar,
      child: SizedBox(
        width: 74,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              width: 54,
              height: 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selecionada ? AppCores.preto : Colors.white,
                borderRadius: BorderRadius.circular(selecionada ? 27 : 18),
                border: Border.all(
                  color: selecionada ? AppCores.preto : AppCores.linha,
                  width: selecionada ? 2 : 1,
                ),
              ),
              child: AnimatedScale(
                scale: selecionada ? 1.14 : 1,
                duration: const Duration(milliseconds: 420),
                curve: Curves.elasticOut,
                child: icone,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              nome,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTexto.corpo(
                12,
                peso: selecionada ? FontWeight.w700 : FontWeight.w500,
                altura: 1.2,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
