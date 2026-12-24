import 'product_image_viewer.dart';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../services/cart_service.dart';
import '../utils/constants.dart';
import '../theme/app_theme.dart';
import 'cartao_produto.dart';
import 'category_icon_widget.dart';
import 'efeitos.dart';

class CartItemCard extends StatelessWidget {
  final CartItem item;
  final CartService cartService;
  final TextEditingController observationController;
  final EdgeInsetsGeometry margin;

  const CartItemCard({
    super.key,
    required this.item,
    required this.cartService,
    required this.observationController,
    this.margin = const EdgeInsets.only(bottom: 16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.cartao,
        borderRadius: BorderRadius.circular(24),
        boxShadow: AppCores.sombra,
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ProductPhotoTap(
                images: item.imagemUrl?.trim().isNotEmpty == true
                    ? [item.imagemUrl!]
                    : const [],
                child: _buildProductImage(),
              ),
              const SizedBox(width: 14),
              Expanded(child: _buildProductInfo()),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _buildQuantityControls(),
              const SizedBox(width: 12),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: PrecoAnimado(
                    item.subtotal,
                    style: AppTexto.titulo(16, cor: AppCores.verde),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildObservationsField(),
        ],
      ),
    );
  }

  Widget _buildProductImage() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        width: 80,
        height: 80,
        child: item.imagemUrl != null && item.imagemUrl!.isNotEmpty
            ? Image.network(
                item.imagemUrl!,
                fit: BoxFit.cover,
                cacheWidth: 276,
                filterQuality: FilterQuality.medium,
                errorBuilder: (context, error, stackTrace) =>
                    _buildProductPlaceholder(),
              )
            : _buildProductPlaceholder(),
      ),
    );
  }

  Widget _buildProductInfo() {
    final opcoes = [
      if (item.tamanhoSelecionado != null)
        Etiqueta(
          'Tamanho: ${_formatOption(item.tamanhoSelecionado!)}',
          fundo: AppCores.cinza,
          cor: AppCores.preto,
        ),
      if (item.saborSelecionado != null)
        Etiqueta.sabor(_formatOption(item.saborSelecionado!)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 2),
        Text(
          item.nome,
          style: AppTexto.corpo(16, peso: FontWeight.w800, altura: 1.2),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (item.categoriaNome != null) ...[
          const SizedBox(height: 2),
          Text(
            item.categoriaNome!,
            style: AppTexto.corpo(12, cor: AppCores.apoio),
          ),
        ],
        for (final opcao in opcoes) ...[const SizedBox(height: 5), opcao],
        const SizedBox(height: 5),
        Text.rich(
          TextSpan(
            text: CurrencyFormatter.format(item.preco),
            style: AppTexto.corpo(
              12,
              cor: AppCores.verde,
              peso: FontWeight.w700,
            ),
            children: [
              TextSpan(
                text: ' cada',
                style: AppTexto.corpo(12, cor: AppCores.apoio),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProductPlaceholder() => ColoredBox(
    color: AppCores.cinza,
    child: Center(
      child: CategoryIconWidget(
        icone: '🍰',
        categoryName: item.categoriaNome,
        size: 44,
      ),
    ),
  );

  Widget _buildQuantityControls() => Semantics(
    label: 'Quantidade: ${item.quantidade}',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildQuantityButton(
          icon: item.quantidade > 1
              ? Icons.remove_rounded
              : Icons.delete_outline_rounded,
          tooltip: item.quantidade > 1
              ? 'Diminuir quantidade'
              : 'Tirar do carrinho',
          cor: item.quantidade > 1 ? AppCores.preto : AppCores.vermelho,
          onPressed: () =>
              cartService.updateQuantity(item.cartKey, item.quantidade - 1),
        ),
        SizedBox(
          width: 42,
          child: Center(
            child: NumeroAnimado(item.quantidade, style: AppTexto.titulo(14)),
          ),
        ),
        _buildQuantityButton(
          icon: Icons.add_rounded,
          tooltip: 'Aumentar quantidade',
          onPressed: () =>
              cartService.updateQuantity(item.cartKey, item.quantidade + 1),
        ),
      ],
    ),
  );

  Widget _buildQuantityButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    Color cor = AppCores.preto,
  }) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: AppCores.fundo,
      foregroundColor: cor,
      side: const BorderSide(color: AppCores.linha, width: 1.2),
      fixedSize: const Size(34, 34),
      minimumSize: const Size(34, 34),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.padded,
    ),
    icon: Icon(icon, size: 18),
  );

  Widget _buildObservationsField() => TextField(
    controller: observationController,
    onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
    decoration: InputDecoration(
      isDense: true,
      hintText: 'Alguma observação? (opcional)',
      hintStyle: AppTexto.corpo(12, cor: AppCores.apoio),
      prefixIcon: const Icon(Icons.edit_note_rounded, size: 22),
      fillColor: AppCores.fundo,
    ),
    style: AppTexto.corpo(14),
    minLines: 1,
    maxLines: 3,
    onChanged: (value) {
      cartService.updateObservations(item.cartKey, value);
    },
  );

  String _formatOption(String optionJson) {
    try {
      final option = json.decode(optionJson);
      if (option is Map<String, dynamic>) {
        return option['nome'] ?? option['name'] ?? optionJson;
      }
      return optionJson;
    } catch (_) {
      return optionJson;
    }
  }
}
