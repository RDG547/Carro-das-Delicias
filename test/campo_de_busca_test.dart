import 'package:carrodasdelicias/theme/app_theme.dart';
import 'package:carrodasdelicias/widgets/cabecalho_inicio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('teclado não volta para a busca depois de pôr no carrinho', (
    tester,
  ) async {
    final texto = TextEditingController(), foco = FocusNode();
    addTearDown(texto.dispose);
    addTearDown(foco.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTema.claro,
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                CampoDeBusca(texto: texto, foco: foco, aoLimpar: texto.clear),
                TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (context) => AlertDialog(
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Adicionar'),
                        ),
                      ],
                    ),
                  ),
                  child: const Text('Carrinho'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'bolo de');
    await tester.pumpAndSettle();
    expect(foco.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);

    // No Android, "voltar" esconde o teclado e o campo continua ativo.
    tester.testTextInput.hide();
    await tester.tap(find.text('Carrinho'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Adicionar'));
    await tester.pumpAndSettle();

    expect(foco.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(texto.text, 'bolo de');
  });

  testWidgets('limpar a busca mantém o teclado aberto', (tester) async {
    final texto = TextEditingController(), foco = FocusNode();
    addTearDown(texto.dispose);
    addTearDown(foco.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTema.claro,
        home: Scaffold(
          body: CampoDeBusca(texto: texto, foco: foco, aoLimpar: texto.clear),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'bolo');
    await tester.pump();
    await tester.tap(find.byTooltip('Limpar busca'));
    await tester.pump();
    expect(texto.text, isEmpty);
    expect(foco.hasFocus, isTrue);
    expect(find.byTooltip('Limpar busca'), findsNothing);
  });
}
