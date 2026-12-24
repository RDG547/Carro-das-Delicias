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

  const bolo = {
    'nome': 'Bolo de Chocolate c/ Coco (Meio a Meio)',
    'descricao': 'Bolo meio a meio de chocolate e coco, para quem não escolhe.',
    'preco': 115.5,
    'preco_anterior': 220,
    'categoria_nome': 'Bolos',
    'mais_vendido': true,
    'novidade': true,
    'sabores': [
      {'nome': 'Coco'},
      {'nome': 'Chocolate'},
    ],
  };

  test('cada etiqueta tem cor e ícone próprios', () {
    expect(TipoEtiqueta.de(bolo), [
      TipoEtiqueta.desconto,
      TipoEtiqueta.maisVendido,
      TipoEtiqueta.novo,
    ]);
    expect(TipoEtiqueta.de({'preco': 18, 'ativo': false}), [
      TipoEtiqueta.indisponivel,
    ]);
    const tipos = TipoEtiqueta.values;
    expect(tipos.map((t) => t.cor).toSet(), hasLength(tipos.length));
    expect(tipos.map((t) => t.icone).toSet(), hasLength(tipos.length));
  });

  for (final formato in FormatoCartao.values) {
    for (final texto in [1.0, 1.6]) {
      testWidgets('cartão ${formato.name} cabe em 320px com texto em $texto', (
        tester,
      ) async {
        var abriu = 0, comprou = 0, carrinho = 0, favoritou = 0;
        final destaque = formato == FormatoCartao.destaque;
        await tester.pumpWidget(
          _app(
            Builder(
              builder: (context) => Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: destaque ? 210 : 288,
                  height: destaque
                      ? CartaoProduto.alturaDestaque(context)
                      : null,
                  child: CartaoProduto(
                    produto: bolo,
                    formato: formato,
                    aoAbrir: () => abriu++,
                    aoComprar: () => comprou++,
                    aoCarrinho: () => carrinho++,
                    aoFavoritar: () => favoritou++,
                  ),
                ),
              ),
            ),
            texto: texto,
          ),
        );
        expect(tester.takeException(), isNull);
        for (final rotulo in ['47% OFF', 'Mais vendido', 'Novo']) {
          expect(find.text(rotulo), findsOneWidget);
        }
        expect(find.textContaining('Bolo meio a meio'), findsOneWidget);
        expect(find.byIcon(Icons.shopping_bag), findsOneWidget);
        await tester.tap(find.text('Comprar'));
        await tester.tap(find.byIcon(Icons.add_shopping_cart_rounded));
        await tester.tap(find.byType(BotaoFavorito));
        await tester.tap(find.textContaining('Bolo de Chocolate'));
        expect((abriu, comprou, carrinho, favoritou), (1, 1, 1, 1));
      });
    }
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
                  aoRastrear: () => rastreou++,
                ),
              ),
              const SliverPersistentHeader(
                pinned: true,
                delegate: BuscaFixa(busca: TextField()),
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
