import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'kombi.dart';

/// Topo amarelo das telas de entrar e de criar conta. Com o teclado aberto,
/// encolhe para sobrar espaço para os campos.
class TopoEntrada extends StatelessWidget {
  const TopoEntrada({
    super.key,
    required this.titulo,
    required this.apoio,
    required this.compacto,
    this.aoVoltar,
  });

  final String titulo;
  final String apoio;
  final bool compacto;
  final VoidCallback? aoVoltar;

  @override
  Widget build(BuildContext context) {
    final tela = MediaQuery.sizeOf(context);
    final topo = MediaQuery.paddingOf(context).top;
    // Em tela alta sobra lugar embaixo do formulário: a Kombi cresce.
    final alta = tela.height >= 800 && aoVoltar == null;
    final kombi = (tela.width * (alta ? .66 : .44)).clamp(140.0, 300.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTema.barrasDoSistema,
      child: ClipPath(
        clipper: const FormaKombi(queda: 20),
        child: ColoredBox(
          color: AppCores.amarelo,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              topo + (alta && !compacto ? 28 : 14),
              24,
              20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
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
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Text(
                        titulo,
                        style: AppTexto.titulo(
                          compacto || aoVoltar != null ? 27 : (alta ? 46 : 36),
                        ),
                      ),
                    ),
                  ],
                ),
                if (!compacto) ...[
                  const SizedBox(height: 4),
                  Text(apoio, style: AppTexto.corpo(17)),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: kombi * .62 + 8,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: -24,
                          right: -24,
                          bottom: 5,
                          child: Container(height: 3, color: AppCores.cafe),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 3,
                          child: Kombi(largura: kombi, som: true),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
