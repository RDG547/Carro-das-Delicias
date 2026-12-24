import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class ScrollDownIndicator extends StatelessWidget {
  final Animation<double> animation;

  const ScrollDownIndicator({super.key, required this.animation});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, -8 * animation.value),
          child: child,
        );
      },
      child: Center(
        child: Container(
          width: 36,
          height: 36,
          decoration: const BoxDecoration(
            color: AppCores.amarelo,
            shape: BoxShape.circle,
            boxShadow: AppCores.sombra,
          ),
          child: const Icon(
            Icons.keyboard_arrow_down_rounded,
            semanticLabel: 'Role para baixo',
            color: AppCores.cafe,
            size: 26,
          ),
        ),
      ),
    );
  }
}
