import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Cores da marca: a Kombi amarela com o preto da logo.
abstract final class AppCores {
  static const amarelo = Color(0xFFFFC21A);
  static const amareloEscuro = Color(0xFFF0A800);
  static const amareloClaro = Color(0xFFFFF0C2);
  static const cafe = Color(0xFF1E1511);
  static const fundo = Color(0xFFFAF7F2);
  static const cartao = Colors.white;
  static const linha = Color(0xFFEBE4DA);
  static const apoio = Color(0xFF6E645A);
  static const goiaba = Color(0xFFC8243A);
  static const folha = Color(0xFF1B7F45);

  static const sombra = [
    BoxShadow(color: Color(0x14301A0A), blurRadius: 18, offset: Offset(0, 6)),
  ];
}

/// Versões das cores do Material afinadas para a marca. Têm os mesmos tons
/// (50 a 900), então servem no lugar de Colors.orange, Colors.green etc.
abstract final class Paleta {
  static const cafe = AppCores.cafe;

  static const po = MaterialColor(0xFF8A7F74, {
    50: Color(0xFFFAF8F5),
    100: Color(0xFFF4F0EA),
    200: Color(0xFFEAE3D9),
    300: Color(0xFFD9D1C5),
    400: Color(0xFFB5AA9D),
    500: Color(0xFF8A7F74),
    600: Color(0xFF6E645A),
    700: Color(0xFF544C44),
    800: Color(0xFF3A342E),
    900: Color(0xFF241F1B),
  });

  static const caramelo = MaterialColor(0xFFB95408, {
    50: Color(0xFFFFF6E8),
    100: Color(0xFFFFEACB),
    200: Color(0xFFFFD9A0),
    300: Color(0xFFFFBE66),
    400: Color(0xFFEE8F2C),
    500: Color(0xFFB95408),
    600: Color(0xFFA54A06),
    700: Color(0xFF8C3E06),
    800: Color(0xFF713207),
    900: Color(0xFF582708),
  });

  static const folha = MaterialColor(0xFF1B7F45, {
    50: Color(0xFFEAF6EE),
    100: Color(0xFFCFEAD8),
    200: Color(0xFFA6D8B7),
    300: Color(0xFF6FBE8C),
    400: Color(0xFF3B9E63),
    500: Color(0xFF1B7F45),
    600: Color(0xFF17713D),
    700: Color(0xFF136234),
    800: Color(0xFF0F502B),
    900: Color(0xFF0B3D21),
  });

  static const goiaba = MaterialColor(0xFFC8243A, {
    50: Color(0xFFFDEDEF),
    100: Color(0xFFFAD3D8),
    200: Color(0xFFF3A8B1),
    300: Color(0xFFE97684),
    400: Color(0xFFDA465A),
    500: Color(0xFFC8243A),
    600: Color(0xFFB31E33),
    700: Color(0xFF99192B),
    800: Color(0xFF7D1524),
    900: Color(0xFF61101C),
  });

  static const anil = MaterialColor(0xFF2B5E9E, {
    50: Color(0xFFECF2F9),
    100: Color(0xFFD3E1F1),
    200: Color(0xFFAAC5E3),
    300: Color(0xFF78A2CF),
    400: Color(0xFF4A7EB8),
    500: Color(0xFF2B5E9E),
    600: Color(0xFF25528B),
    700: Color(0xFF1F4575),
    800: Color(0xFF19385F),
    900: Color(0xFF132B49),
  });

  static const uva = MaterialColor(0xFF6A3D8F, {
    50: Color(0xFFF4EEF8),
    100: Color(0xFFE4D6EE),
    200: Color(0xFFCAAFDD),
    300: Color(0xFFAA82C7),
    400: Color(0xFF885AAD),
    500: Color(0xFF6A3D8F),
    600: Color(0xFF5D357E),
    700: Color(0xFF4E2C6A),
    800: Color(0xFF3F2456),
    900: Color(0xFF301B42),
  });
}

abstract final class AppTexto {
  /// Letra gordinha de vitrine: títulos e preços.
  static TextStyle titulo(double tamanho, {Color cor = AppCores.cafe}) =>
      TextStyle(
        fontFamily: 'Bagel',
        fontSize: tamanho,
        color: cor,
        height: 1.08,
        fontWeight: FontWeight.w400,
        letterSpacing: 0,
      );

