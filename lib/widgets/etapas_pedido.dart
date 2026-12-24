import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Caminho do pedido em quatro etapas. [etapa] é quantas já passaram.
class EtapasPedido extends StatelessWidget {
  const EtapasPedido({super.key, required this.etapa});

  final int etapa;

  /// Etapa da situação do pedido; nula quando ela não faz parte do caminho.
  static int? da(String situacao) => switch (situacao.toLowerCase()) {
    'pendente' => 0,
    'pago' || 'confirmado' => 1,
    'em preparo' => 2,
    'saiu para entrega' => 3,
    'entregue' => 4,
    _ => null,
  };

  static const nomes = ['Confirmado', 'Em preparo', 'A caminho', 'Entregue'];

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.05,
    child: Semantics(
      label: 'Etapa $etapa de ${nomes.length}',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, nome) in nomes.indexed) ...[
            if (i > 0) const SizedBox(width: 5),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 350),
                    height: 7,
                    decoration: BoxDecoration(
                      color: i < etapa ? AppCores.preto : Colors.grey[200],
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      nome,
                      style: AppTexto.corpo(
                        11,
                        cor: i < etapa ? AppCores.preto : AppCores.apoio,
                        peso: i == etapa - 1
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
