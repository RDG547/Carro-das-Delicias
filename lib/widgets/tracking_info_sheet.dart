import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Cartão sobre o mapa: mostra o resumo e abre os detalhes com um toque ou
/// arrastando para baixo.
class TrackingInfoSheet extends StatefulWidget {
  const TrackingInfoSheet({
    super.key,
    required this.expanded,
    required this.maxHeight,
    required this.onChanged,
    required this.resumo,
    required this.child,
  });

  final bool expanded;

  /// Altura máxima dos detalhes; o que passar disso rola.
  final double maxHeight;
  final ValueChanged<bool> onChanged;
  final Widget resumo;
  final Widget child;

  @override
  State<TrackingInfoSheet> createState() => _TrackingInfoSheetState();
}

class _TrackingInfoSheetState extends State<TrackingInfoSheet> {
  static const _tempo = Duration(milliseconds: 300);
  double _distance = 0;

  void _soltar(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity > 150 || _distance > 18) widget.onChanged(true);
    if (velocity < -150 || _distance < -18) widget.onChanged(false);
  }

  Widget _alca(Widget child) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => widget.onChanged(!widget.expanded),
    onVerticalDragStart: (_) => _distance = 0,
    onVerticalDragUpdate: (details) => _distance += details.delta.dy,
    onVerticalDragEnd: _soltar,
    child: child,
  );

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    elevation: 8,
    shadowColor: Colors.black38,
    borderRadius: BorderRadius.circular(24),
    clipBehavior: Clip.antiAlias,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: widget.expanded
              ? 'Recolher informações'
              : 'Expandir informações',
          child: _alca(
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 13, 12, 5),
              child: Row(
                children: [
                  Expanded(child: widget.resumo),
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: widget.expanded ? .5 : 0,
                    duration: _tempo,
                    curve: Curves.easeOutBack,
                    child: const Icon(Icons.expand_more_rounded, size: 28),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: _tempo,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: widget.expanded
              ? ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: widget.maxHeight),
                  child: SingleChildScrollView(child: widget.child),
                )
              : const SizedBox(width: double.infinity),
        ),
        _alca(
          SizedBox(
            width: double.infinity,
            height: 18,
            child: Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppCores.linha,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
