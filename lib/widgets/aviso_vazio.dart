import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'kombi.dart';

/// Tela sem conteúdo: a Kombi parada, o que aconteceu e o próximo passo.
class AvisoVazio extends StatelessWidget {
  const AvisoVazio({
    super.key,
    required this.titulo,
    required this.texto,
    this.botao,
    this.icone,
    this.aoTocar,
  });

  final String titulo;
  final String texto;
  final String? botao;
  final IconData? icone;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        28,
        24,
        28,
        84 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Kombi(largura: 190),
          Container(height: 3, width: 230, color: AppCores.cafe),
          const SizedBox(height: 26),
          Text(titulo, textAlign: TextAlign.center, style: AppTexto.titulo(25)),
          const SizedBox(height: 8),
          Text(
            texto,
            textAlign: TextAlign.center,
            style: AppTexto.corpo(16, cor: AppCores.apoio, altura: 1.4),
          ),
          if (botao != null) ...[
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: aoTocar,
              icon: Icon(icone ?? Icons.arrow_forward_rounded, size: 22),
              label: Text(botao!),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppCores.amarelo,
                foregroundColor: AppCores.cafe,
                minimumSize: const Size(0, 54),
                padding: const EdgeInsets.symmetric(horizontal: 26),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
