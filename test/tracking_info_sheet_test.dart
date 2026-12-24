import 'package:carrodasdelicias/widgets/tracking_info_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('cartão do mapa abre e fecha arrastando ou tocando', (
    tester,
  ) async {
    var expanded = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Align(
              alignment: Alignment.topCenter,
              child: TrackingInfoSheet(
                expanded: expanded,
                maxHeight: 200,
                onChanged: (value) => setState(() => expanded = value),
                resumo: const Text('Kombi na rua'),
                child: const Text('Rua das Flores'),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Rua das Flores'), findsNothing);

    await tester.drag(find.text('Kombi na rua'), const Offset(0, 80));
    await tester.pumpAndSettle();
    expect(expanded, isTrue);
    expect(
      tester.getCenter(find.text('Rua das Flores')).dy,
      greaterThan(tester.getCenter(find.text('Kombi na rua')).dy),
    );

    await tester.drag(find.text('Kombi na rua'), const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(expanded, isFalse);

    await tester.tap(find.text('Kombi na rua'));
    await tester.pumpAndSettle();
    expect(find.text('Rua das Flores'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
