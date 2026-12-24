import 'dart:convert';

import 'package:carrodasdelicias/services/cart_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CartService().clearCart();
  });

  test('restaura itens salvos localmente no carrinho', () async {
    SharedPreferences.setMockInitialValues({
      'cart_items': json.encode([
        {
          'id': 'produto-1',
          'nome': 'Brigadeiro',
          'preco': 4.5,
          'imagemUrl': null,
          'categoriaId': 'doces',
          'categoriaNome': 'Doces',
          'categoriaIcone': '🍬',
          'quantidade': 2,
          'observacoes': 'Sem granulado',
          'isBuyNow': false,
          'tamanhoSelecionado': null,
          'saborSelecionado': null,
        },
      ]),
    });

    await CartService().loadCart();

    expect(CartService().totalItems, 2);
    expect(CartService().items.single.nome, 'Brigadeiro');
    expect(CartService().items.single.categoriaIcone, '🍬');
    expect(CartService().items.single.observacoes, 'Sem granulado');
    expect(CartService().orderObservation, isNull);
  });

  test('mantém observações do item e do pedido separadas', () async {
    await CartService().addItem({
      'id': 'produto-2',
      'nome': 'Empada',
      'preco': 8.0,
      'categoria_nome': 'Salgado',
      'categoria_icone': 'asset:assets/icons/salgado_category.png',
    }, observacoes: 'Bem assada');

    await CartService().updateOrderObservation('Entregar na portaria');

    final prefs = await SharedPreferences.getInstance();
    expect(CartService().orderObservation, 'Entregar na portaria');
    expect(CartService().items.single.observacoes, 'Bem assada');
    expect(prefs.getString('cart_order_observation'), 'Entregar na portaria');
    expect(
      CartService().items.single.categoriaIcone,
      'asset:assets/icons/salgado_category.png',
    );
  });

  group('carrinho acompanha o cardápio', () {
    Map<String, dynamic> esfiha({double preco = 18, bool ativo = true}) => {
      'id': 7,
      'nome': 'Esfiha',
      'preco': preco,
      'ativo': ativo,
      'tamanhos': [
        {'nome': 'P', 'preco': preco},
        {'nome': 'G', 'preco': preco * 2},
      ],
    };

    test('preço novo entra no item, com o tamanho escolhido', () async {
      await CartService().addItem(
        {...esfiha(), 'preco': 36.0, 'tamanho_selecionado': 'G'},
        quantidade: 2,
        observacoes: 'Bem quente',
      );

      final mudanca = await CartService().acompanhar(
        [esfiha(preco: 20)],
        {'7'},
      );

      final item = CartService().items.single;
      expect(item.preco, 40);
      expect(item.quantidade, 2);
      expect(item.observacoes, 'Bem quente');
      expect(CartService().total, 80);
      expect(mudanca.texto, 'O preço de Esfiha mudou no carrinho.');
    });

    test('produto que saiu de venda sai do carrinho', () async {
      await CartService().addItem({'id': 7, 'nome': 'Esfiha', 'preco': 18.0});
      await CartService().addItem({'id': 8, 'nome': 'Empada', 'preco': 8.0});

      final desligado = await CartService().acompanhar(
        [esfiha(ativo: false)],
        {'7'},
      );
      expect(desligado.retirados, ['Esfiha']);
      // A empada não fez parte da consulta e continua.
      expect(CartService().items.single.nome, 'Empada');

      final apagado = await CartService().acompanhar([], {'8'});
      expect(apagado.retirados, ['Empada']);
      expect(CartService().isEmpty, isTrue);
    });

    test('tamanho que deixou de existir também sai', () async {
      await CartService().addItem({...esfiha(), 'tamanho_selecionado': 'M'});
      final mudanca = await CartService().acompanhar([esfiha()], {'7'});
      expect(mudanca.retirados, ['Esfiha']);
    });

    test('sem mudança, nada é avisado', () async {
      await CartService().addItem({...esfiha(), 'tamanho_selecionado': 'P'});
      var avisos = 0;
      void contar() => avisos++;
      CartService().addListener(contar);
      final mudanca = await CartService().acompanhar([esfiha()], {'7'});
      CartService().removeListener(contar);
      expect(mudanca.texto, isNull);
      expect(avisos, 0);
    });
  });
}
