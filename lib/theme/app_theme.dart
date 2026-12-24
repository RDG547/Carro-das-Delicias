import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Cores da marca: preto e branco, como a logo. As outras só entram quando
/// dizem alguma coisa: verde nos preços e confirmações, vermelho em erro.
abstract final class AppCores {
  static const preto = Colors.black;
  static const branco = Colors.white;
  static const fundo = Colors.white;
  static const cartao = Colors.white;
  static const cinza = Color(0xFFF2F2F2);
  static const linha = Color(0xFFE0E0E0);
  static const apoio = Color(0xFF616161);
  static const vermelho = Color(0xFFD32F2F);
  static const verde = Color(0xFF2E7D32);

  /// Preço sobre fundo preto.
  static const verdeClaro = Color(0xFF7CE38B);
  static const laranja = Color(0xFFD84315);
  static const azul = Color(0xFF1565C0);

  /// Sabores, em qualquer tela.
  static const roxo = Color(0xFF7B1FA2);
  static const roxoClaro = Color(0xFFF1E1F7);

  /// Fundo dos botões de lixeira; a lixeira é sempre vermelha.
  static const vermelhoClaro = Color(0xFFFDE7E7);

  static const sombra = [
    BoxShadow(color: Color(0x1A000000), blurRadius: 12, offset: Offset(0, 3)),
  ];
}

/// Texto na fonte padrão do sistema.
abstract final class AppTexto {
  static TextStyle titulo(double tamanho, {Color cor = AppCores.preto}) =>
      TextStyle(
        fontSize: tamanho,
        color: cor,
        height: 1.2,
        fontWeight: FontWeight.bold,
      );

  static TextStyle corpo(
    double tamanho, {
    Color cor = AppCores.preto,
    FontWeight peso = FontWeight.w400,
    double altura = 1.3,
  }) => TextStyle(
    fontSize: tamanho,
    color: cor,
    height: altura,
    fontWeight: peso,
  );
}

abstract final class AppTema {
  static const barrasDoSistema = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
  );

  /// Botão que confirma uma exclusão.
  static final botaoExcluir = ElevatedButton.styleFrom(
    backgroundColor: AppCores.vermelhoClaro,
    foregroundColor: AppCores.vermelho,
  );

  /// O conteúdo do botão encolhe com o dedo e volta com um pulinho.
  static Widget _apertar(
    BuildContext context,
    Set<WidgetState> estados,
    Widget? filho,
  ) {
    final apertado = estados.contains(WidgetState.pressed);
    return AnimatedScale(
      scale: apertado ? .92 : 1,
      duration: Duration(milliseconds: apertado ? 80 : 320),
      curve: apertado ? Curves.easeOut : Curves.easeOutBack,
      child: filho,
    );
  }

  static ThemeData get claro {
    const forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
    );
    OutlineInputBorder borda(Color cor, [double largura = 1.2]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: cor, width: largura),
        );
    final texto = AppTexto.corpo(14);

    return ThemeData(
      scaffoldBackgroundColor: AppCores.fundo,
      colorScheme: const ColorScheme.light(
        primary: AppCores.preto,
        onPrimary: Colors.white,
        secondary: AppCores.preto,
        onSecondary: Colors.white,
        surface: Colors.white,
        onSurface: AppCores.preto,
        error: AppCores.vermelho,
        outline: AppCores.linha,
      ),
      appBarTheme: AppBarTheme(
        systemOverlayStyle: barrasDoSistema,
        backgroundColor: AppCores.preto,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 48,
        centerTitle: true,
        titleTextStyle: AppTexto.titulo(18, cor: Colors.white),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          foregroundBuilder: _apertar,
          backgroundColor: AppCores.preto,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppCores.linha,
          disabledForegroundColor: AppCores.apoio,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: forma,
          textStyle: AppTexto.corpo(15, peso: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundBuilder: _apertar,
          foregroundColor: AppCores.preto,
          side: const BorderSide(color: AppCores.preto, width: 1.4),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: forma,
          textStyle: AppTexto.corpo(15, peso: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundBuilder: _apertar,
          foregroundColor: AppCores.preto,
          textStyle: AppTexto.corpo(14, peso: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppCores.preto,
        foregroundColor: Colors.white,
        elevation: 2,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: borda(AppCores.linha),
        enabledBorder: borda(const Color(0xFFBDBDBD)),
        disabledBorder: borda(AppCores.linha),
        focusedBorder: borda(AppCores.preto, 2),
        errorBorder: borda(AppCores.vermelho),
        focusedErrorBorder: borda(AppCores.vermelho, 2),
        labelStyle: AppTexto.corpo(14, cor: AppCores.apoio),
        hintStyle: AppTexto.corpo(14, cor: AppCores.apoio),
        prefixIconColor: AppCores.apoio,
        suffixIconColor: AppCores.apoio,
      ),
      cardTheme: const CardThemeData(
        color: AppCores.cartao,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
          side: BorderSide(color: AppCores.linha),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: AppCores.preto,
        showCheckmark: false,
        side: const BorderSide(color: AppCores.linha),
        shape: const StadiumBorder(),
        labelStyle: AppTexto.corpo(13, peso: FontWeight.w500).copyWith(
          color: WidgetStateColor.resolveWith(
            (estados) => estados.contains(WidgetState.selected)
                ? Colors.white
                : AppCores.preto,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
        titleTextStyle: AppTexto.titulo(18),
        contentTextStyle: texto,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (estados) => estados.contains(WidgetState.selected)
              ? AppCores.preto
              : const Color(0xFFBDBDBD),
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shadowColor: const Color(0x40000000),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
        textStyle: texto,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppCores.preto,
        actionTextColor: Colors.white,
        contentTextStyle: AppTexto.corpo(14, cor: Colors.white),
        shape: forma,
      ),
      dividerTheme: const DividerThemeData(color: AppCores.linha, thickness: 1),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppCores.preto,
      ),
      textTheme: TextTheme(
        headlineLarge: AppTexto.titulo(32),
        headlineMedium: AppTexto.titulo(24),
        headlineSmall: AppTexto.titulo(20),
        titleLarge: AppTexto.titulo(18),
        titleMedium: AppTexto.corpo(16, peso: FontWeight.w500),
        titleSmall: AppTexto.corpo(14, peso: FontWeight.w500),
        bodyLarge: AppTexto.corpo(16),
        bodyMedium: AppTexto.corpo(14),
        bodySmall: AppTexto.corpo(12, cor: AppCores.apoio),
        labelLarge: AppTexto.corpo(14, peso: FontWeight.w500),
      ),
    );
  }
}

/// Barra com a queda em V da frente da Kombi.
class FormaKombi extends CustomClipper<Path> {
  const FormaKombi({this.queda = 16});

  final double queda;

  static Path caminho(Size s, double queda) {
    final base = s.height - queda, w = s.width;
    return Path()
      ..lineTo(w, 0)
      ..lineTo(w, base)
      ..cubicTo(w * .80, base, w * .70, s.height, w * .5, s.height)
      ..cubicTo(w * .30, s.height, w * .20, base, 0, base)
      ..close();
  }

  @override
  Path getClip(Size size) => caminho(size, queda);

  @override
  bool shouldReclip(FormaKombi oldClipper) => oldClipper.queda != queda;
}
