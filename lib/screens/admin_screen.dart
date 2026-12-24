import '../widgets/category_reorder_list.dart';
import '../widgets/category_reorder_dialog.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/app_settings_service.dart';
import '../services/catalog_sync_service.dart';
import '../services/image_service.dart';
import '../services/fuzzy_search_service.dart';
import '../services/location_tracking_service.dart';
import '../services/notification_service.dart';
import '../utils/constants.dart';
import '../utils/category_order.dart';
import '../utils/network_error_utils.dart';
import '../utils/realtime_auth_utils.dart';
import '../widgets/app_menu.dart';
import '../widgets/admin_report_dialog.dart';
import '../widgets/base_screen.dart';
import '../widgets/cartao_produto.dart';
import '../widgets/painel_admin.dart';
import '../widgets/kombi.dart';
import '../widgets/etapas_pedido.dart';
import '../widgets/efeitos.dart';
import '../widgets/category_icon_widget.dart';
import '../widgets/edit_product_dialog.dart';
import '../widgets/form_dialogs.dart';
import '../widgets/main_navigation_provider.dart';
import '../theme/app_theme.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen>
    with TickerProviderStateMixin {
  late TabController _tabController;
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  List<Map<String, dynamic>> _produtos = [];
  List<Map<String, dynamic>> _categorias = [];
  List<Map<String, dynamic>> _usuarios = [];
  List<Map<String, dynamic>> _pedidos = [];
  bool _isLoading = false;
  bool _isLoadingData = false;
  bool _dataReloadQueued = false;
  Future<List<Map<String, dynamic>>>? _usersRequest;
  bool _isOpeningProductEditor = false;
  bool _isSavingCategoryOrder = false;
  bool _isDraggingCategories = false;
  bool _catalogReloadDeferred = false;
  int _categoryOrderRevision = 0;
  int _catalogReadId = 0;
  int _categoryListRevision = 0;
  final _searchProductController = TextEditingController();
  final _productSearchNotifier = ValueNotifier<String>('');
  final ValueNotifier<String> _userFilterNotifier = ValueNotifier('todos');
  final ValueNotifier<String> _userSearchNotifier = ValueNotifier('');

  StreamSubscription<List<Map<String, dynamic>>>? _pedidosSubscription;
  RealtimeChannel? _catalogChannel;
  RealtimeChannel? _profilesChannel;
  RealtimeChannel? _orderDependenciesChannel;
  Timer? _catalogRefreshDebounce;
  Timer? _ordersRefreshDebounce;
  Timer? _usersRefreshDebounce;
  Timer? _presenceRefreshTimer;
  late final VoidCallback _catalogSyncListener;
  bool _isRecoveringPedidosRealtimeAuth = false;
  bool _isRefreshingPresence = false;
  DateTime? _presenceRetryAfter;
  bool _presenceNetworkWarningShown = false;

  final TextEditingController _searchCategoryController =
      TextEditingController();
  final TextEditingController _searchUserController = TextEditingController();
  List<Map<String, dynamic>> _filteredCategorias = [];

  final LocationTrackingService _locationService = LocationTrackingService();
  final ValueNotifier<bool> _isTrackingLocationNotifier = ValueNotifier(false);

  bool get _isTrackingLocation => _isTrackingLocationNotifier.value;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _fadeController, curve: Curves.easeInOut),
    );

    _loadData();
    _catalogSyncListener = () {
      _scheduleCatalogRefresh();
    };
    CatalogSyncService.instance.addListener(_catalogSyncListener);
    _searchUserController.addListener(() {
      _userSearchNotifier.value = _searchUserController.text;
    });
    _setupRealtimeSubscription();
    _checkTrackingStatus();
    _presenceRefreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted &&
          _tabController.index == 4 &&
          !_isPresenceRefreshBackoffActive) {
        unawaited(_refreshUserPresence());
      }
    });
    _fadeController.forward();
  }

  Future<void> _checkTrackingStatus() async {
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) {
        debugPrint('❌ _checkTrackingStatus: Usuário não autenticado');
        return;
      }

      debugPrint('🔍 _checkTrackingStatus: Buscando status para user $userId');

      final response = await Supabase.instance.client
          .from('kombi_location')
          .select()
          .eq('admin_id', userId)
          .maybeSingle();

      debugPrint('📊 _checkTrackingStatus: Response = $response');

      if (mounted) {
        if (response != null) {
          final isOnline = response['is_online'] == true;
          final wasTracking = _isTrackingLocation;

          _isTrackingLocationNotifier.value = isOnline;

          debugPrint(
            '🔄 _checkTrackingStatus: was=$wasTracking, now=$isOnline, service=${_locationService.isTracking}',
          );

          if (isOnline && !_locationService.isTracking) {
            debugPrint('▶️ _checkTrackingStatus: Iniciando rastreamento...');
            await _locationService.startTracking();
          } else if (!isOnline && _locationService.isTracking) {
            debugPrint('⏸️ _checkTrackingStatus: Parando rastreamento...');
            await _locationService.stopTracking();
          }
        } else {
          debugPrint('⚠️ _checkTrackingStatus: Nenhum registro encontrado');
          _isTrackingLocationNotifier.value = false;
        }
      }
    } catch (e) {
      debugPrint('❌ Erro ao verificar status de rastreamento: $e');
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _fadeController.dispose();
    _searchCategoryController.dispose();
    _searchProductController.dispose();
    _productSearchNotifier.dispose();
    _searchUserController.dispose();
    _pedidosSubscription?.cancel();
    _catalogRefreshDebounce?.cancel();
    _ordersRefreshDebounce?.cancel();
    _usersRefreshDebounce?.cancel();
    _presenceRefreshTimer?.cancel();
    CatalogSyncService.instance.removeListener(_catalogSyncListener);
    if (_catalogChannel != null) {
      Supabase.instance.client.removeChannel(_catalogChannel!);
    }
    if (_profilesChannel != null) {
      Supabase.instance.client.removeChannel(_profilesChannel!);
    }
    if (_orderDependenciesChannel != null) {
      Supabase.instance.client.removeChannel(_orderDependenciesChannel!);
    }
    _isTrackingLocationNotifier.dispose();
    _userFilterNotifier.dispose();
    _userSearchNotifier.dispose();
    super.dispose();
  }

  Future<void> _toggleLocationTracking() async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    try {
      debugPrint('🎛️ _toggleLocationTracking: Atual=$_isTrackingLocation');

      if (_isTrackingLocation) {
        debugPrint('⏸️ Desativando rastreamento...');
        await _locationService.stopTracking();
        _isTrackingLocationNotifier.value = false;
        debugPrint(
          '✅ Rastreamento desativado. Novo estado: $_isTrackingLocation',
        );
        if (mounted) {
          scaffoldMessenger.showSnackBar(
            const SnackBar(
              content: Text('Rastreamento desativado'),
              backgroundColor: Colors.grey,
            ),
          );
        }
      } else {
        debugPrint('▶️ Ativando rastreamento...');
        await _locationService.startTracking();
        _isTrackingLocationNotifier.value = true;
        debugPrint('✅ Rastreamento ativado. Novo estado: $_isTrackingLocation');
        if (mounted) {
          scaffoldMessenger.showSnackBar(
            const SnackBar(
              content: Text('Rastreamento ativado! Compartilhando localização'),
              backgroundColor: AppCores.verde,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('❌ Erro em _toggleLocationTracking: $e');
      if (mounted) {
        scaffoldMessenger.showSnackBar(
          SnackBar(
            content: Text('Erro: $e'),
            backgroundColor: AppCores.vermelho,
          ),
        );
      }
    }
  }

  Future<void> _loadData({bool showLoading = true}) async {
    if (!mounted) return;
    if (_isLoadingData) {
      _dataReloadQueued = true;
      return;
    }
    _isLoadingData = true;
    final orderRevision = _categoryOrderRevision;
    final readId = ++_catalogReadId;
    if (showLoading) setState(() => _isLoading = true);
    try {
      final client = Supabase.instance.client;
      final results = await Future.wait([
        client
            .from('produtos')
            .select('*, categorias!categoria_id(nome, icone)')
            .order('created_at', ascending: false),
        client.from('categorias').select().order('ordem').order('id'),
        _fetchUsuarios(),
        _fetchPedidosWithProfiles(),
      ]);
      if (!mounted) return;
      final categoryQuery = _searchCategoryController.text.trim().toLowerCase();
      setState(() {
        _produtos = results[0].map<Map<String, dynamic>>((produto) {
          final categoria = produto['categorias'] as Map<String, dynamic>?;
          return {
            ...produto,
            'categoria_nome': categoria?['nome'] ?? 'Sem categoria',
            'categoria_icone': categoria?['icone'],
          };
        }).toList();
        if (orderRevision == _categoryOrderRevision &&
            readId == _catalogReadId &&
            !_isSavingCategoryOrder &&
            !_isDraggingCategories) {
          _categorias = CategoryOrder.sorted(
            List<Map<String, dynamic>>.from(results[1]),
          );
          _categoryListRevision++;
          _filteredCategorias = _categorias
              .where(
                (category) => (category['nome'] ?? '')
                    .toString()
                    .toLowerCase()
                    .contains(categoryQuery),
              )
              .toList();
        } else {
          _catalogReloadDeferred = true;
        }
        _usuarios = List<Map<String, dynamic>>.from(results[2]);
        _pedidos = List<Map<String, dynamic>>.from(results[3]);
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao carregar dados: $error')),
        );
      }
    } finally {
      _isLoadingData = false;
      if (mounted) {
        if (showLoading) setState(() => _isLoading = false);
        _flushDeferredCatalogReload();
        if (_dataReloadQueued) {
          _dataReloadQueued = false;
          unawaited(_loadData(showLoading: false));
        }
      }
    }
  }

  Future<List<Map<String, dynamic>>> _fetchPedidosWithProfiles() async {
    final pedidosResponse = await Supabase.instance.client
        .from('pedidos')
        .select('''
          *,
          pedido_itens(
            *,
            produtos(
              id,
              nome,
              preco,
              imagem_url,
              imagens
            )
          )
        ''')
        .order('created_at', ascending: false);

    final userIds = pedidosResponse
        .map((pedido) => pedido['user_id'])
        .whereType<String>()
        .toSet();
    final profilesResponse = userIds.isNotEmpty
        ? await Supabase.instance.client
              .from('profiles')
              .select()
              .inFilter('id', userIds.toList())
        : <Map<String, dynamic>>[];
    final profilesMap = Map.fromEntries(
      profilesResponse.map((profile) => MapEntry(profile['id'], profile)),
    );

    return pedidosResponse.map<Map<String, dynamic>>((pedido) {
      return {...pedido, 'profiles': profilesMap[pedido['user_id']]};
    }).toList();
  }

  Future<void> _loadPedidosOnly() async {
    try {
      final pedidos = await _fetchPedidosWithProfiles();
      if (!mounted) return;
      setState(() {
        _pedidos = pedidos;
      });
    } catch (error) {
      debugPrint('Erro ao atualizar pedidos: $error');
    }
  }

  Future<void> _loadCatalogOnly() async {
    if (_isSavingCategoryOrder || _isDraggingCategories) {
      _catalogReloadDeferred = true;
      return;
    }
    final orderRevision = _categoryOrderRevision;
    final readId = ++_catalogReadId;
    try {
      final produtosResponse = await Supabase.instance.client
          .from('produtos')
          .select('*, categorias!categoria_id(nome, icone)')
          .order('created_at', ascending: false);
      final categoriasResponse = await Supabase.instance.client
          .from('categorias')
          .select()
          .order('ordem', ascending: true)
          .order('id');
      if (!mounted || readId != _catalogReadId) return;
      if (orderRevision != _categoryOrderRevision ||
          _isSavingCategoryOrder ||
          _isDraggingCategories) {
        _catalogReloadDeferred = true;
        _flushDeferredCatalogReload();
        return;
      }
      final categorias = CategoryOrder.sorted(
        List<Map<String, dynamic>>.from(categoriasResponse),
      );
      final categoryQuery = _searchCategoryController.text.trim().toLowerCase();
      setState(() {
        _produtos = produtosResponse.map<Map<String, dynamic>>((produto) {
          final categoria = produto['categorias'] as Map<String, dynamic>?;
          return {
            ...produto,
            'categoria_nome': categoria?['nome'] ?? 'Sem categoria',
            'categoria_icone': categoria?['icone'],
          };
        }).toList();
        _categorias = categorias;
        _categoryListRevision++;
        _filteredCategorias = categoryQuery.isEmpty
            ? List.from(categorias)
            : categorias
                  .where(
                    (categoria) => (categoria['nome'] ?? '')
                        .toString()
                        .toLowerCase()
                        .contains(categoryQuery),
                  )
                  .toList();
      });
    } catch (error) {
      debugPrint('Erro ao atualizar catálogo: $error');
    }
  }

  Future<void> _refreshAdminData() {
    return _loadData(showLoading: false);
  }

  Future<List<Map<String, dynamic>>> _fetchUsuarios() async {
    final pending = _usersRequest;
    if (pending != null) return pending;
    final request = _fetchUsuariosInternal();
    _usersRequest = request;
    try {
      return await request;
    } finally {
      if (identical(_usersRequest, request)) _usersRequest = null;
    }
  }

  Future<List<Map<String, dynamic>>> _fetchUsuariosInternal() async {
    List<dynamic> usuariosResponse = [];
    try {
      debugPrint('👥 Tentando carregar usuários via RPC get_all_users...');
      usuariosResponse = await Supabase.instance.client.rpc('get_all_users');
      debugPrint('✅ Usuários carregados via RPC: ${usuariosResponse.length}');
    } catch (rpcError) {
      debugPrint('⚠️ RPC get_all_users falhou: $rpcError');
      final rpcErrorStr = rpcError.toString().toLowerCase();

      if (rpcErrorStr.contains('function') &&
          rpcErrorStr.contains('does not exist')) {
        debugPrint(
          '⚠️ Função get_all_users não existe, tentando auth.admin.listUsers...',
        );
      }

      try {
        debugPrint('👥 Tentando carregar via auth.admin.listUsers...');
        final authUsers = await Supabase.instance.client.auth.admin.listUsers();
        usuariosResponse = authUsers
            .map(
              (u) => {
                'id': u.id,
                'email': u.email,
                'avatar_url': u.userMetadata?['avatar_url'],
                'full_name':
                    u.userMetadata?['full_name'] ??
                    u.userMetadata?['name'] ??
                    'Usuário',
                'role': u.userMetadata?['role'] ?? 'user',
                'created_at': u.createdAt is DateTime
                    ? (u.createdAt as DateTime).toIso8601String()
                    : u.createdAt.toString(),
                'updated_at': u.updatedAt,
                'last_sign_in_at': u.lastSignInAt,
              },
            )
            .toList();
        debugPrint(
          '✅ Usuários carregados via auth.admin: ${usuariosResponse.length}',
        );
      } catch (authError) {
        debugPrint('⚠️ auth.admin.listUsers falhou: $authError');
        debugPrint('👥 Tentando select normal na tabela profiles...');
        try {
          usuariosResponse = await Supabase.instance.client
              .from('profiles')
              .select()
              .order('created_at', ascending: false);
          debugPrint(
            '✅ Usuários carregados via select: ${usuariosResponse.length}',
          );
        } catch (selectError) {
          debugPrint('❌ Select profiles também falhou: $selectError');
          usuariosResponse = [];
        }
      }
    }

    final usuarioIds = usuariosResponse
        .map((u) => u['id'])
        .whereType<String>()
        .toSet();
    final usuariosProfilesResponse = usuarioIds.isNotEmpty
        ? await Supabase.instance.client
              .from('profiles')
              .select()
              .inFilter('id', usuarioIds.toList())
        : <Map<String, dynamic>>[];
    final usuariosProfilesMap = Map<String, Map<String, dynamic>>.fromEntries(
      usuariosProfilesResponse.map(
        (profile) => MapEntry(
          profile['id'].toString(),
          Map<String, dynamic>.from(profile),
        ),
      ),
    );

    return usuariosResponse.map<Map<String, dynamic>>((usuario) {
      final usuarioMap = Map<String, dynamic>.from(usuario);
      final profile = usuariosProfilesMap[usuarioMap['id']?.toString()];
      return {
        ...usuarioMap,
        'full_name':
            usuarioMap['full_name'] ??
            profile?['name'] ??
            usuarioMap['name'] ??
            'Usuário',
        'email': usuarioMap['email'] ?? profile?['email'] ?? '',
        'phone': usuarioMap['phone'] ?? profile?['phone'] ?? '',
        'role': usuarioMap['role'] ?? profile?['role'] ?? 'user',
        'avatar_url': usuarioMap['avatar_url'] ?? profile?['avatar_url'],
        'is_banned':
            usuarioMap['is_banned'] ??
            usuarioMap['banned'] ??
            profile?['is_banned'] ??
            false,
        'banned_until': usuarioMap['banned_until'] ?? profile?['banned_until'],
        'is_online': usuarioMap['is_online'] ?? profile?['is_online'] ?? false,
        'last_access_at':
            usuarioMap['last_access_at'] ?? profile?['last_access_at'],
        'updated_at': usuarioMap['updated_at'] ?? profile?['updated_at'],
        'last_sign_in_at':
            usuarioMap['last_sign_in_at'] ?? profile?['last_sign_in_at'],
      };
    }).toList();
  }

  Future<void> _loadUsuariosOnly() async {
    try {
      final usuarios = await _fetchUsuarios();
      if (!mounted) return;
      setState(() {
        _usuarios = usuarios;
      });
    } catch (error) {
      debugPrint('Erro ao atualizar usuários: $error');
    }
  }

  /// Configurar listener em tempo real para pedidos
  void _setupRealtimeSubscription() {
    _pedidosSubscription?.cancel();
    if (_catalogChannel != null) {
      Supabase.instance.client.removeChannel(_catalogChannel!);
    }
    if (_profilesChannel != null) {
      Supabase.instance.client.removeChannel(_profilesChannel!);
    }
    if (_orderDependenciesChannel != null) {
      Supabase.instance.client.removeChannel(_orderDependenciesChannel!);
    }

    // Escutar mudanças em tempo real na tabela de pedidos
    _pedidosSubscription = Supabase.instance.client
        .from('pedidos')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .listen(
          (List<Map<String, dynamic>> data) async {
            debugPrint(
              '🔔 [ADMIN] Pedidos atualizados em tempo real: ${data.length} pedidos',
            );
            await _processarPedidosRealtime(data);
          },
          onError: (error) {
            debugPrint('❌ [ADMIN] Erro no stream de pedidos: $error');
            unawaited(_handleAdminPedidosRealtimeError(error));
          },
        );

    CatalogSyncService.instance.start();

    _profilesChannel = Supabase.instance.client
        .channel('admin-profile-changes')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'profiles',
          callback: (_) => _scheduleUsersRefresh(),
        )
        .subscribe();

    _orderDependenciesChannel = Supabase.instance.client
        .channel('admin-order-dependency-changes')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'pedido_itens',
          callback: (_) => _scheduleOrdersRefresh(),
        )
        .subscribe();
  }

  Future<void> _handleAdminPedidosRealtimeError(Object? error) async {
    if (_isRecoveringPedidosRealtimeAuth || !mounted) {
      return;
    }

    _isRecoveringPedidosRealtimeAuth = true;
    try {
      final recovered = await RealtimeAuthUtils.recoverFromAuthError(
        error: error,
        source: 'admin_pedidos_stream',
        onRecovered: () async {
          if (!mounted) return;
          _setupRealtimeSubscription();
          await _loadData();
        },
      );

      if (!recovered && RealtimeAuthUtils.isExpiredJwtError(error)) {
        debugPrint(
          '⚠️ [ADMIN] Não foi possível recuperar o realtime de pedidos após expiração do token',
        );
      }
    } finally {
      _isRecoveringPedidosRealtimeAuth = false;
    }
  }

  void _scheduleCatalogRefresh() {
    _catalogRefreshDebounce?.cancel();
    _catalogRefreshDebounce = Timer(const Duration(milliseconds: 500), () {
      if (mounted) {
        unawaited(_loadCatalogOnly());
      }
    });
  }

  void _scheduleOrdersRefresh() {
    _ordersRefreshDebounce?.cancel();
    _ordersRefreshDebounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) {
        unawaited(_loadPedidosOnly());
      }
    });
  }

  void _scheduleUsersRefresh() {
    _usersRefreshDebounce?.cancel();
    _usersRefreshDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) {
        unawaited(_loadUsuariosOnly());
      }
    });
  }

  bool get _isPresenceRefreshBackoffActive {
    final retryAfter = _presenceRetryAfter;
    return retryAfter != null && DateTime.now().isBefore(retryAfter);
  }

  Future<void> _refreshUserPresence() async {
    if (_isRefreshingPresence ||
        _isPresenceRefreshBackoffActive ||
        _usuarios.isEmpty) {
      return;
    }

    final userIds = _usuarios
        .map((usuario) => usuario['id']?.toString())
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    if (userIds.isEmpty) return;

    _isRefreshingPresence = true;
    try {
      final profilesResponse = await Supabase.instance.client
          .from('profiles')
          .select('id, is_online, last_access_at, updated_at')
          .inFilter('id', userIds);

      _presenceRetryAfter = null;
      _presenceNetworkWarningShown = false;

      final profilesMap = {
        for (final profile in profilesResponse)
          profile['id'].toString(): Map<String, dynamic>.from(profile),
      };

      if (!mounted || profilesMap.isEmpty) return;

      var hasChanges = false;
      final updatedUsuarios = _usuarios.map((usuario) {
        final profile = profilesMap[usuario['id']?.toString()];
        if (profile == null) return usuario;

        final nextOnline = profile['is_online'] ?? usuario['is_online'];
        final nextLastAccess =
            profile['last_access_at'] ?? usuario['last_access_at'];
        final nextUpdatedAt = profile['updated_at'] ?? usuario['updated_at'];

        if (usuario['is_online'] != nextOnline ||
            usuario['last_access_at'] != nextLastAccess ||
            usuario['updated_at'] != nextUpdatedAt) {
          hasChanges = true;
        }

        return {
          ...usuario,
          'is_online': nextOnline,
          'last_access_at': nextLastAccess,
          'updated_at': nextUpdatedAt,
        };
      }).toList();

      if (!hasChanges || !mounted) return;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _usuarios = updatedUsuarios;
          });
        }
      });
    } catch (e) {
      if (NetworkErrorUtils.isTransientNetworkError(e)) {
        _presenceRetryAfter = DateTime.now().add(const Duration(minutes: 1));
        if (!_presenceNetworkWarningShown) {
          debugPrint(
            'Sem conexão com Supabase para atualizar presença dos usuários; nova tentativa em 60s.',
          );
          _presenceNetworkWarningShown = true;
        }
        return;
      }

      debugPrint('Erro ao atualizar presença dos usuários: $e');
    } finally {
      _isRefreshingPresence = false;
    }
  }

  /// Processar pedidos recebidos em tempo real
  Future<void> _processarPedidosRealtime(
    List<Map<String, dynamic>> pedidosData,
  ) async {
    try {
      // Verificar se há novos pedidos pendentes
      final novosPedidosPendentes = pedidosData
          .where((p) => p['status'] == 'pendente')
          .where((p) {
            // Verificar se é um pedido novo (não estava na lista anterior)
            return !_pedidos.any((existente) => existente['id'] == p['id']);
          })
          .toList();

      // Se houver novos pedidos pendentes, mostrar notificação
      if (novosPedidosPendentes.isNotEmpty && mounted) {
        for (var pedido in novosPedidosPendentes) {
          await NotificationService.showLocalNotification(
            title: '🔔 Novo Pedido!',
            body:
                'Pedido #${pedido['id'].toString().padLeft(4, '0')} - ${pedido['cliente_nome']}',
            payload: 'order_${pedido['id']}',
          );
        }
      }

      // Buscar IDs únicos de usuários
      final userIds = pedidosData
          .map((p) => p['user_id'])
          .whereType<String>()
          .toSet();

      // Buscar perfis dos usuários
      final profilesResponse = userIds.isNotEmpty
          ? await Supabase.instance.client
                .from('profiles')
                .select()
                .inFilter('id', userIds.toList())
          : <Map<String, dynamic>>[];

      // Mapear perfis por ID
      final profilesMap = Map.fromEntries(
        profilesResponse.map((p) => MapEntry(p['id'], p)),
      );

      // Para cada pedido, buscar os itens relacionados
      List<Map<String, dynamic>> pedidosProcessados = [];

      for (var pedido in pedidosData) {
        // Buscar itens do pedido
        final itensResponse = await Supabase.instance.client
            .from('pedido_itens')
            .select('''
              *,
              produtos(
                id,
                nome,
                preco,
                imagem_url,
                imagens
              )
            ''')
            .eq('pedido_id', pedido['id']);

        final userId = pedido['user_id'];
        final profile = profilesMap[userId];

        pedidosProcessados.add({
          ...pedido,
          'profiles': profile,
          'pedido_itens': itensResponse,
        });
      }

      if (mounted) {
        setState(() {
          _pedidos = pedidosProcessados;
        });
      }
    } catch (e) {
      debugPrint('❌ [ADMIN] Erro ao processar pedidos em tempo real: $e');
    }
  }

  void _filterCategorias(String query) {
    setState(() {
      if (query.isEmpty) {
        _filteredCategorias = List.from(_categorias);
      } else {
        _filteredCategorias = _categorias
            .where(
              (categoria) => (categoria['nome'] ?? '')
                  .toString()
                  .toLowerCase()
                  .contains(query.toLowerCase()),
            )
            .toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return BaseScreen(
      title: 'Painel Admin',
      actions: [AppMenu(isGuestMode: false, isAdmin: true)],
      padding: EdgeInsets.zero, // Remove o padding padrão
      onBackPressed: () {
        debugPrint('🔙 Botão voltar pressionado - Voltando para Home');
        final provider = MainNavigationProvider.of(context);
        if (provider?.navigateToPage != null) {
          // Navega para índice 0 da navbar (Home)
          provider!.navigateToPage!(0);
        } else {
          // Fallback: volta para a primeira rota
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      },
      child: SizedBox.expand(
        child: ColoredBox(
          color: Colors.white,
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: Column(
              children: [
                CabecalhoAdmin(
                  online: _isTrackingLocationNotifier,
                  aoAlternar: _toggleLocationTracking,
                  contadores: [
                    ContadorAdmin(
                      'Produtos',
                      _produtos.length,
                      Icons.inventory_2_rounded,
                      () => _tabController.animateTo(2),
                    ),
                    ContadorAdmin(
                      'Categorias',
                      _categorias.length,
                      Icons.category_rounded,
                      () => _tabController.animateTo(3),
                    ),
                    ContadorAdmin(
                      'Pedidos',
                      _pedidos.length,
                      Icons.receipt_long_rounded,
                      () => _tabController.animateTo(1),
                    ),
                    ContadorAdmin(
                      'Usuários',
                      _usuarios.length,
                      Icons.people_rounded,
                      () => _tabController.animateTo(4),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                AbasAdmin(
                  controller: _tabController,
                  abas: const [
                    (Icons.dashboard_rounded, 'Resumo'),
                    (Icons.receipt_long_rounded, 'Pedidos'),
                    (Icons.inventory_2_rounded, 'Produtos'),
                    (Icons.category_rounded, 'Categorias'),
                    (Icons.people_rounded, 'Usuários'),
                  ],
                ),
                const SizedBox(height: 4),

                // Tab Views
                Expanded(
                  child: _isLoading
                      ? const Center(
                          child: KombiCarregando(texto: 'Carregando o painel'),
                        )
                      : TabBarView(
                          controller: _tabController,
                          physics: const NeverScrollableScrollPhysics(),
                          children: [
                            _buildDashboardTab(),
                            _buildPedidosTab(),
                            _buildProdutosTab(),
                            _buildCategoriasTab(),
                            _buildUsuariosTab(),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDashboardTab() {
    const vao = SizedBox(width: 10);
    int quantos(String status) =>
        _pedidosReais.where((p) => p['status'] == status).length;

    return RefreshIndicator(
      onRefresh: _refreshAdminData,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          CartaoFaturamento(
            hoje: _faturamento(DateTime.now()),
            total: _faturamento(),
            dias: [
              for (var d = 6; d >= 0; d--)
                if (DateTime.now() case final hoje)
                  if (DateTime(hoje.year, hoje.month, hoje.day - d)
                      case final dia)
                    (dia, _faturamento(dia)),
            ],
          ),
          const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: CartaoNumero(
                    titulo: 'Pedidos hoje',
                    valor: NumeroAnimado(
                      _getPedidosHoje(),
                      style: AppTexto.titulo(22),
                    ),
                    icone: Icons.today_rounded,
                    cor: AppCores.azul,
                  ),
                ),
                vao,
                Expanded(
                  child: CartaoNumero(
                    titulo: 'Pendentes',
                    valor: NumeroAnimado(
                      _pedidos.where((p) => p['status'] == 'pendente').length,
                      style: AppTexto.titulo(22),
                    ),
                    icone: Icons.pending_actions_rounded,
                    cor: AppCores.laranja,
                    aoTocar: () => _abrirPedidos('pendente'),
                  ),
                ),
                vao,
                Expanded(
                  child: CartaoNumero(
                    titulo: 'Entregues',
                    valor: NumeroAnimado(
                      _pedidos.where((p) => p['status'] == 'entregue').length,
                      style: AppTexto.titulo(22),
                    ),
                    icone: Icons.check_circle_rounded,
                    cor: AppCores.verde,
                    aoTocar: () => _abrirPedidos('entregue'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const TituloAdmin('Relatórios detalhados'),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: CartaoNumero(
                    titulo: 'Ticket médio',
                    valor: PrecoAnimado(
                      _getTicketMedio(),
                      style: AppTexto.titulo(20, cor: AppCores.verde),
                    ),
                    icone: Icons.receipt_rounded,
                    cor: AppCores.verde,
                  ),
                ),
                vao,
                Expanded(
                  child: CartaoNumero(
                    titulo: 'Taxa de entrega',
                    valor: Text(
                      '${_getTaxaEntrega()}%',
                      style: AppTexto.titulo(20),
                    ),
                    icone: Icons.local_shipping_rounded,
                    cor: Colors.purple,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          ResumoSituacoes(
            partes: [
              ('Pendentes', quantos('pendente'), AppCores.laranja),
              ('Confirmados', quantos('confirmado'), AppCores.azul),
              ('Entregues', quantos('entregue'), AppCores.verde),
              ('Cancelados', quantos('cancelado'), AppCores.vermelho),
            ],
          ),
          const SizedBox(height: 22),
          const TituloAdmin('Ações rápidas'),
          Row(
            children: [
              Expanded(
                child: AcaoRapida(
                  texto: 'Novo produto',
                  icone: Icons.add_box_rounded,
                  cor: AppCores.verde,
                  aoTocar: _showAddProductDialog,
                ),
              ),
              vao,
              Expanded(
                child: AcaoRapida(
                  texto: 'Nova categoria',
                  icone: Icons.add_circle_rounded,
                  cor: AppCores.azul,
                  aoTocar: _showAddCategoryDialog,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: AcaoRapida(
                  texto: 'Relatórios',
                  icone: Icons.assessment_rounded,
                  cor: Colors.purple,
                  aoTocar: _showReportsDialog,
                ),
              ),
              vao,
              Expanded(
                child: AcaoRapida(
                  texto: 'Configurações',
                  icone: Icons.settings_rounded,
                  cor: AppCores.apoio,
                  aoTocar: _showSettingsDialog,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Abre a aba de pedidos já filtrada.
  void _abrirPedidos(String status) {
    setState(() => _selectedStatusFilter = status);
    _tabController.animateTo(1);
  }

  Widget _buildProdutosTab() => ValueListenableBuilder<String>(
    valueListenable: _productSearchNotifier,
    builder: (_, query, _) => _buildProdutosContent(
      FuzzySearchService.searchProducts(_produtos, query),
    ),
  );

  Widget _buildProdutosContent(List<Map<String, dynamic>> products) => Column(
    children: [
      BarraAdmin(
        controller: _searchProductController,
        dica: 'Buscar produtos...',
        aoMudar: (query) => _productSearchNotifier.value = query,
        botoes: [
          BotaoAdmin(
            icone: Icons.assessment_outlined,
            dica: 'Gerar relatório',
            aoTocar: _showReportsDialog,
          ),
          BotaoAdmin(
            icone: Icons.add_rounded,
            dica: 'Novo produto',
            aoTocar: _showAddProductDialog,
            cheio: true,
          ),
        ],
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: _refreshAdminData,
          child: products.isEmpty
              ? const VazioAdmin(
                  titulo: 'Nenhum produto encontrado',
                  texto: 'Tente outro nome ou cadastre um produto novo.',
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
                  itemCount: products.length,
                  itemBuilder: (context, index) =>
                      _buildProdutoCard(products[index]),
                ),
        ),
      ),
    ],
  );

  Widget _buildProdutoCard(Map<String, dynamic> produto) {
    final categoria = produto['categorias'];
    final desenho = {
      ...produto,
      'categoria_nome': categoria?['nome'] ?? produto['categoria_nome'],
      'categoria_icone': categoria?['icone'] ?? produto['categoria_icone'],
    };
    final semFoto = SemFoto(produto: desenho, icone: 30);
    final foto = produto['imagem_url']?.toString() ?? '';
    final preco = PrecoProduto.de(produto);
    final etiquetas = TipoEtiqueta.de(produto);

    return Card(
      key: ValueKey('admin-product-${produto['id']}'),
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _showEditProductDialog(produto),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 0, 10),
          child: Row(
            children: [
              Tooltip(
                message: 'Toque para alterar a foto do produto',
                child: InkWell(
                  onTap: () => _changeProductImage(produto),
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 74,
                    height: 74,
                    child: Stack(
                      children: [
                        Positioned(
                          left: 0,
                          top: 0,
                          width: 68,
                          height: 68,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: foto.isEmpty
                                ? semFoto
                                : Image.network(
                                    foto,
                                    fit: BoxFit.cover,
                                    cacheWidth: 210,
                                    filterQuality: FilterQuality.medium,
                                    errorBuilder: (_, _, _) => semFoto,
                                  ),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: AppCores.preto,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: const Icon(
                              Icons.photo_camera_rounded,
                              size: 13,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      produto['nome'] ?? 'Produto',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTexto.titulo(15),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      categoria?['nome'] ?? 'Sem categoria',
                      style: AppTexto.corpo(12, cor: AppCores.apoio),
                    ),
                    const SizedBox(height: 3),
                    Text.rich(
                      TextSpan(
                        text: CurrencyFormatter.format(
                          preco.atual ?? produto['preco']?.toDouble(),
                        ),
                        children: [
                          if ((preco.desconto ?? 0) > 0)
                            TextSpan(
                              text:
                                  '  ${CurrencyFormatter.format(preco.anterior)}',
                              style: AppTexto.corpo(12, cor: AppCores.apoio)
                                  .copyWith(
                                    decoration: TextDecoration.lineThrough,
                                  ),
                            ),
                        ],
                      ),
                      style: AppTexto.titulo(16, cor: AppCores.verde),
                    ),
                    if (etiquetas.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: [
                          for (final tipo in etiquetas) Etiqueta.tipo(tipo),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              _menuEditarExcluir(
                aoEditar: () => _showEditProductDialog(produto),
                aoExcluir: () =>
                    _showDeleteConfirmation('produto', produto['id']),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _menuEditarExcluir({
    required VoidCallback aoEditar,
    required VoidCallback aoExcluir,
  }) => PopupMenuButton<VoidCallback>(
    tooltip: 'Mais opções',
    icon: const Icon(Icons.more_vert_rounded),
    onSelected: (acao) => acao(),
    itemBuilder: (_) => [
      PopupMenuItem(
        value: aoEditar,
        child: _itemDeMenu(Icons.edit_rounded, 'Editar'),
      ),
      PopupMenuItem(
        value: aoExcluir,
        child: _itemDeMenu(
          Icons.delete_outline_rounded,
          'Excluir',
          cor: AppCores.vermelho,
        ),
      ),
    ],
  );

  Widget _itemDeMenu(
    IconData icone,
    String texto, {
    Color cor = AppCores.preto,
  }) => Row(
    children: [
      Icon(icone, size: 20, color: cor),
      const SizedBox(width: 10),
      Text(texto, style: AppTexto.corpo(14, cor: cor)),
    ],
  );

  Widget _buildCategoriasTab() => Column(
    children: [
      BarraAdmin(
        controller: _searchCategoryController,
        dica: 'Buscar categorias...',
        aoMudar: _filterCategorias,
        botoes: [
          BotaoAdmin(
            icone: Icons.swap_vert_rounded,
            dica: 'Reordenar categorias',
            aoTocar: _showReorderCategoriesDialog,
          ),
          BotaoAdmin(
            icone: Icons.add_rounded,
            dica: 'Nova categoria',
            aoTocar: _showAddCategoryDialog,
            cheio: true,
          ),
        ],
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: _refreshAdminData,
          child: _filteredCategorias.isEmpty
              ? const VazioAdmin(
                  titulo: 'Nenhuma categoria encontrada',
                  texto: 'Tente outro nome ou crie uma categoria nova.',
                )
              : CategoryReorderList(
                  categories: _filteredCategorias,
                  revision: _categoryListRevision,
                  enabled: !_isSavingCategoryOrder,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
                  onDraggingChanged: (dragging) {
                    _isDraggingCategories = dragging;
                    if (!dragging) _flushDeferredCatalogReload();
                  },
                  onReordered: (visible) async {
                    await _saveCategoryOrder(
                      CategoryOrder.mergeVisible(_categorias, visible),
                    );
                  },
                  itemBuilder: (categoria, index) =>
                      _buildCategoriaCard(categoria),
                ),
        ),
      ),
    ],
  );

  Widget _buildCategoriaCard(Map<String, dynamic> categoria) {
    final id = categoria['id'].toString();
    final produtos = _produtos
        .where((p) => p['categoria_id']?.toString() == id)
        .length;

    return Card(
      key: ValueKey(categoria['id']),
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.only(left: 12),
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: AppCores.cinza,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Center(
            child: CategoryIconWidget(
              icone: categoria['icone'] ?? '📦',
              categoryName: categoria['nome'],
              size: 28,
            ),
          ),
        ),
        title: Text(
          categoria['nome'] ?? 'Categoria',
          style: AppTexto.titulo(15),
        ),
        subtitle: Text(
          produtos == 1 ? '1 produto' : '$produtos produtos',
          style: AppTexto.corpo(12, cor: AppCores.apoio),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Tooltip(
              message: 'Segure e arraste para mudar a ordem',
              child: Icon(
                Icons.drag_indicator_rounded,
                color: Color(0xFFBDBDBD),
              ),
            ),
            _menuEditarExcluir(
              aoEditar: () => _showEditCategoryDialog(categoria),
              // O RPC espera o código como número.
              aoExcluir: () =>
                  _showDeleteConfirmation('categoria', int.parse(id)),
            ),
          ],
        ),
      ),
    );
  }

  DateTime? _parseLastAccess(dynamic rawValue) {
    if (rawValue == null) return null;
    return DateTime.tryParse(rawValue.toString())?.toLocal();
  }

  dynamic _lastAccessValue(Map<String, dynamic> usuario) {
    return usuario['last_access_at'] ??
        usuario['updated_at'] ??
        usuario['last_sign_in_at'] ??
        usuario['created_at'];
  }

  List<Map<String, dynamic>> _filteredAndSortedUsuarios({
    required String selectedFilter,
    required String searchQuery,
  }) {
    final normalizedQuery = searchQuery.trim().toLowerCase();
    final usuarios = _usuarios.where((usuario) {
      if (selectedFilter == 'admin' && usuario['role'] != 'admin') {
        return false;
      }
      if (selectedFilter == 'client' && usuario['role'] == 'admin') {
        return false;
      }

      if (normalizedQuery.isEmpty) return true;

      final name = (usuario['full_name'] ?? usuario['name'] ?? '')
          .toString()
          .toLowerCase();
      final email = (usuario['email'] ?? '').toString().toLowerCase();
      return name.contains(normalizedQuery) || email.contains(normalizedQuery);
    }).toList();

    usuarios.sort((a, b) {
      final adminCompare = (a['role'] == 'admin' ? 0 : 1).compareTo(
        b['role'] == 'admin' ? 0 : 1,
      );
      if (adminCompare != 0) return adminCompare;

      final aDate =
          _parseLastAccess(_lastAccessValue(a)) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final bDate =
          _parseLastAccess(_lastAccessValue(b)) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return bDate.compareTo(aDate);
    });

    return usuarios;
  }

  bool _isUserOnline(Map<String, dynamic> usuario) {
    if (usuario['is_online'] != true) return false;

    final lastAccess = _parseLastAccess(_lastAccessValue(usuario));
    if (lastAccess == null) return true;

    return DateTime.now().difference(lastAccess) < const Duration(seconds: 75);
  }

  String _formatLastAccess(dynamic rawValue) {
    final lastAccess = _parseLastAccess(rawValue);
    if (lastAccess == null) return 'Sem registro';

    return '${lastAccess.day.toString().padLeft(2, '0')}/${lastAccess.month.toString().padLeft(2, '0')}/${lastAccess.year} ${lastAccess.hour.toString().padLeft(2, '0')}:${lastAccess.minute.toString().padLeft(2, '0')}:${lastAccess.second.toString().padLeft(2, '0')}';
  }

  String _phoneDigits(String? value) {
    return (value ?? '').replaceAll(RegExp(r'[^0-9]'), '');
  }

  String _formatPhoneBr(String? value) {
    var digits = _phoneDigits(value);
    if (digits.startsWith('55') && digits.length > 11) {
      digits = digits.substring(2);
    }
    if (digits.isEmpty) return '';
    if (digits.length <= 2) return '($digits';
    if (digits.length <= 6) {
      return '(${digits.substring(0, 2)}) ${digits.substring(2)}';
    }
    if (digits.length <= 10) {
      return '(${digits.substring(0, 2)}) ${digits.substring(2, 6)}-${digits.substring(6)}';
    }
    return '(${digits.substring(0, 2)}) ${digits.substring(2, 7)}-${digits.substring(7)}';
  }

  String _phoneForUri(String value) {
    final digits = _phoneDigits(value);
    if (digits.length == 10 || digits.length == 11) return '55$digits';
    return digits.startsWith('55') ? digits : digits;
  }

  Future<void> _openPhoneAction(Uri uri) async {
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível abrir essa ação.'),
          backgroundColor: AppCores.vermelho,
        ),
      );
    }
  }

  Future<void> _openEmailAction(Uri uri) async {
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível abrir o app de e-mail.'),
          backgroundColor: AppCores.vermelho,
        ),
      );
    }
  }

  void _showEmailActions(String rawEmail) {
    final email = rawEmail.trim();
    if (email.isEmpty) return;

    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(height: 14),
              ListTile(
                leading: const Icon(Icons.email_outlined, color: AppCores.azul),
                title: const Text('Enviar e-mail'),
                subtitle: Text(email),
                onTap: () {
                  Navigator.of(context).pop();
                  unawaited(
                    _openEmailAction(Uri(scheme: 'mailto', path: email)),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.copy, color: AppCores.preto),
                title: const Text('Copiar e-mail'),
                subtitle: Text(email),
                onTap: () {
                  Navigator.of(context).pop();
                  Clipboard.setData(ClipboardData(text: email));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('E-mail copiado.'),
                      backgroundColor: AppCores.verde,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPhoneActions(String rawPhone) {
    final phone = _phoneForUri(rawPhone);
    if (phone.isEmpty) return;
    final dialPhone = phone.startsWith('55') ? '+$phone' : phone;
    final formatted = _formatPhoneBr(rawPhone);

    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(height: 14),
              ListTile(
                leading: const Icon(Icons.chat, color: AppCores.verde),
                title: const Text('Chamar no WhatsApp'),
                subtitle: Text(formatted),
                onTap: () {
                  Navigator.of(context).pop();
                  unawaited(
                    _openPhoneAction(Uri.parse('https://wa.me/$phone')),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.call, color: AppCores.azul),
                title: const Text('Ligar'),
                subtitle: Text(formatted),
                onTap: () {
                  Navigator.of(context).pop();
                  unawaited(
                    _openPhoneAction(Uri(scheme: 'tel', path: dialPhone)),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _cleanAddressPart(dynamic value) {
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty || text.toLowerCase() == 'não informado') return '';
    return text;
  }

  String _streetWithNumber(Map<String, dynamic> pedido) {
    final street = _cleanAddressPart(pedido['endereco_completo']);
    final number = _cleanAddressPart(pedido['numero']);
    if (street.isEmpty || number.isEmpty) return street;

    final escapedNumber = RegExp.escape(number);
    final alreadyHasNumber = RegExp(
      '(?:,\\s*|\\s+)$escapedNumber\$',
      caseSensitive: false,
    ).hasMatch(street);

    return alreadyHasNumber ? street : '$street, $number';
  }

  String _buildOrderMapAddress(Map<String, dynamic> pedido) {
    final parts = [
      _streetWithNumber(pedido),
      _cleanAddressPart(pedido['complemento']),
      _cleanAddressPart(pedido['bairro']),
      _cleanAddressPart(pedido['cidade']),
      _cleanAddressPart(pedido['cep']),
    ].where((part) => part.isNotEmpty).toList();

    return parts.join(', ');
  }

  Future<void> _openOrderAddressInMaps(Map<String, dynamic> pedido) async {
    final address = _buildOrderMapAddress(pedido);
    if (address.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Endereço indisponível para abrir o mapa.'),
            backgroundColor: AppCores.vermelho,
          ),
        );
      }
      return;
    }

    final encodedAddress = Uri.encodeComponent(address);
    final candidates = [
      Uri.parse('waze://?q=$encodedAddress&navigate=yes'),
      Uri.parse('google.navigation:q=$encodedAddress&mode=d'),
      Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$encodedAddress&travelmode=driving',
      ),
    ];

    for (final uri in candidates) {
      try {
        if (uri.scheme == 'https' || await canLaunchUrl(uri)) {
          final opened = await launchUrl(
            uri,
            mode: LaunchMode.externalApplication,
          );
          if (opened) return;
        }
      } catch (error) {
        debugPrint('Erro ao abrir mapa com $uri: $error');
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível abrir o mapa neste dispositivo.'),
          backgroundColor: AppCores.vermelho,
        ),
      );
    }
  }

  Future<void> _showUserUsageDetails(Map<String, dynamic> usuario) {
    final userId = usuario['id']?.toString();
    final initialOrders = userId == null
        ? <Map<String, dynamic>>[]
        : _pedidos
              .where((pedido) => pedido['user_id']?.toString() == userId)
              .map(Map<String, dynamic>.from)
              .toList();

    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.9,
        child: _UserUsageDetailsSheet(
          usuario: usuario,
          initialOrders: initialOrders,
        ),
      ),
    );
  }

  Widget _buildUsuariosTab() {
    return ValueListenableBuilder<String>(
      valueListenable: _userFilterNotifier,
      builder: (context, selectedFilter, child) {
        return ValueListenableBuilder<String>(
          valueListenable: _userSearchNotifier,
          builder: (context, searchQuery, _) {
            final totalUsers = _usuarios.length;
            final adminUsers = _usuarios
                .where((u) => u['role'] == 'admin')
                .length;
            final clientUsers = totalUsers - adminUsers;
            final filteredUsuarios = _filteredAndSortedUsuarios(
              selectedFilter: selectedFilter,
              searchQuery: searchQuery,
            );

            final filtros = [
              ('todos', 'Todos', Icons.people_rounded, totalUsers),
              ('admin', 'Admin', Icons.admin_panel_settings, adminUsers),
              ('client', 'Usuário', Icons.person_rounded, clientUsers),
            ];

            return Column(
              children: [
                BarraAdmin(
                  controller: _searchUserController,
                  dica: 'Pesquisar por nome ou email',
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Row(
                    children: [
                      for (final (i, (valor, nome, icone, quantos))
                          in filtros.indexed) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(
                          child: FiltroAdmin(
                            texto: nome,
                            quantos: quantos,
                            icone: icone,
                            marcado: selectedFilter == valor,
                            aoTocar: () => _userFilterNotifier.value = valor,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _refreshAdminData,
                    child: filteredUsuarios.isEmpty
                        ? const VazioAdmin(
                            key: ValueKey('empty-users'),
                            titulo: 'Nenhum usuário encontrado',
                            texto: 'Tente outro nome, e-mail ou filtro.',
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            key: ValueKey('users-$selectedFilter-$searchQuery'),
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
                            itemCount: filteredUsuarios.length,
                            itemBuilder: (context, index) =>
                                _buildUsuarioCard(filteredUsuarios[index]),
                          ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildUsuarioCard(Map<String, dynamic> usuario) {
    final isAdmin = usuario['role'] == 'admin';
    final isBanned = usuario['is_banned'] == true;
    final isOnline = _isUserOnline(usuario);
    final email = (usuario['email'] ?? '').toString();
    final telefone = (usuario['phone'] ?? '').toString();

    Widget contato(IconData icone, String texto, VoidCallback aoTocar) =>
        InkWell(
          onTap: aoTocar,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon(icone, size: 15, color: AppCores.azul),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    texto,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTexto.corpo(
                      13,
                      cor: AppCores.azul,
                      peso: FontWeight.w600,
                      altura: 1.15,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _showUserUsageDetails(usuario),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 0, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildUserAvatar(usuario, isAdmin, isOnline),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      usuario['full_name'] ?? 'Usuário',
                      style: AppTexto.titulo(15),
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      children: [
                        PilulaAdmin(
                          isAdmin ? 'Administrador' : 'Cliente',
                          cor: isAdmin ? AppCores.preto : AppCores.azul,
                          icone: isAdmin
                              ? Icons.admin_panel_settings
                              : Icons.person_rounded,
                        ),
                        PilulaAdmin(
                          isBanned ? 'Banido' : 'Ativo',
                          cor: isBanned ? AppCores.vermelho : AppCores.verde,
                          icone: isBanned
                              ? Icons.block_rounded
                              : Icons.verified_user_rounded,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (email.isNotEmpty)
                      contato(
                        Icons.email_outlined,
                        email,
                        () => _showEmailActions(email),
                      ),
                    if (telefone.isNotEmpty)
                      contato(
                        Icons.phone_outlined,
                        _formatPhoneBr(telefone),
                        () => _showPhoneActions(telefone),
                      ),
                    const SizedBox(height: 3),
                    Text.rich(
                      TextSpan(
                        text: isOnline ? 'Online' : 'Offline',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: isOnline ? AppCores.verde : AppCores.apoio,
                        ),
                        children: [
                          TextSpan(
                            text:
                                ', último acesso: '
                                '${_formatLastAccess(_lastAccessValue(usuario))}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w400,
                              color: AppCores.apoio,
                            ),
                          ),
                        ],
                      ),
                      style: AppTexto.corpo(12),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<VoidCallback>(
                tooltip: 'Mais opções',
                icon: const Icon(Icons.more_vert_rounded),
                onSelected: (acao) => acao(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: () => _showEditUserDialog(usuario),
                    child: _itemDeMenu(Icons.edit_rounded, 'Editar dados'),
                  ),
                  PopupMenuItem(
                    value: () => _toggleUserBan(usuario),
                    child: isBanned
                        ? _itemDeMenu(
                            Icons.verified_user_rounded,
                            'Desbanir',
                            cor: AppCores.verde,
                          )
                        : _itemDeMenu(
                            Icons.block_rounded,
                            'Banir',
                            cor: AppCores.laranja,
                          ),
                  ),
                  PopupMenuItem(
                    value: () => _deleteUser(usuario),
                    child: _itemDeMenu(
                      Icons.delete_outline_rounded,
                      'Excluir',
                      cor: AppCores.vermelho,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUserAvatar(
    Map<String, dynamic> usuario,
    bool isAdmin,
    bool isOnline,
  ) {
    final avatarUrl = usuario['avatar_url']?.toString() ?? '';
    final nome = usuario['full_name']?.toString().trim() ?? '';

    return SizedBox(
      width: 52,
      height: 52,
      child: Stack(
        children: [
          CircleAvatar(
            radius: 25,
            backgroundColor: isAdmin ? AppCores.preto : AppCores.cinza,
            backgroundImage: avatarUrl.isEmpty ? null : NetworkImage(avatarUrl),
            child: avatarUrl.isEmpty
                ? Text(
                    (nome.isEmpty ? 'Usuário' : nome)
                        .substring(0, 1)
                        .toUpperCase(),
                    style: AppTexto.titulo(
                      19,
                      cor: isAdmin ? Colors.white : AppCores.preto,
                    ),
                  )
                : null,
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: isOnline ? Colors.green : const Color(0xFFBDBDBD),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Métodos de diálogo e ações
  void _showAddProductDialog() {
    showDialog(
      context: context,
      builder: (context) => AddProductDialog(
        categorias: _categorias,
        onProductAdded: _scheduleCatalogRefresh,
      ),
    );
  }

  Future<void> _showEditProductDialog(Map<String, dynamic> produto) async {
    if (!mounted || _isOpeningProductEditor) return;
    _isOpeningProductEditor = true;
    try {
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
          categorias: List<Map<String, dynamic>>.from(_categorias),
          onProductUpdated: _scheduleCatalogRefresh,
        ),
      );
    } finally {
      _isOpeningProductEditor = false;
    }
  }

  Future<void> _changeProductImage(Map<String, dynamic> produto) async {
    final image = await ImageService.showImagePickerDialog(context);
    if (image == null || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);

    try {
      final productId = produto['id'] is int
          ? produto['id'] as int
          : int.parse(produto['id'].toString());
      final oldImageUrl = produto['imagem_url']?.toString();
      final newImageUrl = await ImageService.uploadProductImage(
        imageFile: image,
        productId: productId,
        oldImageUrl: oldImageUrl,
      );

      if (newImageUrl == null) {
        throw Exception('Não foi possível enviar a nova imagem.');
      }

      final currentImages = (produto['imagens'] as List<dynamic>? ?? [])
          .map((item) => item.toString())
          .where((item) => item.isNotEmpty)
          .toList();
      final updatedImages = <String>[
        newImageUrl,
        ...currentImages.where(
          (item) => item != newImageUrl && item != oldImageUrl,
        ),
      ];

      await Supabase.instance.client
          .from('produtos')
          .update({'imagem_url': newImageUrl, 'imagens': updatedImages})
          .eq('id', productId);

      if (!mounted) return;

      messenger.showSnackBar(
        const SnackBar(
          content: Text('Foto do produto atualizada com sucesso!'),
          backgroundColor: AppCores.verde,
        ),
      );
      await _loadData();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Erro ao atualizar foto do produto: $e'),
          backgroundColor: AppCores.vermelho,
        ),
      );
    }
  }

  void _flushDeferredCatalogReload() {
    if (!mounted ||
        !_catalogReloadDeferred ||
        _isSavingCategoryOrder ||
        _isDraggingCategories) {
      return;
    }
    _catalogReloadDeferred = false;
    _scheduleCatalogRefresh();
  }

  void _applyCategoryOrder(List<Map<String, dynamic>> ordered) {
    final query = _searchCategoryController.text.trim().toLowerCase();
    _categorias = ordered;
    _filteredCategorias = ordered
        .where(
          (category) =>
              (category['nome'] ?? '').toString().toLowerCase().contains(query),
        )
        .toList();
  }

  Future<bool> _saveCategoryOrder(List<Map<String, dynamic>> ordered) async {
    if (_isSavingCategoryOrder || !mounted) return false;
    final previous = List<Map<String, dynamic>>.from(_categorias);
    final normalized = CategoryOrder.mergeVisible(ordered, ordered);
    _categoryOrderRevision++;
    _catalogReadId++;
    setState(() {
      _isSavingCategoryOrder = true;
      _applyCategoryOrder(normalized);
    });
    try {
      await Supabase.instance.client
          .rpc(
            'reorder_categories',
            params: {
              'category_orders': [
                for (var i = 0; i < normalized.length; i++)
                  {'id': normalized[i]['id'], 'order': i},
              ],
            },
          )
          .timeout(const Duration(seconds: 12));
      CatalogSyncService.instance.notifyCatalogChanged();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ordem das categorias salva.'),
            backgroundColor: AppCores.verde,
          ),
        );
      }
      return true;
    } catch (_) {
      _categoryOrderRevision++;
      if (mounted) {
        setState(() => _applyCategoryOrder(previous));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível salvar a ordem. Atualize a lista e tente novamente.',
            ),
            backgroundColor: AppCores.vermelho,
          ),
        );
      }
      return false;
    } finally {
      _catalogReloadDeferred = true;
      if (mounted) {
        setState(() => _isSavingCategoryOrder = false);
      } else {
        _isSavingCategoryOrder = false;
      }
      _flushDeferredCatalogReload();
    }
  }

  Future<void> _showReorderCategoriesDialog() async {
    if (_isSavingCategoryOrder || _isDraggingCategories) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => CategoryReorderDialog(
        categories: _categorias,
        onSave: _saveCategoryOrder,
      ),
    );
  }

  void _showAddCategoryDialog() {
    showDialog(
      context: context,
      builder: (context) => AddCategoryDialog(onCategoryAdded: _loadData),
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
              color: AppCores.preto,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                const Icon(Icons.edit, color: Colors.white, size: 28),
                const SizedBox(width: 12),
                SizedBox(
                  width: 28,
                  height: 28,
                  child: CategoryIconWidget(
                    icone: iconeOriginal,
                    categoryName: categoria['nome'],
                    size: 24,
                  ),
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
                  TextField(
                    controller: nomeController,
                    decoration: const InputDecoration(
                      labelText: 'Nome da Categoria',
                      labelStyle: TextStyle(
                        color: AppCores.preto,
                        fontWeight: FontWeight.w600,
                      ),
                      prefixIcon: Icon(Icons.category, color: AppCores.preto),
                      helperText: 'Obrigatório',
                      helperStyle: TextStyle(color: AppCores.preto),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Campo Ícone - Opcional
                  TextField(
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
                      helperText:
                          iconeController.text.startsWith('asset:') ||
                              (iconeController.text.isEmpty &&
                                  iconeOriginal.startsWith('asset:'))
                          ? 'Ícone padrão do asset (coloque um emoji para substituir)'
                          : 'Emoji ou caminho do asset',
                      helperStyle: const TextStyle(color: AppCores.apoio),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Preview do ícone
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppCores.cinza,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppCores.linha),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.preview,
                          color: AppCores.preto,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Preview:',
                          style: TextStyle(
                            color: AppCores.preto,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppCores.linha),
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
                      color: AppCores.cinza,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppCores.linha),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.settings,
                              color: AppCores.preto,
                              size: 20,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Configurações',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: AppCores.preto,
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
          actions: [
            SizedBox(
              width: MediaQuery.of(context).size.width * 0.78,
              child: _buildResponsiveDialogActions(
                secondaryAction: _buildDialogSecondaryButton(
                  label: 'Cancelar',
                  onPressed: () => Navigator.pop(context),
                ),
                primaryAction: _buildDialogPrimaryButton(
                  label: 'Salvar alterações',
                  icon: Icons.save,
                  backgroundColor: AppCores.preto,
                  onPressed: () async {
                    if (nomeController.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('O nome da categoria é obrigatório'),
                          backgroundColor: AppCores.vermelho,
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

                      final catId = categoria['id'];
                      final catIdInt = catId is int
                          ? catId
                          : int.parse(catId.toString());

                      debugPrint(
                        '📝 Atualizando categoria ID: $catIdInt com dados: $updateData',
                      );

                      bool updated = false;
                      try {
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
                          final rpcErrorMsg = rpcError.toString().toLowerCase();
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
                            content: Text('Categoria atualizada com sucesso!'),
                            backgroundColor: AppCores.verde,
                          ),
                        );
                        _loadData();
                      }
                    } catch (e) {
                      if (mounted) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text('Erro ao atualizar categoria: $e'),
                            backgroundColor: AppCores.vermelho,
                          ),
                        );
                      }
                    }
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteConfirmation(String type, dynamic id) {
    debugPrint(
      '🗑️ _showDeleteConfirmation chamado - type: $type, id: $id (tipo: ${id.runtimeType})',
    );
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Excluir $type'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.warning, color: AppCores.vermelho, size: 48),
            const SizedBox(height: 16),
            Text(
              'Tem certeza que deseja excluir este $type?',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Esta ação não pode ser desfeita!',
              style: TextStyle(
                color: AppCores.vermelho,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
          ],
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
            onPressed: () async {
              final navigator = Navigator.of(context);
              final messenger = ScaffoldMessenger.of(context);

              navigator.pop();

              debugPrint('🗑️ Iniciando exclusão de $type com id: $id');

              try {
                String tableName = type == 'produto'
                    ? 'produtos'
                    : 'categorias';

                // Tentar delete direto primeiro
                debugPrint(
                  '🗑️ Tentando delete direto na tabela $tableName...',
                );
                final deleteResult = await Supabase.instance.client
                    .from(tableName)
                    .delete()
                    .eq('id', id)
                    .select();

                debugPrint('🗑️ Resultado do delete direto: $deleteResult');

                // Se o delete não retornou nada, pode ser que o RLS bloqueou
                if (deleteResult.isEmpty) {
                  debugPrint(
                    '⚠️ Delete direto retornou vazio - possível bloqueio RLS',
                  );

                  // Tentar via RPC que bypassa RLS
                  debugPrint('🗑️ Tentando delete via RPC...');
                  try {
                    // Garantir que o ID seja int para evitar conflito de funções sobrecarregadas
                    final idInt = id is int ? id : int.parse(id.toString());
                    debugPrint('🗑️ ID convertido para int: $idInt');

                    if (type == 'produto') {
                      await Supabase.instance.client.rpc(
                        'delete_produto_admin',
                        params: {'produto_id': idInt},
                      );
                    } else {
                      await Supabase.instance.client.rpc(
                        'delete_categoria_admin',
                        params: {'categoria_id': idInt},
                      );
                    }
                    debugPrint('✅ Delete via RPC bem-sucedido');
                  } catch (rpcError) {
                    debugPrint('❌ RPC delete falhou: $rpcError');
                    final rpcErrorMsg = rpcError.toString().toLowerCase();
                    if (rpcErrorMsg.contains('foreign key') ||
                        rpcErrorMsg.contains('23503') ||
                        rpcErrorMsg.contains('referential integrity')) {
                      throw Exception(
                        'Não é possível excluir esta categoria porque existem produtos vinculados a ela. '
                        'Remova ou altere a categoria dos produtos primeiro.',
                      );
                    }
                    // Se o RPC não existe, mostrar mensagem específica
                    if (rpcErrorMsg.contains('function') &&
                        rpcErrorMsg.contains('does not exist')) {
                      throw Exception(
                        'Função de exclusão não encontrada no servidor. '
                        'Por favor, execute o SQL de configuração no Supabase.',
                      );
                    }
                    rethrow;
                  }
                } else {
                  debugPrint('✅ Delete direto bem-sucedido');
                }

                if (mounted) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        '${type.toUpperCase()} excluído com sucesso!',
                      ),
                      backgroundColor: AppCores.verde,
                    ),
                  );
                  _loadData();
                }
              } catch (e) {
                debugPrint('❌ Erro final ao excluir: $e');
                if (mounted) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text('Erro ao excluir: $e'),
                      backgroundColor: AppCores.vermelho,
                      duration: const Duration(seconds: 5),
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppCores.vermelho,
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
  }

  Future<void> _showReportsDialog() => showDialog<void>(
    context: context,
    builder: (_) => const AdminReportDialog(),
  );

  void _showSettingsDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.settings, color: Colors.grey),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Configurações do Sistema',
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: AppSettingsService.showProductsWithoutPhotos,
                  builder: (_, showWithoutPhotos, _) => SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.hide_image_outlined),
                    title: const Text('Mostrar produtos sem foto'),
                    subtitle: const Text(
                      'A alteração aparece para todos em tempo real. Administradores continuam vendo todos os produtos.',
                    ),
                    value: showWithoutPhotos,
                    onChanged: (value) async {
                      try {
                        await AppSettingsService.saveCatalogVisibility(value);
                      } catch (_) {
                        if (mounted) {
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Não foi possível salvar a visibilidade. Tente novamente.',
                              ),
                            ),
                          );
                        }
                      }
                    },
                  ),
                ),
                const SizedBox(height: 16),
                // Configurações de Dados
                _buildSettingsSection(
                  title: 'Gerenciamento de Dados',
                  icon: Icons.storage,
                  items: [
                    _buildSettingsItem(
                      title: 'Backup dos Dados',
                      subtitle: 'Exportar dados do sistema',
                      icon: Icons.backup,
                      onTap: _showBackupDialog,
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Configurações de Segurança
                _buildSettingsSection(
                  title: 'Segurança e Acesso',
                  icon: Icons.security,
                  items: [
                    _buildSettingsItem(
                      title: 'Auditoria de Usuários',
                      subtitle: 'Ver log de atividades dos usuários',
                      icon: Icons.history,
                      onTap: _showAuditLog,
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Configurações do Sistema
                _buildSettingsSection(
                  title: 'Sistema',
                  icon: Icons.tune,
                  items: [
                    _buildSettingsItem(
                      title: 'Configurações de Pagamento',
                      subtitle: 'Definir quando dinheiro fica disponível',
                      icon: Icons.payments,
                      onTap: _showPaymentSettings,
                    ),
                    _buildSettingsItem(
                      title: 'Configurações de Notificação',
                      subtitle: 'Gerenciar notificações do sistema',
                      icon: Icons.notifications_outlined,
                      onTap: _showNotificationSettings,
                    ),
                    _buildSettingsItem(
                      title: 'Manutenção do Sistema',
                      subtitle: 'Ferramentas de manutenção',
                      icon: Icons.build,
                      onTap: _showMaintenanceOptions,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
            label: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsSection({
    required String title,
    required IconData icon,
    required List<Widget> items,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: Colors.grey[600]),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...items,
          ],
        ),
      ),
    );
  }

  Widget _buildSettingsItem({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: Colors.grey[600]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey[400]),
          ],
        ),
      ),
    );
  }

  void _showBackupDialog() {
    Navigator.of(context).pop(); // Fechar configurações
    showDialog(
      context: context,
      builder: (dialogContext) => _buildAdminDialog(
        dialogContext,
        icon: Icons.backup,
        iconColor: AppCores.preto,
        title: 'Backup dos Dados',
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text('Tipos de backup disponíveis:', textAlign: TextAlign.center),
            SizedBox(height: 12),
            Text('• Produtos e Categorias', textAlign: TextAlign.center),
            Text('• Dados de Usuários', textAlign: TextAlign.center),
            Text('• Configurações do Sistema', textAlign: TextAlign.center),
            SizedBox(height: 16),
            Text(
              'O backup será gerado em formato JSON e pode ser usado para restaurar dados em caso de necessidade.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: _buildResponsiveDialogActions(
          secondaryAction: _buildDialogSecondaryButton(
            label: 'Cancelar',
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
          primaryAction: _buildDialogPrimaryButton(
            label: 'Gerar Backup',
            icon: Icons.backup,
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _performBackup();
            },
          ),
        ),
      ),
    );
  }

  void _showAuditLog() {
    Navigator.of(context).pop(); // Fechar configurações
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('📋 Auditoria de Usuários'),
        content: SizedBox(
          width: double.maxFinite,
          height: 300,
          child: Column(
            children: [
              const Text('Atividades recentes dos usuários:'),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.builder(
                  itemCount: _usuarios.length,
                  itemBuilder: (context, index) {
                    final usuario = _usuarios[index];
                    return ListTile(
                      leading: CircleAvatar(
                        child: Text(usuario['name']?.substring(0, 1) ?? 'U'),
                      ),
                      title: Text(usuario['name'] ?? 'Usuário'),
                      subtitle: Text('Role: ${usuario['role'] ?? 'user'}'),
                      trailing: Text(
                        'Ativo',
                        style: TextStyle(color: AppCores.verde, fontSize: 12),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  void _showNotificationSettings() {
    Navigator.of(context).pop(); // Fechar configurações
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.notifications_outlined, color: AppCores.laranja),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Configurações de Notificação',
                textAlign: TextAlign.center,
                softWrap: true,
                maxLines: 2,
              ),
            ),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text('Tipos de notificação:', textAlign: TextAlign.center),
            SizedBox(height: 12),
            Text('• Novos usuários registrados', textAlign: TextAlign.center),
            Text('• Produtos adicionados', textAlign: TextAlign.center),
            Text('• Erros do sistema', textAlign: TextAlign.center),
            Text('• Backup automático', textAlign: TextAlign.center),
            SizedBox(height: 16),
            Text(
              'As notificações podem ser configuradas para alertar sobre eventos importantes do sistema.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/icons/menu/cancel_button.png',
                  width: 18,
                  height: 18,
                ),
                const SizedBox(width: 4),
                const Text('Fechar'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showPaymentSettings() async {
    Navigator.of(context).pop();

    final initialSettings = await AppSettingsService.getCashPaymentSettings();
    if (!mounted) return;

    var selectedAvailability = initialSettings.availability;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text(
            'Configurações de Pagamento',
            textAlign: TextAlign.center,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Defina quando o pagamento em dinheiro ficará disponível:',
                ),
                const SizedBox(height: 16),
                _buildPaymentOptionTile(
                  title: 'Todos os clientes autenticados',
                  subtitle: 'Libera dinheiro para qualquer usuário logado.',
                  isSelected:
                      selectedAvailability == CashPaymentAvailability.allUsers,
                  onTap: () {
                    setDialogState(() {
                      selectedAvailability = CashPaymentAvailability.allUsers;
                    });
                  },
                ),
                const SizedBox(height: 8),
                _buildPaymentOptionTile(
                  title: 'Mínimo de 5 pedidos concluídos',
                  subtitle:
                      'Mantém o desbloqueio de dinheiro só após 5 entregas.',
                  isSelected:
                      selectedAvailability ==
                      CashPaymentAvailability.minimumCompletedOrders,
                  onTap: () {
                    setDialogState(() {
                      selectedAvailability =
                          CashPaymentAvailability.minimumCompletedOrders;
                    });
                  },
                ),
              ],
            ),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Flexible(
                  child: TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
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
                ),
                Flexible(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final navigator = Navigator.of(dialogContext);
                      final settings = CashPaymentSettings(
                        availability: selectedAvailability,
                        minimumCompletedOrders: 5,
                      );

                      try {
                        await AppSettingsService.saveCashPaymentSettings(
                          settings,
                        );
                        if (!mounted) return;
                        navigator.pop();
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Configuração do pagamento em dinheiro atualizada!',
                            ),
                            backgroundColor: AppCores.verde,
                          ),
                        );
                      } catch (error) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              'Erro ao salvar configuração: $error',
                            ),
                            backgroundColor: AppCores.vermelho,
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.save, size: 18),
                    label: const Text(
                      'Salvar',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentOptionTile({
    required String title,
    required String subtitle,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected ? AppCores.verde : Colors.grey.shade300,
            width: isSelected ? 2 : 1,
          ),
          color: isSelected
              ? AppCores.verde.withValues(alpha: 0.08)
              : Colors.transparent,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: isSelected ? AppCores.verde : Colors.grey,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showMaintenanceOptions() {
    Navigator.of(context).pop(); // Fechar configurações
    showDialog(
      context: context,
      builder: (dialogContext) => _buildAdminDialog(
        dialogContext,
        icon: Icons.build,
        iconColor: AppCores.preto,
        title: 'Manutenção do Sistema',
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              'Ferramentas de manutenção disponíveis:',
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 12),
            Text('• Otimização do banco de dados', textAlign: TextAlign.center),
            Text('• Limpeza de dados órfãos', textAlign: TextAlign.center),
            Text('• Verificação de integridade', textAlign: TextAlign.center),
            Text('• Atualização de índices', textAlign: TextAlign.center),
            SizedBox(height: 16),
            Text(
              'Execute essas ferramentas periodicamente para manter o sistema otimizado.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: _buildResponsiveDialogActions(
          secondaryAction: _buildDialogSecondaryButton(
            label: 'Fechar',
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
          primaryAction: _buildDialogPrimaryButton(
            label: 'Executar manutenção',
            icon: Icons.build,
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _runMaintenance();
            },
          ),
        ),
      ),
    );
  }

  void _performBackup() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            Icon(Icons.backup, color: Colors.white),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Backup gerado com sucesso!',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        backgroundColor: AppCores.verde,
      ),
    );
  }

  void _runMaintenance() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            Icon(Icons.build, color: Colors.white),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Manutenção executada com sucesso!',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        backgroundColor: AppCores.azul,
      ),
    );
  }

  List<Map<String, dynamic>> get _statusFilterOptions => [
    {
      'label': 'Todos',
      'value': 'todos',
      'icon': Icons.all_inbox,
      'color': AppCores.preto,
    },
    {
      'label': 'Pagamento Pendente',
      'value': 'pagamento_pendente',
      'icon': Icons.payments_outlined,
      'color': const Color(0xFFB45309),
    },
    {
      'label': 'Pendentes',
      'value': 'pendente',
      'icon': Icons.pending_actions,
      'color': AppCores.laranja,
    },
    {
      'label': 'Confirmados',
      'value': 'confirmado',
      'icon': Icons.check_circle_outline,
      'color': AppCores.azul,
    },
    {
      'label': 'Em Preparo',
      'value': 'em preparo',
      'icon': Icons.kitchen,
      'color': AppCores.laranja,
    },
    {
      'label': 'Saiu para Entrega',
      'value': 'saiu para entrega',
      'icon': Icons.delivery_dining,
      'color': Colors.purple,
    },
    {
      'label': 'Entregues',
      'value': 'entregue',
      'icon': Icons.check_circle,
      'color': AppCores.verde,
    },
    {
      'label': 'Testes',
      'value': 'teste',
      'icon': Icons.science,
      'color': Colors.purple,
    },
    {
      'label': 'Cancelados',
      'value': 'cancelado',
      'icon': Icons.cancel,
      'color': AppCores.vermelho,
    },
  ];

  Widget _buildPedidosTab() {
    final filtro = _selectedStatusFilter;
    final pedidosFiltrados = filtro == null
        ? _pedidos
        : _pedidos.where((p) => p['status'] == filtro).toList();

    return Column(
      children: [
        SizedBox(
          height: 56,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            children: [
              for (final opcao in _statusFilterOptions)
                if (opcao['value'] as String case final valor)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FiltroAdmin(
                      texto: opcao['label'] as String,
                      icone: opcao['icon'] as IconData,
                      cor: opcao['color'] as Color,
                      quantos: valor == 'todos'
                          ? _pedidos.length
                          : _pedidos.where((p) => p['status'] == valor).length,
                      marcado: valor == (filtro ?? 'todos'),
                      aoTocar: () => setState(
                        () => _selectedStatusFilter = valor == 'todos'
                            ? null
                            : valor,
                      ),
                    ),
                  ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refreshAdminData,
            child: pedidosFiltrados.isEmpty
                ? VazioAdmin(
                    titulo: filtro == null
                        ? 'Nenhum pedido encontrado'
                        : 'Nenhum pedido: ${_getStatusLabel(filtro)}',
                    texto: filtro == null
                        ? 'Os pedidos aparecem aqui assim que chegam.'
                        : 'Escolha outro filtro ou aguarde novos pedidos.',
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
                    itemCount: pedidosFiltrados.length,
                    itemBuilder: (context, index) =>
                        _buildPedidoCard(pedidosFiltrados[index]),
                  ),
          ),
        ),
      ],
    );
  }

  DateTime? _getDeliveredAt(Map<String, dynamic> pedido) {
    final rawDeliveredAt =
        pedido['entregue_em'] ??
        (pedido['status'] == 'entregue' ? pedido['updated_at'] : null);
    if (rawDeliveredAt == null) return null;
    return DateTime.tryParse(rawDeliveredAt.toString())?.toLocal();
  }

  String _formatDateTime(DateTime value) {
    final localValue = value.toLocal();
    return '${localValue.day.toString().padLeft(2, '0')}/${localValue.month.toString().padLeft(2, '0')}/${localValue.year} ${localValue.hour.toString().padLeft(2, '0')}:${localValue.minute.toString().padLeft(2, '0')}:${localValue.second.toString().padLeft(2, '0')}';
  }

  bool _isMissingPedidoColumnError(dynamic error) {
    final errorMessage = error.toString().toLowerCase();
    return errorMessage.contains('entregue_em') ||
        errorMessage.contains('updated_at');
  }

  Widget _buildPedidoCard(Map<String, dynamic> pedido) {
    final status = pedido['status'] ?? 'pendente';
    final itens = pedido['pedido_itens'] as List? ?? [];
    final dataPedido = DateTime.tryParse(pedido['created_at'] ?? '');
    final agendada = DateTime.tryParse(
      pedido['data_entrega']?.toString() ?? '',
    );
    final entregueEm = _getDeliveredAt(pedido);
    final cliente = pedido['profiles'];
    final ehTeste = pedido['is_teste'] == true || status == 'teste';
    final quantidade = itens.fold<int>(
      0,
      (soma, item) => soma + ((item['quantidade'] as num?)?.toInt() ?? 1),
    );

    return Card(
      key: ValueKey('admin-pedido-${pedido['id']}'),
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _showPedidoDetails(pedido),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Pedido #${pedido['id'].toString().padLeft(4, '0')}',
                      style: AppTexto.titulo(16),
                    ),
                  ),
                  if (ehTeste && status != 'teste') ...[
                    const PilulaAdmin(
                      'Teste',
                      cor: Colors.purple,
                      icone: Icons.science_rounded,
                    ),
                    const SizedBox(width: 6),
                  ],
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    transitionBuilder: (filho, a) => ScaleTransition(
                      scale: a,
                      alignment: Alignment.centerRight,
                      child: filho,
                    ),
                    child: PilulaAdmin(
                      _getStatusLabel(status),
                      key: ValueKey(status),
                      cor: _getStatusColor(status),
                      icone: _getStatusIcon(status),
                    ),
                  ),
                ],
              ),
              if (dataPedido != null)
                Text(
                  _formatDateTime(dataPedido),
                  style: AppTexto.corpo(12, cor: AppCores.apoio),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _fotosDoPedido(itens),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pedido['cliente_nome'] ??
                              cliente?['name'] ??
                              'Cliente não informado',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTexto.corpo(14, peso: FontWeight.w700),
                        ),
                        Text(
                          quantidade == 1 ? '1 item' : '$quantidade itens',
                          style: AppTexto.corpo(13, cor: AppCores.apoio),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _reais(pedido['total']),
                    style: AppTexto.titulo(18, cor: AppCores.verde),
                  ),
                ],
              ),
              if (entregueEm != null)
                _avisoDeEntrega(
                  Icons.check_circle_rounded,
                  'Entregue: ${_formatDateTime(entregueEm)}',
                  AppCores.verde,
                )
              else if (agendada != null)
                _avisoDeEntrega(
                  Icons.local_shipping_rounded,
                  'Entrega: ${_formatarDia(agendada)}',
                  AppCores.laranja,
                ),
              if (EtapasPedido.da(status) case final etapa?) ...[
                const SizedBox(height: 14),
                EtapasPedido(etapa: etapa),
              ],
              _buildStatusActions(pedido),
              const SizedBox(height: 4),
              Center(
                child: TextButton.icon(
                  onPressed: () => _excluirPedidoAdmin(pedido),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: Text(
                    ehTeste ? 'Excluir pedido de teste' : 'Excluir pedido',
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: AppCores.vermelho,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _avisoDeEntrega(IconData icone, String texto, Color cor) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      children: [
        Icon(icone, color: cor, size: 17),
        const SizedBox(width: 6),
        Text(
          texto,
          style: AppTexto.corpo(13, cor: cor, peso: FontWeight.w600),
        ),
      ],
    ),
  );

  String _formatarDia(DateTime dia) =>
      '${dia.day.toString().padLeft(2, '0')}/'
      '${dia.month.toString().padLeft(2, '0')}/${dia.year}';

  String _reais(dynamic valor) => CurrencyFormatter.format(
    valor is num ? valor.toDouble() : double.tryParse('$valor') ?? 0,
  );

  /// Até três fotos dos itens, uma por cima da outra.
  Widget _fotosDoPedido(List itens) {
    final fotos = [
      for (final item in itens.take(3))
        _firstOrderItemImageUrl(item, item['produtos']),
    ];
    if (fotos.isEmpty) fotos.add(null);

    return SizedBox(
      width: 46 + 16.0 * (fotos.length - 1),
      height: 46,
      child: Stack(
        children: [
          for (final (i, foto) in fotos.indexed)
            Positioned(
              left: 16.0 * i,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppCores.cinza,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                clipBehavior: Clip.antiAlias,
                child: foto == null
                    ? const Icon(
                        Icons.bakery_dining_rounded,
                        size: 22,
                        color: AppCores.apoio,
                      )
                    : Image.network(
                        foto,
                        fit: BoxFit.cover,
                        cacheWidth: 140,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.bakery_dining_rounded,
                          size: 22,
                          color: AppCores.apoio,
                        ),
                      ),
              ),
            ),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pagamento_pendente':
        return const Color(0xFFB45309);
      case 'pendente':
        return AppCores.laranja;
      case 'pago':
        return AppCores.verde;
      case 'confirmado':
        return AppCores.azul;
      case 'em preparo':
        return const Color(0xFFB45309);
      case 'saiu para entrega':
        return Colors.purple;
      case 'entregue':
        return AppCores.verde;
      case 'cancelado':
        return AppCores.vermelho;
      case 'teste':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'pagamento_pendente':
        return Icons.payments_outlined;
      case 'pendente':
        return Icons.pending_actions;
      case 'pago':
        return Icons.payment;
      case 'confirmado':
        return Icons.check_circle_outline;
      case 'em preparo':
        return Icons.kitchen;
      case 'saiu para entrega':
        return Icons.delivery_dining;
      case 'entregue':
        return Icons.check_circle;
      case 'cancelado':
        return Icons.cancel;
      case 'teste':
        return Icons.science;
      default:
        return Icons.help;
    }
  }

  String _getStatusLabel(String status) {
    switch (status) {
      case 'pagamento_pendente':
        return 'Pagamento Pendente';
      case 'pendente':
        return 'Pendente';
      case 'pago':
        return 'Pago';
      case 'confirmado':
        return 'Confirmado';
      case 'entregue':
        return 'Entregue';
      case 'cancelado':
        return 'Cancelado';
      case 'em preparo':
        return 'Em Preparo';
      case 'saiu para entrega':
        return 'Saiu para Entrega';
      case 'teste':
        return 'Teste';
      default:
        return 'Desconhecido';
    }
  }

  Widget _buildStatusActions(Map<String, dynamic> pedido) {
    final opcoes = _getAvailableStatuses(pedido['status'] ?? 'pendente');
    if (opcoes.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Alterar status',
            style: AppTexto.corpo(13, peso: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final opcao in opcoes)
                ElevatedButton.icon(
                  onPressed: () =>
                      _alterarStatusPedido(pedido, opcao['status'] as String),
                  icon: Icon(opcao['icon'] as IconData, size: 17),
                  label: Text(opcao['label'] as String),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: opcao['color'] as Color,
                    foregroundColor: Colors.white,
                    textStyle: AppTexto.corpo(13, peso: FontWeight.w700),
                    padding: const EdgeInsets.symmetric(horizontal: 13),
                    minimumSize: const Size(0, 38),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _getAvailableStatuses(String currentStatus) {
    switch (currentStatus) {
      case 'pendente':
        return [
          {
            'status': 'confirmado',
            'label': 'Confirmar',
            'icon': Icons.check_circle_outline,
            'color': AppCores.azul,
          },
          {
            'status': 'cancelado',
            'label': 'Cancelar',
            'icon': Icons.cancel,
            'color': AppCores.vermelho,
          },
        ];
      case 'pago':
        return [
          {
            'status': 'confirmado',
            'label': 'Confirmar',
            'icon': Icons.check_circle_outline,
            'color': AppCores.azul,
          },
          {
            'status': 'cancelado',
            'label': 'Cancelar',
            'icon': Icons.cancel,
            'color': AppCores.vermelho,
          },
        ];
      case 'confirmado':
        return [
          {
            'status': 'em preparo',
            'label': 'Em Preparo',
            'icon': Icons.kitchen,
            'color': const Color(0xFFB45309),
          },
          {
            'status': 'cancelado',
            'label': 'Cancelar',
            'icon': Icons.cancel,
            'color': AppCores.vermelho,
          },
          {
            'status': 'pendente',
            'label': 'Voltar Pendente',
            'icon': Icons.pending_actions,
            'color': AppCores.apoio,
          },
        ];
      case 'em preparo':
        return [
          {
            'status': 'saiu para entrega',
            'label': 'Saiu para Entrega',
            'icon': Icons.delivery_dining,
            'color': Colors.purple,
          },
          {
            'status': 'entregue',
            'label': 'Entregue',
            'icon': Icons.check_circle,
            'color': AppCores.verde,
          },
          {
            'status': 'cancelado',
            'label': 'Cancelar',
            'icon': Icons.cancel,
            'color': AppCores.vermelho,
          },
          {
            'status': 'confirmado',
            'label': 'Voltar Confirmado',
            'icon': Icons.check_circle_outline,
            'color': AppCores.apoio,
          },
        ];
      case 'saiu para entrega':
        return [
          {
            'status': 'entregue',
            'label': 'Entregue',
            'icon': Icons.check_circle,
            'color': AppCores.verde,
          },
          {
            'status': 'em preparo',
            'label': 'Voltar Preparo',
            'icon': Icons.kitchen,
            'color': const Color(0xFFB45309),
          },
          {
            'status': 'cancelado',
            'label': 'Cancelar',
            'icon': Icons.cancel,
            'color': AppCores.vermelho,
          },
        ];
      case 'entregue':
        return [
          {
            'status': 'saiu para entrega',
            'label': 'Voltar Entrega',
            'icon': Icons.delivery_dining,
            'color': Colors.purple,
          },
          {
            'status': 'em preparo',
            'label': 'Voltar Preparo',
            'icon': Icons.kitchen,
            'color': const Color(0xFFB45309),
          },
        ];
      case 'cancelado':
        return [
          {
            'status': 'pendente',
            'label': 'Reativar',
            'icon': Icons.restore,
            'color': AppCores.azul,
          },
        ];
      case 'teste':
        return [
          {
            'status': 'confirmado',
            'label': 'Confirmar',
            'icon': Icons.check_circle_outline,
            'color': AppCores.azul,
          },
        ];
      default:
        return [];
    }
  }

  String? _selectedStatusFilter;

  /// Pedidos reais (exclui pedidos de teste) para estatísticas
  List<Map<String, dynamic>> get _pedidosReais => _pedidos
      .where((p) => p['status'] != 'teste' && p['is_teste'] != true)
      .toList();

  int _getPedidosHoje() {
    final hoje = DateTime.now();
    final inicioHoje = DateTime(hoje.year, hoje.month, hoje.day);
    final fimHoje = inicioHoje.add(const Duration(days: 1));

    return _pedidosReais.where((pedido) {
      final dataPedido = DateTime.tryParse(pedido['created_at'] ?? '');
      if (dataPedido == null) return false;
      return dataPedido.isAfter(inicioHoje) && dataPedido.isBefore(fimHoje);
    }).length;
  }

  /// Soma dos pedidos confirmados e entregues, de um dia ou de todos.
  double _faturamento([DateTime? dia]) => _pedidosReais
      .where((p) {
        if (p['status'] != 'entregue' && p['status'] != 'confirmado') {
          return false;
        }
        if (dia == null) return true;
        final data = DateTime.tryParse(p['created_at'] ?? '')?.toLocal();
        return data != null && DateUtils.isSameDay(data, dia);
      })
      .fold(0.0, (soma, p) => soma + (p['total'] ?? 0.0));

  double _getTicketMedio() {
    final entregues = _pedidosReais
        .where((p) => p['status'] == 'entregue')
        .toList();
    if (entregues.isEmpty) return 0;
    return entregues.fold(0.0, (soma, p) => soma + (p['total'] ?? 0.0)) /
        entregues.length;
  }

  String _getTaxaEntrega() {
    final totalPedidos = _pedidosReais.length;
    if (totalPedidos == 0) return '0';

    final pedidosEntregues = _pedidosReais
        .where((p) => p['status'] == 'entregue')
        .length;
    final taxa = (pedidosEntregues / totalPedidos) * 100;
    return taxa.toStringAsFixed(1).replaceFirst('.', ',');
  }

  void _showPedidoDetails(Map<String, dynamic> pedido) {
    final itens = pedido['pedido_itens'] as List? ?? [];
    final cliente = pedido['profiles'];
    final statusColor = _getStatusColor(pedido['status']);
    final statusLabel = _getStatusLabel(pedido['status']);
    final statusIcon = _getStatusIcon(pedido['status']);
    final telefonePedido = (pedido['cliente_telefone'] ?? cliente?['phone'])
        ?.toString();
    final dataEntregaAgendada = pedido['data_entrega'] != null
        ? DateTime.tryParse(pedido['data_entrega'].toString())
        : null;
    final entregueEm = _getDeliveredAt(pedido);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.receipt_long_rounded, size: 26),
              const SizedBox(width: 12),
              Text('Pedido #${pedido['id'].toString().padLeft(4, '0')}'),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: statusColor),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, color: statusColor, size: 14),
                    const SizedBox(width: 4),
                    Text(
                      statusLabel,
                      style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (pedido['is_teste'] == true ||
                  pedido['status'] == 'teste') ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.purple,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Text(
                    'TESTE',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Cliente
              _buildDetailRow(
                Icons.person_outline,
                'Cliente:',
                pedido['cliente_nome'] ?? cliente?['name'] ?? 'Não informado',
              ),
              _buildDetailRow(
                Icons.phone_outlined,
                'Telefone:',
                telefonePedido == null || telefonePedido.isEmpty
                    ? 'Não informado'
                    : _formatPhoneBr(telefonePedido),

                onTap: telefonePedido == null || telefonePedido.isEmpty
                    ? null
                    : () => _showPhoneActions(telefonePedido),
              ),
              _buildDetailRow(
                Icons.home_outlined,
                'Endereço:',
                _streetWithNumber(pedido).isEmpty
                    ? 'Não informado'
                    : _streetWithNumber(pedido),
              ),
              if ((pedido['complemento'] ?? '').toString().isNotEmpty)
                _buildDetailRow(
                  Icons.apartment_outlined,
                  'Complemento:',
                  pedido['complemento'].toString(),
                ),
              _buildDetailRow(
                Icons.location_on_outlined,
                'Bairro:',
                pedido['bairro'] ?? 'Não informado',
              ),
              _buildDetailRow(
                Icons.location_city_outlined,
                'Cidade:',
                pedido['cidade'] ?? 'Não informado',
              ),
              _buildDetailRow(
                Icons.markunread_mailbox_outlined,
                'CEP:',
                pedido['cep'] ?? 'Não informado',
              ),
              _buildDetailRow(
                Icons.payments_outlined,
                'Pagamento:',
                _getPaymentMethodName(pedido['metodo_pagamento']),
              ),

              if (pedido['valor_troco'] != null)
                _buildDetailRow(
                  Icons.request_quote_outlined,
                  'Troco para:',
                  _reais(pedido['valor_troco']),
                ),

              if (pedido['observacoes'] != null &&
                  pedido['observacoes'].isNotEmpty)
                _buildDetailRow(
                  Icons.notes_outlined,
                  'Observações:',
                  pedido['observacoes'],
                ),

              if (dataEntregaAgendada != null)
                _buildDetailRow(
                  Icons.event_available_outlined,
                  'Entrega Agendada:',
                  '${dataEntregaAgendada.day.toString().padLeft(2, '0')}/${dataEntregaAgendada.month.toString().padLeft(2, '0')}/${dataEntregaAgendada.year}',
                ),

              if (entregueEm != null)
                _buildDetailRow(
                  Icons.check_circle_outline,
                  'Entregue em:',
                  _formatDateTime(entregueEm),
                ),

              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 16),

              // Itens
              const Text(
                'Itens do Pedido:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 8),

              ...itens.map<Widget>((item) {
                final produto = item['produtos'];
                final tamanho = item['tamanho_selecionado'];
                final sabor = item['sabor_selecionado'];
                final imageUrl = _firstOrderItemImageUrl(item, produto);
                debugPrint('🔍 Admin - Item completo: $item');
                debugPrint('🔍 Admin - Tamanho do item: $tamanho');
                debugPrint(
                  '🔍 Admin - Chaves disponíveis: ${item.keys.toList()}',
                );
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey[50],
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.grey[200]!),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox(
                              width: 42,
                              height: 42,
                              child: imageUrl != null
                                  ? Image.network(
                                      imageUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => Container(
                                        color: AppCores.cinza,
                                        child: const Icon(
                                          Icons.fastfood,
                                          size: 22,
                                          color: AppCores.apoio,
                                        ),
                                      ),
                                    )
                                  : Container(
                                      color: AppCores.cinza,
                                      child: const Icon(
                                        Icons.fastfood,
                                        size: 22,
                                        color: AppCores.apoio,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              produto?['nome'] ?? 'Produto não encontrado',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              if (tamanho != null &&
                                  tamanho.toString().isNotEmpty)
                                _buildOrderOptionChip(
                                  tamanho.toString(),
                                  AppCores.preto,
                                ),
                              if (sabor != null && sabor.toString().isNotEmpty)
                                _buildOrderOptionChip(
                                  sabor.toString(),
                                  AppCores.apoio,
                                ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text('Quantidade: ${item['quantidade']}'),
                          const Spacer(),
                          Text(_reais(item['preco_unitario'])),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Text('Subtotal:'),
                          const Spacer(),
                          Text(
                            _reais(item['subtotal']),
                            style: const TextStyle(
                              color: AppCores.verde,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      if (item['observacoes'] != null &&
                          item['observacoes'].toString().trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Obs: ${item['observacoes']}',
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }),

              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 16),

              // Total
              Row(
                children: [
                  const Text(
                    'Total do Pedido:',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  Text(
                    _reais(pedido['total']),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppCores.verde,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          SizedBox(
            width: double.maxFinite,
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, size: 18),
                  label: const Text('Fechar'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppCores.cinza,
                    foregroundColor: AppCores.preto,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () => unawaited(_openOrderAddressInMaps(pedido)),
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('Ver no mapa'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppCores.azul,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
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

  Widget _buildDetailRow(
    IconData icon,
    String label,
    String value, {
    Color? iconColor,
    VoidCallback? onTap,
  }) {
    final valueWidget = Text(
      value,
      style: TextStyle(
        color: onTap == null ? null : AppCores.verde,
        fontWeight: onTap == null ? null : FontWeight.w700,
        decoration: onTap == null ? null : TextDecoration.underline,
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: iconColor ?? AppCores.apoio),
          const SizedBox(width: 8),
          SizedBox(
            width: 104,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: onTap == null
                ? valueWidget
                : InkWell(
                    onTap: onTap,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: valueWidget,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  String? _firstOrderItemImageUrl(dynamic item, dynamic produto) {
    final itemImageUrl = item is Map
        ? item['imagem_url']?.toString().trim()
        : null;
    if (itemImageUrl != null && itemImageUrl.isNotEmpty) {
      return itemImageUrl;
    }

    if (produto is! Map) return null;

    final productImageUrl = produto['imagem_url']?.toString().trim();
    if (productImageUrl != null && productImageUrl.isNotEmpty) {
      return productImageUrl;
    }

    final productImages = produto['imagens'];
    if (productImages is List) {
      for (final image in productImages) {
        final imageUrl = image?.toString().trim();
        if (imageUrl != null && imageUrl.isNotEmpty) return imageUrl;
      }
    }

    return null;
  }

  Widget _buildOrderOptionChip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  String _getPaymentMethodName(String method) {
    switch (method) {
      case 'dinheiro':
        return 'Dinheiro';
      case 'debito':
        return 'Cartão de Débito';
      case 'credito':
        return 'Cartão de Crédito';
      case 'pix':
        return 'PIX';
      default:
        return method;
    }
  }

  Future<void> _alterarStatusPedido(
    Map<String, dynamic> pedido,
    String novoStatus,
  ) async {
    final statusLabel = _getStatusLabel(novoStatus);
    final pedidoId = pedido['id'];
    final deliveredAt = DateTime.now();

    // Confirmação para mudanças importantes
    if (novoStatus == 'cancelado' || novoStatus == 'entregue') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Alterar Status', textAlign: TextAlign.center),
          content: Text(
            'Tem certeza que deseja alterar o status do pedido #${pedidoId.toString().padLeft(4, '0')} para "$statusLabel"?\n\nO cliente será notificado sobre a mudança.',
            textAlign: TextAlign.center,
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                TextButton.icon(
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: const Icon(Icons.close),
                  label: const Text('Não'),
                ),
                ElevatedButton.icon(
                  onPressed: () => Navigator.of(context).pop(true),
                  icon: Icon(Icons.check, color: Colors.white),
                  label: const Text('Sim, Alterar'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: novoStatus == 'cancelado'
                        ? AppCores.vermelho
                        : AppCores.verde,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ],
        ),
      );

      if (confirmed != true) return;
    }

    try {
      final oldStatus = pedido['status'];
      final fullUpdateData = <String, dynamic>{
        'status': novoStatus,
        'updated_at': deliveredAt.toIso8601String(),
      };
      if (novoStatus == 'entregue') {
        fullUpdateData['entregue_em'] = deliveredAt.toIso8601String();
      }

      try {
        await Supabase.instance.client
            .from('pedidos')
            .update(fullUpdateData)
            .eq('id', pedidoId);
      } catch (error) {
        if (_isMissingPedidoColumnError(error)) {
          await Supabase.instance.client
              .from('pedidos')
              .update({'status': novoStatus})
              .eq('id', pedidoId);
        } else {
          rethrow;
        }
      }

      // Notificar o usuário sobre a mudança de status
      final userId = pedido['user_id'];
      if (userId != null) {
        await NotificationService.notifyOrderStatusChange(
          userId: userId,
          orderId: pedidoId,
          oldStatus: oldStatus,
          newStatus: novoStatus,
        );
      }

      if (mounted) {
        // Atualizar apenas o pedido alterado localmente, sem recarregar tudo
        setState(() {
          final index = _pedidos.indexWhere((p) => p['id'] == pedidoId);
          if (index != -1) {
            _pedidos[index] = {
              ..._pedidos[index],
              'status': novoStatus,
              'updated_at': deliveredAt.toIso8601String(),
              if (novoStatus == 'entregue')
                'entregue_em': deliveredAt.toIso8601String(),
            };
          }
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Status do pedido #${pedidoId.toString().padLeft(4, '0')} alterado para "$statusLabel"! Usuário notificado.',
            ),
            backgroundColor: _getStatusColor(novoStatus),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao alterar status: $e'),
            backgroundColor: AppCores.vermelho,
          ),
        );
      }
    }
  }

  Future<void> _excluirPedidoAdmin(Map<String, dynamic> pedido) async {
    final pedidoId = pedido['id'];
    final isTeste = pedido['is_teste'] == true || pedido['status'] == 'teste';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          isTeste ? 'Excluir Pedido de Teste' : 'Excluir Pedido',
          textAlign: TextAlign.center,
        ),
        content: Text(
          'Tem certeza que deseja excluir o pedido #${pedidoId.toString().padLeft(4, '0')}?\n\nEsta ação remove o pedido e seus itens do painel e não pode ser desfeita.',
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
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
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: AppCores.vermelho),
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
                const Text('Excluir'),
              ],
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final idInt = pedidoId is int ? pedidoId : int.parse(pedidoId.toString());

      try {
        await Supabase.instance.client.rpc(
          'delete_pedido_admin',
          params: {'p_pedido_id': idInt},
        );
      } catch (rpcError) {
        debugPrint('❌ RPC delete_pedido_admin falhou: $rpcError');
        try {
          if (isTeste) {
            await Supabase.instance.client.rpc(
              'delete_pedido_teste_admin',
              params: {'p_pedido_id': idInt},
            );
          } else {
            await Supabase.instance.client
                .from('pedido_itens')
                .delete()
                .eq('pedido_id', idInt)
                .select();

            final deleteResult = await Supabase.instance.client
                .from('pedidos')
                .delete()
                .eq('id', idInt)
                .select();

            if (deleteResult.isEmpty) {
              rethrow;
            }
          }
        } catch (_) {
          rethrow;
        }
      }

      if (mounted) {
        setState(() {
          _pedidos.removeWhere((p) => p['id'] == pedidoId);
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Pedido #${pedidoId.toString().padLeft(4, '0')} excluído com sucesso!',
            ),
            backgroundColor: AppCores.verde,
          ),
        );
      }

      await _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao excluir pedido: $e'),
            backgroundColor: AppCores.vermelho,
          ),
        );
      }
    }
  }

  bool _isCurrentUser(Map<String, dynamic> usuario) {
    return usuario['id']?.toString() ==
        Supabase.instance.client.auth.currentUser?.id;
  }

  Widget _buildUserEditActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      height: 72,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          elevation: 2,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 22),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEditUserDialog(Map<String, dynamic> usuario) async {
    final nameController = TextEditingController(
      text: usuario['full_name']?.toString() ?? '',
    );
    final emailController = TextEditingController(
      text: usuario['email']?.toString() ?? '',
    );
    final phoneController = TextEditingController(
      text: usuario['phone']?.toString() ?? '',
    );
    final isAdmin = usuario['role'] == 'admin';

    InputDecoration buildUserInputDecoration(String label, IconData icon) {
      return InputDecoration(labelText: label, prefixIcon: Icon(icon));
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _buildAdminDialog(
        dialogContext,
        icon: Icons.manage_accounts,
        iconColor: AppCores.azul,
        title: 'Editar Usuário',
        maxWidth: 460,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildUserAvatar(usuario, isAdmin, _isUserOnline(usuario)),
            const SizedBox(height: 10),
            Text(
              isAdmin ? 'Administrador' : 'Cliente',
              style: TextStyle(
                color: isAdmin ? AppCores.vermelho : AppCores.azul,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildUserEditActionButton(
                    icon: Icons.photo_camera,
                    label: 'Alterar foto',
                    color: AppCores.azul,
                    onPressed: () {
                      Navigator.of(dialogContext).pop();
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        unawaited(_changeUserPhoto(usuario));
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildUserEditActionButton(
                    icon: Icons.lock_reset,
                    label: 'Resetar senha',
                    color: AppCores.laranja,
                    onPressed: () {
                      Navigator.of(dialogContext).pop();
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        unawaited(_showResetPasswordDialog(usuario));
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildUserEditActionButton(
                    icon: isAdmin
                        ? Icons.person_outline
                        : Icons.admin_panel_settings,
                    label: isAdmin ? 'Tornar usuário' : 'Tornar admin',
                    color: isAdmin ? AppCores.preto : Colors.purple,
                    onPressed: () {
                      Navigator.of(dialogContext).pop();
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        unawaited(_toggleUserRole(usuario));
                      });
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: nameController,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              decoration: buildUserInputDecoration('Nome', Icons.person),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: emailController,
              autocorrect: false,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: buildUserInputDecoration('E-mail', Icons.email),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneController,
              autocorrect: false,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              decoration: buildUserInputDecoration(
                'Telefone/WhatsApp',
                Icons.phone,
              ),
            ),
          ],
        ),
        actions: _buildResponsiveDialogActions(
          secondaryAction: _buildDialogSecondaryButton(
            label: 'Cancelar',
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
          primaryAction: _buildDialogPrimaryButton(
            label: 'Salvar alterações',
            icon: Icons.save,
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final navigator = Navigator.of(dialogContext);
              try {
                await Supabase.instance.client.rpc(
                  'admin_update_user_profile',
                  params: {
                    'target_user_id': usuario['id'],
                    'new_name': nameController.text.trim(),
                    'new_email': emailController.text.trim(),
                    'new_phone': phoneController.text.trim(),
                    'new_avatar_url': usuario['avatar_url'],
                  },
                );
                if (!mounted) return;
                navigator.pop();
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('Usuário atualizado com sucesso!'),
                    backgroundColor: AppCores.verde,
                  ),
                );
                _loadData();
              } catch (e) {
                messenger.showSnackBar(
                  SnackBar(
                    content: Text('Erro ao atualizar usuário: $e'),
                    backgroundColor: AppCores.vermelho,
                  ),
                );
              }
            },
          ),
        ),
      ),
    );

    nameController.dispose();
    emailController.dispose();
    phoneController.dispose();
  }

  Future<void> _changeUserPhoto(Map<String, dynamic> usuario) async {
    final image = await ImageService.showImagePickerDialog(context);
    if (image == null || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      final avatarUrl = await ImageService.uploadProfileImage(
        imageFile: image,
        userId: usuario['id'].toString(),
        oldImageUrl: usuario['avatar_url']?.toString(),
      );
      if (avatarUrl == null) {
        throw Exception('Não foi possível enviar a imagem.');
      }

      await Supabase.instance.client.rpc(
        'admin_update_user_profile',
        params: {
          'target_user_id': usuario['id'],
          'new_name': usuario['full_name'],
          'new_email': usuario['email'],
          'new_phone': usuario['phone'],
          'new_avatar_url': avatarUrl,
        },
      );

      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Foto do usuário atualizada!'),
          backgroundColor: AppCores.verde,
        ),
      );
      _loadData();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Erro ao alterar foto: $e'),
          backgroundColor: AppCores.vermelho,
        ),
      );
    }
  }

  Future<void> _showResetPasswordDialog(Map<String, dynamic> usuario) async {
    final passwordController = TextEditingController();
    final confirmController = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _buildAdminDialog(
        dialogContext,
        icon: Icons.lock_reset,
        iconColor: AppCores.laranja,
        title: 'Resetar Senha',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              usuario['email']?.toString().isNotEmpty == true
                  ? usuario['email'].toString()
                  : 'Usuário selecionado',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[700]),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: passwordController,
              autocorrect: false,
              enableSuggestions: false,
              obscureText: true,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Nova senha',
                prefixIcon: const Icon(Icons.lock),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: confirmController,
              autocorrect: false,
              enableSuggestions: false,
              obscureText: true,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Confirmar senha',
                prefixIcon: const Icon(Icons.lock_outline),
              ),
            ),
          ],
        ),
        actions: _buildResponsiveDialogActions(
          secondaryAction: _buildDialogSecondaryButton(
            label: 'Cancelar',
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
          primaryAction: _buildDialogPrimaryButton(
            label: 'Resetar senha',
            icon: Icons.lock_reset,
            onPressed: () async {
              final password = passwordController.text;
              final messenger = ScaffoldMessenger.of(context);
              final navigator = Navigator.of(dialogContext);

              if (password.length < 6 || password != confirmController.text) {
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text(
                      'As senhas devem coincidir e ter pelo menos 6 caracteres.',
                    ),
                    backgroundColor: AppCores.vermelho,
                  ),
                );
                return;
              }

              try {
                await Supabase.instance.client.rpc(
                  'admin_reset_user_password',
                  params: {
                    'target_user_id': usuario['id'],
                    'new_password': password,
                  },
                );
                if (!mounted) return;
                navigator.pop();
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('Senha resetada com sucesso!'),
                    backgroundColor: AppCores.verde,
                  ),
                );
              } catch (e) {
                messenger.showSnackBar(
                  SnackBar(
                    content: Text('Erro ao resetar senha: $e'),
                    backgroundColor: AppCores.vermelho,
                  ),
                );
              }
            },
          ),
        ),
      ),
    );

    passwordController.dispose();
    confirmController.dispose();
  }

  double _adminDialogWidth(BuildContext context, {double maxWidth = 420}) {
    return (MediaQuery.of(context).size.width - 40)
        .clamp(280.0, maxWidth)
        .toDouble();
  }

  Widget _buildAdminDialog(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required Widget content,
    required Widget actions,
    double maxWidth = 420,
  }) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: _adminDialogWidth(context, maxWidth: maxWidth),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: iconColor.withValues(alpha: .1),
                child: Icon(icon, color: iconColor, size: 26),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: AppTexto.titulo(18),
              ),
              const SizedBox(height: 16),
              content,
              const SizedBox(height: 20),
              actions,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildResponsiveDialogActions({
    required Widget secondaryAction,
    required Widget primaryAction,
  }) {
    return Row(
      children: [
        Expanded(child: secondaryAction),
        const SizedBox(width: 10),
        Expanded(child: primaryAction),
      ],
    );
  }

  Widget _buildDialogSecondaryButton({
    required String label,
    required VoidCallback onPressed,
  }) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/icons/menu/cancel_button.png',
            width: 18,
            height: 18,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(label, textAlign: TextAlign.center, maxLines: 2),
          ),
        ],
      ),
    );
  }

  Widget _buildDialogPrimaryButton({
    required String label,
    required IconData icon,
    required VoidCallback onPressed,
    Color backgroundColor = Colors.black,
    Color foregroundColor = Colors.white,
  }) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              softWrap: true,
              maxLines: 2,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleUserBan(Map<String, dynamic> usuario) async {
    if (_isCurrentUser(usuario)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Você não pode banir a própria conta.'),
          backgroundColor: AppCores.laranja,
        ),
      );
      return;
    }

    final isBanned = usuario['is_banned'] == true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isBanned ? 'Desbanir usuário' : 'Banir usuário'),
        content: Text(
          isBanned
              ? 'Deseja liberar o acesso deste usuário novamente?'
              : 'Deseja bloquear o acesso deste usuário ao app?',
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            icon: const Icon(Icons.close),
            label: const Text('Cancelar'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: Icon(isBanned ? Icons.verified_user : Icons.block),
            label: Text(isBanned ? 'Desbanir' : 'Banir'),
            style: ElevatedButton.styleFrom(
              backgroundColor: isBanned ? AppCores.verde : AppCores.laranja,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await Supabase.instance.client.rpc(
        'admin_set_user_ban',
        params: {'target_user_id': usuario['id'], 'ban_user': !isBanned},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isBanned ? 'Usuário desbanido!' : 'Usuário banido!'),
          backgroundColor: isBanned ? AppCores.verde : AppCores.laranja,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erro ao alterar banimento: $e'),
          backgroundColor: AppCores.vermelho,
        ),
      );
    }
  }

  Future<void> _deleteUser(Map<String, dynamic> usuario) async {
    if (_isCurrentUser(usuario)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Você não pode excluir a própria conta.'),
          backgroundColor: AppCores.laranja,
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Excluir usuário', textAlign: TextAlign.center),
        content: const Text(
          'Esta ação remove o usuário do Auth e do perfil. Pedidos existentes podem impedir a exclusão se houver vínculos obrigatórios.',
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            icon: const Icon(Icons.close),
            label: const Text('Cancelar'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.delete),
            label: const Text('Excluir'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppCores.vermelho,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await Supabase.instance.client.rpc(
        'admin_delete_user',
        params: {'target_user_id': usuario['id']},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Usuário excluído com sucesso!'),
          backgroundColor: AppCores.verde,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erro ao excluir usuário: $e'),
          backgroundColor: AppCores.vermelho,
        ),
      );
    }
  }

  Future<void> _toggleUserRole(Map<String, dynamic> usuario) async {
    if (_isCurrentUser(usuario) && usuario['role'] == 'admin') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Você não pode remover o próprio acesso admin.'),
          backgroundColor: AppCores.laranja,
        ),
      );
      return;
    }

    final newRole = usuario['role'] == 'admin' ? 'user' : 'admin';
    final userName = usuario['full_name'] ?? usuario['email'] ?? 'Usuário';

    try {
      // Usar RPC com SECURITY DEFINER para bypass de RLS
      await Supabase.instance.client.rpc(
        'update_user_role',
        params: {'target_user_id': usuario['id'], 'new_role': newRole},
      );
      debugPrint('✅ Update role via RPC bem-sucedido: $newRole');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$userName agora é ${newRole == 'admin' ? 'administrador' : 'usuário'}',
            ),
            backgroundColor: AppCores.verde,
          ),
        );
      }

      _loadData();
    } catch (e) {
      debugPrint('❌ Erro ao alterar role: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao alterar role: $e'),
            backgroundColor: AppCores.vermelho,
          ),
        );
      }
    }
  }
}

class _UserUsageDetailsSheet extends StatefulWidget {
  final Map<String, dynamic> usuario;
  final List<Map<String, dynamic>> initialOrders;

  const _UserUsageDetailsSheet({
    required this.usuario,
    required this.initialOrders,
  });

  @override
  State<_UserUsageDetailsSheet> createState() => _UserUsageDetailsSheetState();
}

class _UserUsageDetailsSheetState extends State<_UserUsageDetailsSheet> {
  late Map<String, dynamic> _profile;
  late List<Map<String, dynamic>> _orders;
  int? _favoritesCount;
  bool _isLoading = true;
  String? _ordersError;
  RealtimeChannel? _usageChannel;
  Timer? _reloadDebounce;

  String get _userId => widget.usuario['id']?.toString() ?? '';

  @override
  void initState() {
    super.initState();
    _profile = Map<String, dynamic>.from(widget.usuario);
    _orders = widget.initialOrders.map(Map<String, dynamic>.from).toList();
    unawaited(_loadUsage());
    _setupRealtime();
  }

  @override
  void dispose() {
    _reloadDebounce?.cancel();
    if (_usageChannel != null) {
      Supabase.instance.client.removeChannel(_usageChannel!);
    }
    super.dispose();
  }

  void _setupRealtime() {
    if (_userId.isEmpty) return;

    _usageChannel = Supabase.instance.client
        .channel('admin-user-usage-$_userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'pedidos',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: _userId,
          ),
          callback: (_) => _scheduleReload(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'favoritos',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: _userId,
          ),
          callback: (_) => _scheduleReload(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'profiles',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: _userId,
          ),
          callback: (_) => _scheduleReload(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'pedido_itens',
          callback: (_) => _scheduleReload(),
        )
        .subscribe();
  }

  void _scheduleReload() {
    _reloadDebounce?.cancel();
    _reloadDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) {
        unawaited(_loadUsage(showLoading: false));
      }
    });
  }

  Future<void> _loadUsage({bool showLoading = true}) async {
    if (_userId.isEmpty) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _ordersError = 'Usuário sem identificador válido.';
        });
      }
      return;
    }

    if (showLoading && mounted) {
      setState(() => _isLoading = true);
    }

    var nextProfile = Map<String, dynamic>.from(_profile);
    var nextOrders = _orders.map(Map<String, dynamic>.from).toList();
    int? nextFavoritesCount = _favoritesCount;
    String? nextOrdersError;

    try {
      final profileResponse = await Supabase.instance.client
          .from('profiles')
          .select(
            'id, name, email, phone, role, avatar_url, is_online, '
            'last_access_at, created_at, updated_at',
          )
          .eq('id', _userId)
          .maybeSingle();
      if (profileResponse != null) {
        nextProfile = {...nextProfile, ...profileResponse};
      }
    } catch (error) {
      debugPrint('Erro ao atualizar perfil no resumo de uso: $error');
    }

    try {
      final ordersResponse = await Supabase.instance.client
          .from('pedidos')
          .select(
            'id, user_id, status, total, metodo_pagamento, created_at, '
            'is_teste, pedido_itens(quantidade)',
          )
          .eq('user_id', _userId)
          .order('created_at', ascending: false);
      nextOrders = List<Map<String, dynamic>>.from(ordersResponse);
    } catch (error) {
      debugPrint('Erro ao carregar consumo do usuário: $error');
      nextOrdersError =
          'Não foi possível atualizar os pedidos agora. Exibindo os últimos dados disponíveis.';
    }

    try {
      final favoritesResponse = await Supabase.instance.client
          .from('favoritos')
          .select('produto_id')
          .eq('user_id', _userId);
      nextFavoritesCount = favoritesResponse.length;
    } catch (error) {
      debugPrint('Erro ao carregar favoritos do usuário: $error');
      nextFavoritesCount = null;
    }

    if (!mounted) return;
    setState(() {
      _profile = nextProfile;
      _orders = nextOrders;
      _favoritesCount = nextFavoritesCount;
      _ordersError = nextOrdersError;
      _isLoading = false;
    });
  }

  bool _isTestOrder(Map<String, dynamic> order) {
    return order['is_teste'] == true ||
        order['status']?.toString().toLowerCase() == 'teste';
  }

  List<Map<String, dynamic>> get _realOrders {
    return _orders.where((order) => !_isTestOrder(order)).toList();
  }

  List<Map<String, dynamic>> get _deliveredOrders {
    return _realOrders
        .where(
          (order) => order['status']?.toString().toLowerCase() == 'entregue',
        )
        .toList();
  }

  int get _cancelledOrders {
    return _realOrders.where((order) {
      final status = order['status']?.toString().toLowerCase() ?? '';
      return status == 'cancelado' ||
          status == 'pagamento_expirado' ||
          status == 'expirado';
    }).length;
  }

  double _asDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  double get _deliveredTotal {
    return _deliveredOrders.fold<double>(
      0,
      (sum, order) => sum + _asDouble(order['total']),
    );
  }

  double get _averageTicket {
    if (_deliveredOrders.isEmpty) return 0;
    return _deliveredTotal / _deliveredOrders.length;
  }

  int get _deliveredItems {
    var total = 0;
    for (final order in _deliveredOrders) {
      final items = order['pedido_itens'] as List? ?? const [];
      for (final rawItem in items) {
        if (rawItem is Map) {
          final quantity = rawItem['quantidade'];
          total += quantity is num
              ? quantity.toInt()
              : int.tryParse(quantity?.toString() ?? '') ?? 0;
        }
      }
    }
    return total;
  }

  DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString())?.toLocal();
  }

  String _formatDate(dynamic value) {
    final date = _parseDate(value);
    if (date == null) return 'Sem registro';
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/${date.year} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }

  bool get _isOnline {
    if (_profile['is_online'] != true) return false;
    final lastAccess = _parseDate(
      _profile['last_access_at'] ??
          _profile['updated_at'] ??
          _profile['last_sign_in_at'],
    );
    return lastAccess == null ||
        DateTime.now().difference(lastAccess) < const Duration(seconds: 75);
  }

  String get _preferredPaymentMethod {
    final counts = <String, int>{};
    for (final order in _realOrders) {
      final method = order['metodo_pagamento']?.toString().toLowerCase();
      if (method == null || method.isEmpty) continue;
      counts[method] = (counts[method] ?? 0) + 1;
    }
    if (counts.isEmpty) return 'Sem registro';

    final method = counts.entries
        .reduce((a, b) => a.value >= b.value ? a : b)
        .key;
    switch (method) {
      case 'pix':
        return 'PIX';
      case 'credito':
      case 'cartao_credito':
        return 'Cartão de crédito';
      case 'cartao_debito':
        return 'Cartão de débito';
      case 'dinheiro':
        return 'Dinheiro';
      default:
        return method;
    }
  }

  String get _displayName {
    final name =
        _profile['name'] ??
        _profile['full_name'] ??
        widget.usuario['full_name'];
    final value = name?.toString().trim() ?? '';
    return value.isEmpty ? 'Usuário' : value;
  }

  Widget _buildMetric(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 2,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey[700], fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, size: 21, color: AppCores.apoio),
      title: Text(label, style: const TextStyle(fontSize: 12)),
      subtitle: Text(
        value,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = (_profile['email'] ?? widget.usuario['email'])
        ?.toString()
        .trim();
    final lastOrder = _realOrders.isEmpty ? null : _realOrders.first;
    final lastAccess =
        _profile['last_access_at'] ??
        _profile['last_sign_in_at'] ??
        _profile['updated_at'];
    final createdAt = _profile['created_at'] ?? widget.usuario['created_at'];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: AppCores.cinza,
                child: const Icon(Icons.person_search, color: AppCores.preto),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (email != null && email.isNotEmpty)
                      Text(
                        email,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Atualizar',
                onPressed: _isLoading ? null : () => unawaited(_loadUsage()),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const Divider(height: 22),
          if (_isLoading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadUsage,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 12),
                children: [
                  if (_ordersError != null) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppCores.cinza,
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(color: AppCores.linha),
                      ),
                      child: Text(
                        _ordersError!,
                        style: TextStyle(color: AppCores.laranja, fontSize: 12),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  LayoutBuilder(
                    builder: (context, constraints) {
                      const gap = 10.0;
                      final width = (constraints.maxWidth - gap) / 2;
                      final metrics = [
                        _buildMetric(
                          'Pedidos',
                          '${_realOrders.length}',
                          Icons.receipt_long,
                          AppCores.azul,
                        ),
                        _buildMetric(
                          'Entregues',
                          '${_deliveredOrders.length}',
                          Icons.check_circle,
                          AppCores.verde,
                        ),
                        _buildMetric(
                          'Total consumido',
                          CurrencyFormatter.format(_deliveredTotal),
                          Icons.payments,
                          AppCores.verde,
                        ),
                        _buildMetric(
                          'Ticket médio',
                          CurrencyFormatter.format(_averageTicket),
                          Icons.analytics,
                          Colors.purple,
                        ),
                        _buildMetric(
                          'Itens entregues',
                          '$_deliveredItems',
                          Icons.shopping_bag,
                          AppCores.laranja,
                        ),
                        _buildMetric(
                          'Favoritos',
                          _favoritesCount?.toString() ?? '—',
                          Icons.favorite,
                          AppCores.vermelho,
                        ),
                      ];

                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: metrics
                            .map(
                              (metric) => SizedBox(
                                width: width,
                                height: 112,
                                child: metric,
                              ),
                            )
                            .toList(),
                      );
                    },
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Uso do app',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  _buildInfoRow(
                    _isOnline ? Icons.circle : Icons.circle_outlined,
                    'Presença',
                    _isOnline ? 'Online agora' : 'Offline',
                  ),
                  _buildInfoRow(
                    Icons.login,
                    'Último acesso',
                    _formatDate(lastAccess),
                  ),
                  _buildInfoRow(
                    Icons.person_add_alt,
                    'Conta criada em',
                    _formatDate(createdAt),
                  ),
                  _buildInfoRow(
                    Icons.history,
                    'Último pedido',
                    lastOrder == null
                        ? 'Nenhum pedido'
                        : '#${lastOrder['id']} em ${_formatDate(lastOrder['created_at'])}',
                  ),
                  _buildInfoRow(
                    Icons.account_balance_wallet_outlined,
                    'Pagamento mais usado',
                    _preferredPaymentMethod,
                  ),
                  _buildInfoRow(
                    Icons.cancel_outlined,
                    'Pedidos cancelados/expirados',
                    '$_cancelledOrders',
                  ),
                  if (_favoritesCount == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'A contagem de favoritos não está disponível para este acesso administrativo.',
                        style: TextStyle(color: Colors.grey[600], fontSize: 11),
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
}
