import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_theme.dart';
import 'cart_service.dart';
import 'catalog_sync_service.dart';

/// Mantém o carrinho igual ao cardápio: preço, nome e foto mudam na hora, e o
/// produto que saiu de venda sai do carrinho com um aviso.
class CarrinhoAoVivo {
  CarrinhoAoVivo._();

  static final instance = CarrinhoAoVivo._();

  /// Usada pelo aplicativo para avisar em qualquer tela.
  static final avisos = GlobalKey<ScaffoldMessengerState>();

  Timer? _espera;
  bool _iniciado = false;
  bool _buscando = false;

  void iniciar() {
    if (_iniciado) return;
    _iniciado = true;
    CatalogSyncService.instance.addListener(_agendar);
    _agendar();
  }

  void _agendar() {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 300), _conferir);
  }

  Future<void> _conferir() async {
    final carrinho = CartService();
    if (carrinho.isEmpty) return;
    if (_buscando) return _agendar();
    _buscando = true;
    try {
      final codigos = {for (final item in carrinho.items) item.id};
      final produtos = await Supabase.instance.client
          .from('produtos')
          .select(
            'id, nome, preco, ativo, imagem_url, imagens, tamanhos, sabores',
          )
          .inFilter('id', codigos.toList());
      // Só confere o que foi consultado: outro produto pode ter entrado no
      // carrinho durante a busca.
      _avisar(await carrinho.acompanhar(produtos, codigos));
    } catch (erro) {
      debugPrint('Carrinho não conferido com o cardápio: $erro');
    } finally {
      _buscando = false;
    }
  }

  void _avisar(MudancaNoCarrinho mudanca) {
    final texto = mudanca.texto;
    if (texto == null) return;
    avisos.currentState?.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              mudanca.retirados.isEmpty
                  ? Icons.sell_rounded
                  : Icons.remove_shopping_cart_rounded,
              color: Colors.white,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(texto)),
          ],
        ),
        backgroundColor: AppCores.preto,
        // Acima da barra de baixo, que continua à mão.
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 92),
        duration: const Duration(seconds: 5),
      ),
    );
  }
}
