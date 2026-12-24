import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/supabase_config.dart';
import 'services/carrinho_ao_vivo.dart';
import 'services/cart_service.dart';
import 'services/app_settings_service.dart';
import 'services/catalog_sync_service.dart';
import 'services/mapbox_configuration_service.dart';
import 'services/notification_service.dart';
import 'services/remote_push_service.dart';
import 'auth_wrapper.dart';
import 'theme/app_theme.dart';
import 'widgets/efeitos.dart';
import 'widgets/favorite_heart_animation.dart';
import 'widgets/mandatory_update_gate.dart';
import 'screens/checkout_screen.dart';

Future<void> main() async {
  // Garante que os bindings do Flutter foram inicializados
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(AppTema.barrasDoSistema);
  await MapboxConfigurationService.initialize();

  // Inicializa o Supabase com configuração segura
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.anonKey,
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
      detectSessionInUri: false,
    ),
  );

  await AppSettingsService.loadCatalogVisibility();
  CatalogSyncService.instance.start();

  // Inicializa Firebase Messaging para push remoto (se configurado via dart-define).
  await RemotePushService.initialize();

  // Inicializa o serviço de notificações
  await NotificationService.initialize();

  // Restaura o carrinho salvo localmente antes de renderizar a interface.
  await CartService().loadCart();
  CarrinhoAoVivo.instance.iniciar();

  unawaited(FavoriteHeartAnimation.preload());
  runApp(const MyApp());
}

// Você pode criar uma variável global para facilitar o acesso ao cliente
final supabase = Supabase.instance.client;

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Carro das Delícias',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: CarrinhoAoVivo.avisos,
      builder: (context, child) => CamadaEfeitos(
        child: MandatoryUpdateGate(child: child ?? const SizedBox.shrink()),
      ),
      navigatorObservers: [Efeitos.observador],
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routes: {'/checkout': (context) => const CheckoutScreen()},
      theme: AppTema.claro,
      home: const AuthWrapper(),
    );
  }
}
