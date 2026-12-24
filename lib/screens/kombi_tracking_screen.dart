import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/delivery_geofence_service.dart';
import '../utils/mapa_3d.dart';
import '../utils/tracking_camera_state.dart';
import '../utils/trajeto_kombi.dart';
import '../services/location_tracking_service.dart';
import '../widgets/app_menu.dart';
import '../widgets/main_navigation_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/aviso_vazio.dart';
import '../widgets/base_screen.dart';
import '../widgets/efeitos.dart';
import '../widgets/kombi.dart';
import '../widgets/tracking_info_sheet.dart';

class KombiTrackingScreen extends StatefulWidget {
  const KombiTrackingScreen({super.key});

  @override
  State<KombiTrackingScreen> createState() => _KombiTrackingScreenState();
}

class _KombiTrackingScreenState extends State<KombiTrackingScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static const double _bottomNavbarHeight = 88.0;
  static const double _bottomNavbarGap = 20.0;

  MapboxMap? _mapboxMap;
  PointAnnotationManager? _pointAnnotationManager;
  final LocationTrackingService _trackingService = LocationTrackingService();
  StreamSubscription? _locationSubscription;

  final _trajeto = TrajetoKombi();
  late final Ticker _andar;
  PointAnnotation? _marcador;
  final _desenhos = <String>{};
  bool _estiloPreparado = false;
  bool _desenhando = false;
  bool _desenharDeNovo = false;
  double _giro = 0;
  double _inclinacao = TrackingCameraState.defaultPitch;
  Timer? _locationReconnectTimer;
  Timer? _relogio;

  Point? _kombiLocation;
  bool _isOnline = false;
  DateTime? _lastUpdate;
  bool _isAdmin = false;
  double _currentZoom = TrackingCameraState.defaultZoom;
  final _cameraState = TrackingCameraState();
  String? _currentAddress;
  bool _isLoadingAddress = false;
  String? _lastGeocodeKey;
  int _addressRequestId = 0;

  // Multi-Kombi support
  List<Map<String, dynamic>> _allKombis = [];
  String? _selectedAdminId;
  final Map<String, String> _vendorNames = {};

  bool _isSheetExpanded = false;

  bool _isKombiOnline(Map<String, dynamic> kombi) {
    return LocationTrackingService.isKombiRecentlyOnline(kombi);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _andar = createTicker(_passo);

    kombiOnlineStatus.addListener(_onKombiStatusChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAdminStatus();
    });
    _loadInitialLocation();
    _subscribeToLocationUpdates();
    // A Kombi que parou de mandar a posição sai do mapa mesmo sem aviso novo.
    _relogio = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted || _selectedAdminId == null) return;
      final online = _allKombis.any(_isKombiOnline);
      online ? setState(() {}) : _semKombi();
    });
  }

  void _semKombi() {
    _andar.stop();
    _trajeto.esquecer();
    setState(() {
      _isOnline = false;
      _kombiLocation = null;
      _largarMapa();
      _cameraState.reset();
      _selectedAdminId = null;
    });
  }

  void _largarMapa() {
    _mapboxMap = null;
    _pointAnnotationManager = null;
    _marcador = null;
    _estiloPreparado = false;
    _desenhos.clear();
  }

  void _onKombiStatusChanged() {
    debugPrint(
      '🔔 KombiTracking - Status global mudou para: ${kombiOnlineStatus.value}',
    );
    if (!mounted) return;

    if (!kombiOnlineStatus.value) {
      _semKombi();
    } else if (_selectedAdminId == null || _kombiLocation == null) {
      unawaited(_loadInitialLocation());
    }
  }

  Future<void> _checkAdminStatus() async {
    if (_isAdmin) return;

    try {
      final user = Supabase.instance.client.auth.currentUser;
      debugPrint(
        '🔍 KombiTracking - Verificando admin status - user: ${user?.id}',
      );

      if (user == null) {
        debugPrint('⚠️ KombiTracking - Usuário não autenticado');
        return;
      }

      final response = await Supabase.instance.client
          .from('profiles')
          .select('role')
          .eq('id', user.id)
          .maybeSingle();

      debugPrint('📊 KombiTracking - Resposta da query: $response');

      if (mounted && response != null) {
        final isAdmin = response['role'] == 'admin';
        debugPrint('✅ KombiTracking - is_admin definido como: $isAdmin');
        if (_isAdmin != isAdmin) {
          setState(() => _isAdmin = isAdmin);
        }
      } else {
        debugPrint('⚠️ KombiTracking - Response null ou widget desmontado');
      }
    } catch (e) {
      debugPrint('❌ KombiTracking - Erro ao verificar status admin: $e');
    }
  }

  Future<void> _loadInitialLocation() async {
    final kombis = await _trackingService.getAllOnlineKombis();
    if (kombis.isNotEmpty && mounted) {
      await _loadVendorNames(kombis);
      if (!mounted) return;
      setState(() => _allKombis = kombis);
      final selected =
          kombis.where((k) => k['admin_id'] == _selectedAdminId).firstOrNull ??
          kombis.first;
      final id = selected['admin_id'] as String;
      _selectKombi(id, recenter: _selectedAdminId != id || _mapboxMap == null);
    } else if (mounted) {
      _allKombis = [];
      _semKombi();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    kombiOnlineStatus.removeListener(_onKombiStatusChanged);
    _locationSubscription?.cancel();
    _locationReconnectTimer?.cancel();
    _relogio?.cancel();
    _andar.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    unawaited(_loadInitialLocation());
    _subscribeToLocationUpdates();
  }

  void _subscribeToLocationUpdates() {
    unawaited(_locationSubscription?.cancel());
    _locationReconnectTimer?.cancel();
    _locationSubscription = _trackingService.watchAllKombis().listen(
      (allData) {
        if (!mounted) return;

        final onlineKombis = allData.where(_isKombiOnline).toList();

        // Carregar nomes de vendedores novos
        final currentIds = _vendorNames.keys.toSet();
        final hasNewIds = allData.any(
          (k) => !currentIds.contains(k['admin_id'] as String),
        );
        if (hasNewIds) {
          _loadVendorNames(allData);
        }

        setState(() => _allKombis = allData);

        if (onlineKombis.isEmpty) {
          _semKombi();
          return;
        }

        // Se a kombi selecionada ficou offline, selecionar a primeira online
        final selectedStillOnline = onlineKombis.any(
          (k) => k['admin_id'] == _selectedAdminId,
        );
        if (!selectedStillOnline) {
          _selectKombi(onlineKombis.first['admin_id'] as String);
          return;
        }

        // Atualizar localização da kombi selecionada
        final selected = onlineKombis.firstWhere(
          (k) => k['admin_id'] == _selectedAdminId,
        );
        _receber(selected);
      },
      onError: (error) {
        if (mounted) {
          debugPrint('Erro ao receber localização: $error');
          _scheduleLocationReconnect();
        }
      },
      onDone: _scheduleLocationReconnect,
    );
  }

  void _scheduleLocationReconnect() {
    if (!mounted) return;
    _locationReconnectTimer?.cancel();
    _locationReconnectTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      unawaited(_loadInitialLocation());
      _subscribeToLocationUpdates();
    });
  }

  Future<void> _loadVendorNames(List<Map<String, dynamic>> kombis) async {
    final adminIds = kombis.map((k) => k['admin_id'] as String).toList();
    final newNames = await _trackingService.getVendorNames(adminIds);
    if (mounted) {
      setState(() => _vendorNames.addAll(newNames));
      unawaited(_desenhar());
    }
  }

  void _selectKombi(String adminId, {bool recenter = true}) {
    final kombi = _allKombis.firstWhere(
      (k) => k['admin_id'] == adminId,
      orElse: () => <String, dynamic>{},
    );
    if (kombi.isEmpty) return;

    if (_selectedAdminId != adminId) {
      _trajeto.esquecer();
      setState(() {
        _selectedAdminId = adminId;
        _currentAddress = null;
        _lastGeocodeKey = null;
        _addressRequestId++;
        _isLoadingAddress = false;
      });
    }
    _receber(kombi, recenter: recenter);
  }

  /// Nova posição da Kombi escolhida: ela anda até lá, e o mapa vai junto.
  void _receber(Map<String, dynamic> kombi, {bool recenter = false}) {
    final latitude = (kombi['latitude'] as num?)?.toDouble();
    final longitude = (kombi['longitude'] as num?)?.toDouble();
    if (latitude == null || longitude == null) return _semKombi();

    final agora = DateTime.now();
    _trajeto.ir((lat: latitude, lng: longitude), agora);
    setState(() {
      _kombiLocation = Point(coordinates: Position(longitude, latitude));
      _isOnline = _isKombiOnline(kombi);
      _lastUpdate = DateTime.tryParse('${kombi['updated_at']}') ?? agora;
    });
    if (_trajeto.andando(agora) && !_andar.isActive) _andar.start();
    unawaited(_desenhar());
    unawaited(_animateToLocation(recenter: recenter));
    unawaited(_reverseGeocode(latitude, longitude));
  }

  void _passo(Duration _) {
    if (!_trajeto.andando(DateTime.now())) _andar.stop();
    unawaited(_desenhar());
  }

  /// Põe a Kombi no mapa, na posição e no ângulo deste instante.
  Future<void> _desenhar() async {
    if (_desenhando) {
      _desenharDeNovo = true;
      return;
    }
    _desenhando = true;
    try {
      do {
        _desenharDeNovo = false;
        await _atualizarMarcador();
      } while (mounted && _desenharDeNovo);
    } catch (erro) {
      debugPrint('Kombi não desenhada: $erro');
    } finally {
      _desenhando = false;
    }
  }

  Future<void> _atualizarMarcador() async {
    final mapa = _mapboxMap, camada = _pointAnnotationManager;
    final agora = DateTime.now(), ponto = _trajeto.em(agora);
    if (mapa == null || camada == null || ponto == null) return;

    final desenho = TrajetoKombi.desenho(
      _trajeto.rumoEm(agora),
      _giro,
      _inclinacao,
    );
    final imagem = 'kombi-$desenho';
    if (!_desenhos.contains(imagem)) {
      final dados = await rootBundle.load(
        'assets/images/kombi3d/$desenho.webp',
      );
      if (!identical(_mapboxMap, mapa)) return;
      await mapa.style.addStyleImage(
        imagem,
        2.7,
        MbxImage(
          width: 264,
          height: 240,
          data: dados.buffer.asUint8List(
            dados.offsetInBytes,
            dados.lengthInBytes,
          ),
        ),
        false,
        const [],
        const [],
        null,
      );
      if (!identical(_mapboxMap, mapa)) return;
      _desenhos.add(imagem);
    }

    final local = Point(coordinates: Position(ponto.lng, ponto.lat));
    // De longe a Kombi diminui, mas continua fácil de achar.
    final tamanho = (.55 + ((_currentZoom - 11) / 5).clamp(0.0, 1.0) * .45);
    final nome = _vendorNames[_selectedAdminId] ?? 'Kombi';
    // As rodas ficam em cima do ponto, e não o meio do desenho.
    final rodas = [0.0, desenho.startsWith('alto') ? -5.0 : -10.0];
    final marcador = _marcador;
    if (marcador == null) {
      final novo = await camada.create(
        PointAnnotationOptions(
          geometry: local,
          iconImage: imagem,
          iconSize: tamanho,
          iconOffset: rodas,
          iconEmissiveStrength: 1,
          iconOcclusionOpacity: 1,
          textField: nome,
          textAnchor: TextAnchor.TOP,
          textOffset: const [0, 2.6],
          textSize: 13,
          textColor: Colors.black.toARGB32(),
          textHaloColor: Colors.white.toARGB32(),
          textHaloWidth: 2,
          textEmissiveStrength: 1,
          textOcclusionOpacity: 1,
        ),
      );
      if (identical(_pointAnnotationManager, camada)) _marcador = novo;
      return;
    }
    marcador
      ..geometry = local
      ..iconImage = imagem
      ..iconSize = tamanho
      ..iconOffset = rodas
      ..textField = nome;
    await camada.update(marcador);
  }

  Future<void> _reverseGeocode(double latitude, double longitude) async {
    if (!mounted) return;
    final key =
        '${latitude.toStringAsFixed(4)},${longitude.toStringAsFixed(4)}';
    if (_lastGeocodeKey == key) return;
    _lastGeocodeKey = key;
    final requestId = ++_addressRequestId;
    setState(() => _isLoadingAddress = true);
    try {
      final address = await DeliveryGeofenceService.instance
          .reverseGeocodeCoordinates(latitude: latitude, longitude: longitude);
      if (!mounted || requestId != _addressRequestId) return;
      final parts = [
        address?.endereco,
        address?.numero,
        address?.bairro,
        address?.cidade,
      ].whereType<String>().where((part) => part.trim().isNotEmpty);
      setState(() {
        _currentAddress = parts.isEmpty
            ? 'Endereço não disponível'
            : parts.join(', ');
        _isLoadingAddress = false;
      });
    } catch (_) {
      if (!mounted || requestId != _addressRequestId) return;
      setState(() {
        _currentAddress = 'Endereço não disponível';
        _isLoadingAddress = false;
      });
    }
  }

  Future<void> _animateToLocation({bool recenter = false}) async {
    final map = _mapboxMap;
    final location = _kombiLocation;
    if (map == null || location == null) return;
    final camera = recenter
        ? _cameraState.recenter(location)
        : _cameraState.locationChanged(location);
    if (camera == null) return;
    recenter
        ? await map.flyTo(camera, MapAnimationOptions(duration: 900))
        : await map.easeTo(
            camera,
            MapAnimationOptions(
              duration: _trajeto.tempo.inMilliseconds.clamp(500, 4500),
            ),
          );
  }

  Future<void> _zoomIn() => _changeZoom(1);
  Future<void> _zoomOut() => _changeZoom(-1);

  Future<void> _changeZoom(double delta) async {
    final map = _mapboxMap;
    if (map == null) return;
    _cameraState.userGesture();
    final current = await map.getCameraState();
    if (!mounted || !identical(_mapboxMap, map)) return;
    _currentZoom = (current.zoom + delta).clamp(1.0, 22.0);
    await map.easeTo(
      CameraOptions(zoom: _currentZoom),
      MapAnimationOptions(duration: 300),
    );
  }

  double _mapControlsBottomInset(BuildContext context) {
    final view = View.of(context);
    final safeBottom = view.viewPadding.bottom / view.devicePixelRatio;
    return _bottomNavbarHeight + _bottomNavbarGap + safeBottom;
  }

  String _formatLastUpdate() {
    final ultima = _lastUpdate;
    if (ultima == null) return 'Aguardando a posição';
    final diff = DateTime.now().difference(ultima);
    if (diff.inSeconds < 40) return 'Posição ao vivo';
    if (diff.inMinutes < 1) return 'Atualizado há menos de 1 min';
    return 'Atualizado há ${diff.inMinutes} min';
  }

  void _onMapCreated(MapboxMap map) async {
    if (!mounted || _kombiLocation == null) return;
    _mapboxMap = map;
    await map.gestures.updateSettings(
      GesturesSettings(
        rotateEnabled: true,
        pitchEnabled: true,
        scrollEnabled: true,
        pinchToZoomEnabled: true,
        doubleTapToZoomInEnabled: true,
        doubleTouchToZoomOutEnabled: true,
        quickZoomEnabled: true,
        simultaneousRotateAndPinchToZoomEnabled: true,
      ),
    );
    await map.scaleBar.updateSettings(ScaleBarSettings(enabled: false));
    await map.compass.updateSettings(CompassSettings(enabled: false));
    // O estilo guardado no celular pode ficar pronto antes do aviso.
    if (await map.style.isStyleLoaded()) await _estiloPronto();
  }

  Future<void> _estiloPronto() async {
    final map = _mapboxMap;
    if (!mounted || map == null || _estiloPreparado) return;
    _estiloPreparado = true;
    await Mapa3D.preparar(map);
    final manager = await map.annotations.createPointAnnotationManager();
    if (!mounted || !identical(_mapboxMap, map)) return;
    await manager.setIconAllowOverlap(true);
    await manager.setTextOptional(true);
    if (!mounted || !identical(_mapboxMap, map)) return;
    _pointAnnotationManager = manager;
    // O viewport inicial já posicionou a câmera. Não sobrescreve um gesto
    // que possa ter ocorrido enquanto o mapa e o marcador carregavam.
    await _desenhar();
  }

  void _cameraMudou(CameraChangedEventData event) {
    final camera = event.cameraState;
    final mudou =
        (camera.bearing - _giro).abs() > .5 ||
        (camera.pitch - _inclinacao).abs() > 1 ||
        (camera.zoom - _currentZoom).abs() > .02;
    _currentZoom = camera.zoom;
    if (!mudou) return;
    _giro = camera.bearing;
    _inclinacao = camera.pitch;
    unawaited(_desenhar());
  }

  void _gesto() {
    if (!_cameraState.following) return;
    setState(_cameraState.userGesture);
  }

  @override
  Widget build(BuildContext context) {
    final mapControlsBottom = _mapControlsBottomInset(context);
    final sheetTop =
        MediaQuery.paddingOf(context).top + BaseScreen.alturaCabecalho;
    final alturaDetalhes =
        (MediaQuery.sizeOf(context).height - sheetTop - mapControlsBottom - 230)
            .clamp(80.0, 320.0);
    final location = _kombiLocation;

    return Scaffold(
      backgroundColor: Colors.white,
      extendBodyBehindAppBar: true,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(BaseScreen.alturaCabecalho),
        child: CabecalhoTela(
          titulo: 'Onde está a Kombi',
          aoVoltar: () =>
              MainNavigationProvider.of(context)?.navigateToPage?.call(0),
          acoes: [AppMenu(isGuestMode: false, isAdmin: _isAdmin)],
        ),
      ),
      body: location == null
          ? Padding(
              padding: EdgeInsets.only(top: sheetTop),
              child: const AvisoVazio(
                titulo: 'Nenhuma Kombi na rua agora',
                texto:
                    'Quando uma Kombi sair e compartilhar a localização, '
                    'ela aparece aqui sozinha.',
              ),
            )
          : Stack(
              children: [
                MapWidget(
                  key: const ValueKey('mapbox-map'),
                  styleUri: Mapa3D.estilo,
                  onMapCreated: _onMapCreated,
                  onStyleLoadedListener: (_) => _estiloPronto(),
                  viewport: _cameraState.initialViewport(location),
                  onCameraChangeListener: _cameraMudou,
                  onScrollListener: (_) => _gesto(),
                  onZoomListener: (_) => _gesto(),
                ),
                Positioned(
                  right: 16,
                  bottom: mapControlsBottom,
                  child: ControlesDoMapa(
                    seguindo: _cameraState.following,
                    aoAproximar: _zoomIn,
                    aoAfastar: _zoomOut,
                    aoCentralizar: () {
                      _animateToLocation(recenter: true);
                      setState(() {});
                    },
                  ),
                ),
                Positioned(
                  top: sheetTop + 12,
                  left: 16,
                  right: 16,
                  child: TrackingInfoSheet(
                    expanded: _isSheetExpanded,
                    maxHeight: alturaDetalhes,
                    onChanged: (expanded) =>
                        setState(() => _isSheetExpanded = expanded),
                    resumo: _resumo(),
                    child: _detalhes(),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _resumo() => Row(
    children: [
      LuzAoVivo(acesa: _isOnline, tamanho: 13),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isOnline ? 'Kombi na rua' : 'Kombi parada',
              style: AppTexto.titulo(16),
            ),
            Text(
              _currentAddress ?? 'Buscando o endereço...',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTexto.corpo(13, cor: AppCores.apoio),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _detalhes() {
    final online = _allKombis.where(_isKombiOnline).toList();
    final vendedor = _vendorNames[_selectedAdminId];

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (online.length > 1) ...[
            Text(
              'Escolha uma Kombi',
              style: AppTexto.corpo(13, peso: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final kombi in online)
                  if (kombi['admin_id'] as String case final id)
                    ChoiceChip(
                      label: Text(_vendorNames[id] ?? 'Vendedor'),
                      selected: id == _selectedAdminId,
                      onSelected: (_) => _selectKombi(id),
                    ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          if (vendedor != null) _linha(Icons.person_rounded, vendedor),
          _linha(
            Icons.location_on_rounded,
            _isLoadingAddress && _currentAddress == null
                ? 'Buscando o endereço...'
                : _currentAddress ?? 'Endereço não disponível',
          ),
          _linha(Icons.schedule_rounded, _formatLastUpdate()),
        ],
      ),
    );
  }

  Widget _linha(IconData icone, String texto) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icone, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(texto, style: AppTexto.corpo(14, altura: 1.4))),
      ],
    ),
  );
}

/// Botões do mapa: aproximar, afastar e voltar para a Kombi.
class ControlesDoMapa extends StatelessWidget {
  const ControlesDoMapa({
    super.key,
    required this.seguindo,
    required this.aoAproximar,
    required this.aoAfastar,
    required this.aoCentralizar,
  });

  final bool seguindo;
  final VoidCallback aoAproximar, aoAfastar, aoCentralizar;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Material(
        color: Colors.white,
        elevation: 6,
        shadowColor: Colors.black38,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            IconButton(
              tooltip: 'Aproximar',
              onPressed: aoAproximar,
              icon: const Icon(Icons.add_rounded),
            ),
            const SizedBox(width: 30, child: Divider(height: 1)),
            IconButton(
              tooltip: 'Afastar',
              onPressed: aoAfastar,
              icon: const Icon(Icons.remove_rounded),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Toque(
        child: Material(
          color: seguindo ? Colors.white : AppCores.preto,
          elevation: 6,
          shadowColor: Colors.black38,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: aoCentralizar,
            child: AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: Alignment.centerRight,
              child: SizedBox(
                height: 48,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(width: 12),
                    Icon(
                      Icons.my_location_rounded,
                      semanticLabel: 'Centralizar na Kombi',
                      color: seguindo ? AppCores.preto : Colors.white,
                    ),
                    if (!seguindo) ...[
                      const SizedBox(width: 8),
                      Text(
                        'Ver a Kombi',
                        style: AppTexto.corpo(
                          14,
                          cor: Colors.white,
                          peso: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    const SizedBox(width: 12),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}