  static TextStyle corpo(
    double tamanho, {
    Color cor = AppCores.cafe,
    FontWeight peso = FontWeight.w500,
    double altura = 1.32,
  }) => TextStyle(
    fontFamily: 'Figtree',
    fontSize: tamanho,
    color: cor,
    height: altura,
    fontWeight: peso,
    letterSpacing: 0,
  );
}

abstract final class AppTema {
  static const barrasDoSistema = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
  );

  static ThemeData get claro {
    const forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(16)),
    );
    OutlineInputBorder borda(Color cor, [double largura = 1.2]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: cor, width: largura),
        );
    final texto = AppTexto.corpo(15);

    return ThemeData(
      fontFamily: 'Figtree',
      scaffoldBackgroundColor: AppCores.fundo,
      colorScheme: const ColorScheme.light(
        primary: AppCores.cafe,
        onPrimary: Colors.white,
        secondary: AppCores.amarelo,
        onSecondary: AppCores.cafe,
        surface: Colors.white,
        onSurface: AppCores.cafe,
        error: AppCores.goiaba,
        outline: AppCores.linha,
      ),
      splashColor: const Color(0x22FFC21A),
      highlightColor: const Color(0x11FFC21A),
      appBarTheme: AppBarTheme(
        systemOverlayStyle: barrasDoSistema,
        backgroundColor: AppCores.amarelo,
        foregroundColor: AppCores.cafe,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: AppTexto.titulo(22),
        iconTheme: const IconThemeData(color: AppCores.cafe),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppCores.cafe,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppCores.linha,
          disabledForegroundColor: AppCores.apoio,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 15),
          shape: forma,
          textStyle: AppTexto.corpo(16, peso: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppCores.cafe,
          side: const BorderSide(color: AppCores.cafe, width: 1.4),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 15),
          shape: forma,
          textStyle: AppTexto.corpo(16, peso: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppCores.cafe,
          textStyle: AppTexto.corpo(15, peso: FontWeight.w700),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppCores.cafe,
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
        enabledBorder: borda(const Color(0xFFD9D1C5)),
        disabledBorder: borda(AppCores.linha),
        focusedBorder: borda(AppCores.cafe, 2),
        errorBorder: borda(AppCores.goiaba),
        focusedErrorBorder: borda(AppCores.goiaba, 2),
        labelStyle: AppTexto.corpo(15, cor: AppCores.apoio),
        hintStyle: AppTexto.corpo(15, cor: AppCores.apoio),
        prefixIconColor: AppCores.apoio,
        suffixIconColor: AppCores.apoio,
      ),
      cardTheme: const CardThemeData(
        color: AppCores.cartao,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(22)),
          side: BorderSide(color: AppCores.linha),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: AppCores.amarelo,
        showCheckmark: false,
        side: const BorderSide(color: AppCores.linha),
        shape: const StadiumBorder(),
        labelStyle: AppTexto.corpo(14, peso: FontWeight.w600),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(28)),
        ),
        titleTextStyle: AppTexto.titulo(22),
        contentTextStyle: texto,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shadowColor: const Color(0x55301A0A),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(24)),
        ),
        textStyle: texto,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppCores.cafe,
        actionTextColor: AppCores.amarelo,
        contentTextStyle: AppTexto.corpo(
          15,
          cor: Colors.white,
          peso: FontWeight.w600,
        ),
        shape: forma,
      ),
      dividerTheme: const DividerThemeData(color: AppCores.linha, thickness: 1),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppCores.cafe,
      ),
      textTheme: TextTheme(
        headlineLarge: AppTexto.titulo(32),
        headlineMedium: AppTexto.titulo(27),
        headlineSmall: AppTexto.titulo(22),
        titleLarge: AppTexto.titulo(20),
        titleMedium: AppTexto.corpo(16, peso: FontWeight.w700),
        titleSmall: AppTexto.corpo(14, peso: FontWeight.w700),
        bodyLarge: AppTexto.corpo(16),
        bodyMedium: AppTexto.corpo(14.5),
        bodySmall: AppTexto.corpo(13, cor: AppCores.apoio),
        labelLarge: AppTexto.corpo(15, peso: FontWeight.w700),
      ),
    );
  }
}

/// Barra amarela com a queda em V da frente da Kombi.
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
