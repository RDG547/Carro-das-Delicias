import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Foto redonda do perfil, com os botões de trocar e remover no próprio
/// círculo. Depois de escolher uma foto, eles viram confirmar e cancelar.
class FotoPerfil extends StatelessWidget {
  const FotoPerfil({
    super.key,
    required this.imagem,
    required this.inicial,
    required this.aoTrocar,
    required this.aoConfirmar,
    required this.aoCancelar,
    this.aoRemover,
    this.escolhida = false,
    this.enviando = false,
  });

  final ImageProvider? imagem;
  final String inicial;
  final bool escolhida;
  final bool enviando;
  final VoidCallback aoTrocar, aoConfirmar, aoCancelar;
  final VoidCallback? aoRemover;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 112,
    height: 108,
    child: Stack(
      children: [
        Positioned(
          left: 8,
          top: 2,
          child: GestureDetector(
            onTap: enviando ? null : aoTrocar,
            child: CircleAvatar(
              radius: 48,
              backgroundColor: AppCores.preto,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 320),
                transitionBuilder: (filho, a) => ScaleTransition(
                  scale: Tween(begin: .85, end: 1.0).animate(a),
                  child: FadeTransition(opacity: a, child: filho),
                ),
                child: CircleAvatar(
                  key: ValueKey(imagem),
                  radius: 45,
                  backgroundColor: Colors.white,
                  backgroundImage: imagem,
                  child: imagem == null
                      ? Text(inicial, style: AppTexto.titulo(34))
                      : null,
                ),
              ),
            ),
          ),
        ),
        if (enviando)
          const Positioned(
            left: 8,
            top: 2,
            child: SizedBox.square(
              dimension: 96,
              child: CircularProgressIndicator(
                strokeWidth: 4,
                color: AppCores.verde,
              ),
            ),
          )
        else ...[
          if (escolhida || aoRemover != null)
            Positioned(
              left: 0,
              bottom: 0,
              child: _BotaoNoCirculo(
                dica: escolhida ? 'Cancelar' : 'Remover foto',
                icone: escolhida
                    ? Icons.close_rounded
                    : Icons.delete_outline_rounded,
                cor: escolhida ? AppCores.vermelho : Colors.white,
                corIcone: escolhida ? Colors.white : AppCores.vermelho,
                aoTocar: escolhida ? aoCancelar : aoRemover!,
              ),
            ),
          Positioned(
            right: 0,
            bottom: 0,
            child: _BotaoNoCirculo(
              dica: escolhida
                  ? 'Confirmar foto'
                  : imagem == null
                  ? 'Adicionar foto'
                  : 'Trocar foto',
              icone: escolhida
                  ? Icons.check_rounded
                  : imagem == null
                  ? Icons.add_a_photo_rounded
                  : Icons.photo_camera_rounded,
              cor: escolhida ? AppCores.verde : AppCores.preto,
              aoTocar: escolhida ? aoConfirmar : aoTrocar,
            ),
          ),
        ],
      ],
    ),
  );
}

class _BotaoNoCirculo extends StatelessWidget {
  const _BotaoNoCirculo({
    required this.dica,
    required this.icone,
    required this.cor,
    required this.aoTocar,
    this.corIcone = Colors.white,
  });

  final String dica;
  final IconData icone;
  final Color cor;
  final Color corIcone;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: dica,
    onPressed: aoTocar,
    style: IconButton.styleFrom(
      backgroundColor: cor,
      foregroundColor: corIcone,
      side: BorderSide(
        color: cor == Colors.white ? AppCores.linha : Colors.white,
        width: cor == Colors.white ? 1.5 : 2.5,
      ),
      fixedSize: const Size(38, 38),
      minimumSize: const Size(38, 38),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    icon: AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (filho, a) => ScaleTransition(scale: a, child: filho),
      child: Icon(icone, key: ValueKey(icone), size: 19),
    ),
  );
}
