import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Pergunta antes de esvaziar o carrinho, com tudo no centro.
class LimparCarrinhoModal extends StatelessWidget {
  const LimparCarrinhoModal({
    super.key,
    required this.aoCancelar,
    required this.aoLimpar,
  });

  final VoidCallback aoCancelar;
  final VoidCallback aoLimpar;

  @override
  Widget build(BuildContext context) => AlertDialog(
    icon: const _Lixeira(),
    title: Text(
      'Limpar carrinho',
      textAlign: TextAlign.center,
      style: AppTexto.titulo(18),
    ),
    content: Text(
      'Tem certeza que deseja remover todos os itens do carrinho?',
      textAlign: TextAlign.center,
      style: AppTexto.corpo(14, cor: AppCores.apoio),
    ),
    actionsAlignment: MainAxisAlignment.center,
    actionsOverflowAlignment: OverflowBarAlignment.center,
    actionsOverflowButtonSpacing: 8,
    actions: [
      OutlinedButton(onPressed: aoCancelar, child: const Text('Cancelar')),
      ElevatedButton.icon(
        onPressed: aoLimpar,
        icon: const Icon(Icons.delete_outline_rounded, size: 18),
        label: const Text('Limpar'),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppCores.vermelho,
          foregroundColor: Colors.white,
        ),
      ),
    ],
  );
}

class _Lixeira extends StatelessWidget {
  const _Lixeira();

  @override
  Widget build(BuildContext context) => Center(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 620),
      curve: Curves.elasticOut,
      builder: (_, t, filho) => Transform.scale(scale: t, child: filho),
      child: Container(
        width: 60,
        height: 60,
        decoration: const BoxDecoration(
          color: Color(0xFFFDECEC),
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.remove_shopping_cart_rounded,
          color: AppCores.vermelho,
          size: 28,
        ),
      ),
    ),
  );
}
