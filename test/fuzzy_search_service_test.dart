import 'package:carrodasdelicias/services/fuzzy_search_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final products = <Map<String, dynamic>>[
    {
      'id': 1,
      'nome': 'Goiabada Cascão',
      'descricao': 'Feita com pedaços de goiaba',
    },
    {'id': 2, 'nome': 'Mel de Abelha', 'descricao': 'Mel puro, sabor natural'},
    {'id': 3, 'nome': 'Bolo de Chocolate', 'categoria_nome': 'Bolos'},
    {'id': 4, 'nome': 'Bolo de Cenoura', 'categoria_nome': 'Bolos'},
    {
      'id': 5,
      'nome': 'Bolo de Cenoura com Chocolate',
      'categoria_nome': 'Bolos',
    },
  ];
  test(
    'busca parcial exige todos os termos e exclui resultados sem relação',
    () {
      expect(
        FuzzySearchService.searchProducts(
          products,
          'bolo de cenou',
        ).map((p) => p['id']),
        [4, 5],
      );
    },
  );
  test('aceita acentos, caixa, espaços e um erro de digitação', () {
    expect(
      FuzzySearchService.searchProducts(
        products,
        '  BÔLO de cenora  ',
      ).map((p) => p['id']),
      [4, 5],
    );
  });
  test('um termo coincidente não basta para uma busca composta', () {
    expect(
      FuzzySearchService.searchProducts(products, 'bolo de morango'),
      isEmpty,
    );
  });
  test('nome exato tem prioridade sobre coincidência na descrição', () {
    final results = FuzzySearchService.searchProducts([
      {
        'id': 1,
        'nome': 'Caixa de Doces',
        'descricao': 'Inclui bolo de cenoura',
      },
      products[3],
    ], 'bolo de cenoura');
    expect(results.first['id'], 4);
  });
  test('termos curtos não aceitam correspondências vagas', () {
    expect(
      FuzzySearchService.searchProducts(products, 'mel').map((p) => p['id']),
      [2],
    );
  });
  test('busca vazia mantém a ordem original', () {
    expect(FuzzySearchService.searchProducts(products, '   '), products);
  });

  group('ordem dos resultados', () {
    List<String> buscar(String texto, List<String> nomes) => [
      for (final produto in FuzzySearchService.searchProducts([
        for (final nome in nomes) {'nome': nome, 'categoria_nome': 'Bolos'},
      ], texto))
        produto['nome'] as String,
    ];
    const bolos = [
      'Bolo de Nozes, Aveia e Banana',
      'Bolo Piscina de Chocolate',
      'Bolo de Maracujá',
      'Bolo de Chocolate c/ Brigadeiro',
      'Bolo Churros',
      'Bolo de Fubá c/ Goiabada',
      'Bolo de Fubá Cremoso',
      'Bolo de Aipim c/Coco',
      'Bolo de Cenoura c/ Chocolate',
    ];

    test('"bolo de" segue de A a Z pela palavra seguinte', () {
      expect(buscar('bolo de ', bolos), [
        'Bolo de Aipim c/Coco',
        'Bolo de Cenoura c/ Chocolate',
        'Bolo de Chocolate c/ Brigadeiro',
        'Bolo de Fubá c/ Goiabada',
        'Bolo de Fubá Cremoso',
        'Bolo de Maracujá',
        'Bolo de Nozes, Aveia e Banana',
        // Não começam com "bolo de".
        'Bolo Churros',
        'Bolo Piscina de Chocolate',
      ]);
    });

    test('a ordem se mantém a cada letra digitada', () {
      for (final texto in ['b', 'bo', 'bolo', 'bolo d', 'bolo de', 'BOLO DE']) {
        final nomes = buscar(texto, bolos);
        expect(
          nomes.indexOf('Bolo de Chocolate c/ Brigadeiro'),
          lessThan(nomes.indexOf('Bolo de Nozes, Aveia e Banana')),
          reason: texto,
        );
      }
      expect(buscar('bolo de c', bolos).take(2), [
        'Bolo de Cenoura c/ Chocolate',
        'Bolo de Chocolate c/ Brigadeiro',
      ]);
    });

    test('nome vem antes de categoria e de descrição', () {
      final nomes = [
        for (final produto in FuzzySearchService.searchProducts([
          {'nome': 'Ambrosia', 'descricao': 'Acompanha pavê'},
          {'nome': 'Banoffee', 'categoria_nome': 'Pavê'},
          {'nome': 'Taça de Pavê'},
          {'nome': 'Pavê de Morango'},
          {'nome': 'Pavê'},
        ], 'pave'))
          produto['nome'],
      ];
      expect(nomes, [
        'Pavê',
        'Pavê de Morango',
        'Taça de Pavê',
        'Banoffee',
        'Ambrosia',
      ]);
    });

    test('acento não joga o nome para o fim', () {
      expect(buscar('bolo', ['Bolo Ótimo', 'Bolo Zebra', 'Bolo Nuvem']), [
        'Bolo Nuvem',
        'Bolo Ótimo',
        'Bolo Zebra',
      ]);
    });
  });
}
