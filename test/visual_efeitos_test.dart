import 'dart:typed_data';

import 'package:carrodasdelicias/services/cart_service.dart';
import 'package:carrodasdelicias/theme/app_theme.dart';
import 'package:carrodasdelicias/widgets/efeitos.dart';
import 'package:carrodasdelicias/widgets/foto_perfil.dart';
import 'package:carrodasdelicias/widgets/limpar_carrinho_modal.dart';
import 'package:carrodasdelicias/widgets/painel_admin.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _pixel = MemoryImage(
  Uint8List.fromList(const [
    71, 73, 70, 56, 57, 97, 1, 0, 1, 0, 128, 0, 0, 0, 0, 0, 255, 255, 255, //
    33, 249, 4, 1, 0, 0, 0, 0, 44, 0, 0, 0, 0, 1, 0, 1, 0, 0, 2, 1, 68, 0, 59,
  ]),
);

Widget _app(Widget filho) => MaterialApp(
  theme: AppTema.claro,
  home: Scaffold(body: Center(child: filho)),
);

void main() {
  group('foto do perfil', () {
    Widget foto({
      ImageProvider? imagem,
      bool escolhida = false,
      VoidCallback? remover,
      List<String>? toques,
    }) => _app(
      FotoPerfil(
        imagem: imagem,
        inicial: 'A',
        escolhida: escolhida,
        aoTrocar: () => toques?.add('trocar'),
        aoConfirmar: () => toques?.add('confirmar'),
        aoCancelar: () => toques?.add('cancelar'),
        aoRemover: remover,
      ),
    );

    testWidgets('sem foto só oferece adicionar', (tester) async {
      await tester.pumpWidget(foto());
      expect(find.byTooltip('Adicionar foto'), findsOneWidget);
      expect(find.byTooltip('Remover foto'), findsNothing);
      expect(find.text('A'), findsOneWidget);
    });

    testWidgets('trocar e remover ficam no círculo da foto', (tester) async {
      final toques = <String>[];
      await tester.pumpWidget(
        foto(
          imagem: _pixel,
          remover: () => toques.add('remover'),
          toques: toques,
        ),
      );
      final circulo = tester.getRect(find.byType(CircleAvatar).first);
      for (final dica in ['Trocar foto', 'Remover foto']) {
        expect(
          circulo.inflate(12).contains(tester.getCenter(find.byTooltip(dica))),
          isTrue,
        );
      }
      await tester.tap(find.byTooltip('Trocar foto'));
      await tester.tap(find.byTooltip('Remover foto'));
      expect(toques, ['trocar', 'remover']);
    });

    testWidgets('foto escolhida pede para confirmar ou cancelar', (
      tester,
    ) async {
      final toques = <String>[];
      await tester.pumpWidget(
        foto(imagem: _pixel, escolhida: true, toques: toques),
      );
      await tester.tap(find.byTooltip('Confirmar foto'));
      await tester.tap(find.byTooltip('Cancelar'));
      expect(toques, ['confirmar', 'cancelar']);
    });
  });

  testWidgets('modal de limpar o carrinho fica todo no centro', (tester) async {
    await tester.pumpWidget(
      _app(LimparCarrinhoModal(aoCancelar: () {}, aoLimpar: () {})),
    );
    await tester.pumpAndSettle();
    final meio = tester.getCenter(find.byType(Dialog)).dx;
    expect(
      tester.getCenter(find.text('Limpar carrinho')).dx,
      moreOrLessEquals(meio, epsilon: 1),
    );
    expect(
      tester.widget<Text>(find.textContaining('Tem certeza')).textAlign,
      TextAlign.center,
    );
    final botoes = tester
        .getRect(find.widgetWithText(OutlinedButton, 'Cancelar'))
        .expandToInclude(
          tester.getRect(
            find.ancestor(
              of: find.text('Limpar'),
              matching: find.bySubtype<ElevatedButton>(),
            ),
          ),
        );
    expect(botoes.center.dx, moreOrLessEquals(meio, epsilon: 1));
  });

  testWidgets('festa do pedido termina sozinha ou com um toque', (
    tester,
  ) async {
    late BuildContext tela;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) {
            tela = context;
            return const SizedBox();
          },
        ),
      ),
    );
    var fim = false;
    PedidoFeito.mostrar(
      tela,
      numero: '12',
      itens: const [ItemAdicionado(categoria: 'Bolos')],
    ).then((_) => fim = true);
    await tester.pump();
    for (var i = 0; i < 26; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Pedido feito!'), findsOneWidget);
    expect(find.text('Pedido 12'), findsOneWidget);
    expect(fim, isFalse);
    await tester.tapAt(const Offset(40, 40));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(fim, isTrue);
    expect(find.byType(PedidoFeito), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('produto voa até o carrinho sem travar a tela', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await CartService().clearCart();
    var toques = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTema.claro,
        builder: (_, filho) => CamadaEfeitos(child: filho!),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: ElevatedButton(
              onPressed: () {
                toques++;
                CartService().addItem({
                  'id': 1,
                  'nome': 'Bolo',
                  'preco': 10.0,
                  'categoria_nome': 'Bolos',
                });
              },
              child: const Text('Carrinho'),
            ),
          ),
          bottomNavigationBar: PuloAoPousar(
            child: Icon(Icons.shopping_cart, key: Efeitos.alvoCarrinho),
          ),
        ),
      ),
    );
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Carrinho'));
      await tester.pump(const Duration(milliseconds: 60));
    }
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(toques, 3);
    expect(CartService().totalItems, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('topo do admin cabe em telas estreitas e com letra grande', (
    tester,
  ) async {
    final online = ValueNotifier(false);
    var alternou = 0, abriu = 0;
    for (final (largura, escala) in [
      (320.0, 1.0),
      (360.0, 1.4),
      (800.0, 1.0),
    ]) {
      tester.view
        ..physicalSize = Size(largura, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTema.claro,
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(largura, 640),
              textScaler: TextScaler.linear(escala),
              disableAnimations: true,
            ),
            child: Scaffold(
              body: Column(
                children: [
                  CabecalhoAdmin(
                    online: online,
                    aoAlternar: () => alternou++,
                    contadores: [
                      for (final nome in ['Produtos', 'Categorias', 'Pedidos'])
                        ContadorAdmin(
                          nome,
                          1250,
                          Icons.category_rounded,
                          () => abriu++,
                        ),
                    ],
                  ),
                  CartaoFaturamento(
                    hoje: 12345.6,
                    total: 987654.32,
                    dias: [
                      for (var d = 1; d <= 7; d++)
                        (DateTime(2026, 12, d), d * 10.0),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull, reason: 'largura $largura');
    }
    expect(find.text('Kombi offline'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.tap(find.text('Categorias'));
    expect((alternou, abriu), (1, 1));

    online.value = true;
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Kombi online'), findsOneWidget);
  });
}
