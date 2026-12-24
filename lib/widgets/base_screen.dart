import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Widget base para todas as telas do app
/// Inclui estilização padrão, animação de entrada e transição suave
class BaseScreen extends StatelessWidget {
  static const double alturaCabecalho = 72;

  final String? title;
  final Widget child;
  final bool showAppBar;
  final bool showBackButton;
  final VoidCallback? onBackPressed;
  final List<Widget>? actions;
  final Widget? floatingActionButton;
  final FloatingActionButtonLocation? floatingActionButtonLocation;
  final bool centerTitle;
  final bool useSafeArea;
  final Color? backgroundColor;
  final EdgeInsetsGeometry? padding;

  const BaseScreen({
    super.key,
    required this.child,
    this.title,
    this.showAppBar = true,
    this.showBackButton = true,
    this.onBackPressed,
    this.actions,
    this.floatingActionButton,
    this.floatingActionButtonLocation,
    this.centerTitle = true,
    this.useSafeArea = true,
    this.backgroundColor,
    this.padding,
  });

  /// Função utilitária para navegação com transição suave
  static Future<dynamic> push(BuildContext context, Widget page) {
    return Navigator.of(context).push(_createRoute(page));
  }

  /// Função utilitária para substituir tela com transição suave
  static Future<dynamic> pushReplacement(BuildContext context, Widget page) {
    return Navigator.of(context).pushReplacement(_createRoute(page));
  }

  /// Cria uma rota com animação de fade
  static PageRouteBuilder _createRoute(Widget page) {
    return PageRouteBuilder(
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(opacity: animation, child: child);
      },
      transitionDuration: const Duration(milliseconds: 400),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasAppBar = showAppBar && title != null;
    final resolvedPadding =
        (padding ??
                const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0))
            .resolve(Directionality.of(context));
    final effectivePadding = resolvedPadding.copyWith(
      bottom: 0,
      top: hasAppBar ? 0 : resolvedPadding.top,
    );

    final Widget content = MediaQuery.removePadding(
      context: context,
      removeBottom: true,
      child: Padding(padding: effectivePadding, child: child),
    );

    return Scaffold(
      backgroundColor: backgroundColor ?? AppCores.fundo,
      resizeToAvoidBottomInset: true,
      appBar: hasAppBar
          ? PreferredSize(
              preferredSize: const Size.fromHeight(alturaCabecalho),
              child: CabecalhoAmarelo(
                titulo: title!,
                aoVoltar:
                    showBackButton &&
                        (Navigator.of(context).canPop() ||
                            onBackPressed != null)
                    ? onBackPressed ?? () => Navigator.of(context).pop()
                    : null,
                acoes: actions ?? const [],
              ),
            )
          : null,
      floatingActionButton: floatingActionButton,
      floatingActionButtonLocation: floatingActionButtonLocation,
      body: useSafeArea ? SafeArea(top: !hasAppBar, child: content) : content,
    );
  }
}

/// Cabeçalho das telas: amarelo, com a borda em V da frente da Kombi.
class CabecalhoAmarelo extends StatelessWidget {
  const CabecalhoAmarelo({
    super.key,
    required this.titulo,
    this.aoVoltar,
    this.acoes = const [],
  });

  final String titulo;
  final VoidCallback? aoVoltar;
  final List<Widget> acoes;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTema.barrasDoSistema,
      child: ClipPath(
        clipper: const FormaKombi(queda: 14),
        child: ColoredBox(
          color: AppCores.amarelo,
          child: SafeArea(
            bottom: false,
            child: Container(
              height: BaseScreen.alturaCabecalho,
              padding: EdgeInsets.fromLTRB(
                aoVoltar == null ? 20 : 10,
                0,
                8,
                14,
              ),
              child: Row(
                children: [
                  if (aoVoltar != null) ...[
                    IconButton(
                      tooltip: 'Voltar',
                      onPressed: aoVoltar,
                      style: IconButton.styleFrom(
                        backgroundColor: AppCores.cafe,
                        foregroundColor: Colors.white,
                        fixedSize: const Size(42, 42),
                      ),
                      icon: const Icon(Icons.arrow_back_rounded, size: 22),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(titulo, style: AppTexto.titulo(25)),
                    ),
                  ),
                  ...acoes,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
