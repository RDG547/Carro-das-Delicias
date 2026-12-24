import 'package:carrodasdelicias/theme/app_theme.dart';
import 'package:carrodasdelicias/widgets/cabecalho_inicio.dart';
import 'package:carrodasdelicias/widgets/cartao_produto.dart';
import 'package:carrodasdelicias/widgets/etapas_pedido.dart';
import 'package:carrodasdelicias/widgets/topo_entrada.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {double texto = 1}) => MaterialApp(
  theme: AppTema.claro,
  home: MediaQuery.withClampedTextScaling(
    minScaleFactor: texto,
    maxScaleFactor: texto,
    child: Scaffold(body: child),
  ),
);

void main() {
  group('preço do cartão', () {
    test('sem tamanhos usa o preço do produto', () {
      final p = PrecoProduto.de({'preco': 18});
      expect((p.atual, p.anterior, p.varios), (18.0, null, false));
    });

    test('com tamanhos mostra o menor preço válido', () {
      final p = PrecoProduto.de({
        'preco': 10,
        'preco_anterior': 15,
        'tamanhos': [
          {'nome': 'G', 'preco': 20},
          {'nome': 'P', 'preco': 10},
          {'nome': 'Em breve', 'preco': 0},
        ],
      });
      expect((p.atual, p.anterior, p.varios), (10.0, 15.0, true));
      expect(p.desconto, 33);
    });

    test('preço anterior menor ou igual não vira desconto', () {
      expect(
        PrecoProduto.de({'preco': 20, 'preco_anterior': 20}).desconto,
        isNull,
      );
      expect(
        PrecoProduto.de({'preco': 20, 'preco_anterior': 18}).anterior,
        isNull,
      );
    });
  });

  for (final texto in [1.0, 1.6]) {
    testWidgets('cartão da grade cabe em 360px com texto em $texto', (
      tester,
    ) async {
      var abriu = 0, comprou = 0, favoritou = 0;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => SizedBox(
              width: 158,
              height: CartaoProduto.alturaGrade(context, 158),
              child: CartaoProduto(
                produto: const {
                  'nome': 'Bolo de Chocolate c/ Coco (Meio a Meio)',
                  'preco': 115.5,
                  'preco_anterior': 220,
                  'categoria_nome': 'Bolos',
                  'sabores': [
                    {'nome': 'Coco'},
                    {'nome': 'Chocolate'},
                  ],
                },
                aoAbrir: () => abriu++,
                aoComprar: () => comprou++,
                aoFavoritar: () => favoritou++,
              ),
            ),
          ),
          texto: texto,
        ),
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Comprar'));
      await tester.tap(find.byType(BotaoFavorito));
      await tester.tap(find.textContaining('Bolo de Chocolate'));
      expect((abriu, comprou, favoritou), (1, 1, 1));
    });
  }

  for (final texto in [1.0, 1.3, 2.0]) {
    testWidgets('topo da vitrine cabe em 320px com texto em $texto', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var rastreou = 0;
      await tester.pumpWidget(
        _app(
          CustomScrollView(
            slivers: [
              SliverPersistentHeader(
                pinned: true,
                delegate: CabecalhoInicio(
                  topo: 24,
                  escala: texto,
                  saudacao: 'Boa tarde, Maria Guilhermina!',
                  menu: const SizedBox(width: 48),
                  busca: const TextField(),
                  aoRastrear: () => rastreou++,
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 1200)),
            ],
          ),
          texto: texto,
        ),
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Rastrear Kombi'));
      expect(rastreou, 1);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('etapas do pedido e topo de entrada cabem em 320px', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _app(
        SingleChildScrollView(
          child: Column(
            children: [
              TopoEntrada(
                titulo: 'Criar conta',
                apoio: 'Preencha seus dados para continuar',
                compacto: false,
                aoVoltar: () {},
              ),
              const EtapasPedido(etapa: 2),
            ],
          ),
        ),
        texto: 1.6,
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Em preparo'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
