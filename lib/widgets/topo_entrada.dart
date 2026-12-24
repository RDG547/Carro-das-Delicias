import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'kombi.dart';

/// Topo preto das telas de entrar e de criar conta. Com o teclado aberto,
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
    final kombi = (tela.width * (alta ? .56 : .42)).clamp(130.0, 250.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTema.barrasDoSistema,
      child: ClipPath(
        clipper: const FormaKombi(queda: 20),
        child: ColoredBox(
          color: AppCores.preto,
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
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.zero,
                        ),
                        icon: const Icon(Icons.arrow_back),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Text(
                        titulo,
                        style: AppTexto.titulo(
                          compacto || aoVoltar != null ? 24 : 32,
                          cor: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                if (!compacto) ...[
                  const SizedBox(height: 4),
                  Text(apoio, style: AppTexto.corpo(16, cor: Colors.white70)),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: kombi * Kombi.proporcao + 8,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: -24,
                          right: -24,
                          bottom: 5,
                          child: Container(height: 2, color: Colors.white),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 5,
                          child: Kombi(largura: kombi),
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
