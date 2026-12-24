/// Busca por palavras, prefixos e pequenos erros, exigindo todos os termos.
class FuzzySearchService {
  static const _prefixo = 0.94;
  static const _stopWords = {
    'de',
    'da',
    'do',
    'das',
    'dos',
    'e',
    'com',
    'para',
  };
  static String removeAccents(String text) {
    const groups = {
      'a': 'àáâãäå',
      'e': 'èéêë',
      'i': 'ìíîï',
      'o': 'òóôõöø',
      'u': 'ùúûü',
      'c': 'ç',
      'n': 'ñ',
      'y': 'ÿ',
    };
    var result = text;
    for (final entry in groups.entries) {
      for (final char in entry.value.split('')) {
        result = result
            .replaceAll(char, entry.key)
            .replaceAll(char.toUpperCase(), entry.key.toUpperCase());
      }
    }
    return result;
  }

  static String normalize(String text) => removeAccents(
    text.toLowerCase(),
  ).replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  static List<String> _words(String value) => normalize(
    value,
  ).split(RegExp(r'\s+')).where((word) => word.isNotEmpty).toList();
  static List<String> _terms(String query) {
    final words = _words(query);
    final significant = words
        .where((word) => !_stopWords.contains(word))
        .toList();
    return significant.isEmpty ? words : significant;
  }

  static int levenshteinDistance(String a, String b) {
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    var previous = List<int>.generate(b.length + 1, (i) => i);
    var current = List<int>.filled(b.length + 1, 0);
    for (var i = 1; i <= a.length; i++) {
      current[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final insertion = current[j - 1] + 1;
        final deletion = previous[j] + 1;
        final substitution = previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
        final minimum = insertion < deletion ? insertion : deletion;
        current[j] = minimum < substitution ? minimum : substitution;
      }
      final swap = previous;
      previous = current;
      current = swap;
    }
    return previous[b.length];
  }

  static double _wordScore(String term, String word) {
    if (word == term) return 1;
    if (word.startsWith(term)) return _prefixo;
    if (term.length < 4 || word.length < 4) return 0;
    final maxDistance = term.length >= 7 ? 2 : 1;
    if ((word.length - term.length).abs() > maxDistance) return 0;
    final distance = levenshteinDistance(term, word);
    return distance <= maxDistance ? 0.80 - distance * 0.08 : 0;
  }

  static double _bestWordScore(String term, List<String> words) {
    var best = 0.0;
    for (final word in words) {
      final score = _wordScore(term, word);
      if (score > best) best = score;
      if (best == 1) break;
    }
    return best;
  }

  /// Ordem alfabética sem diferenciar maiúsculas nem acentos.
  static int compararNomes(dynamic a, dynamic b) =>
      normalize('${a ?? ''}').compareTo(normalize('${b ?? ''}'));

  /// O quanto o produto combina com a busca: 5 é o nome exato e 0 é só a
  /// descrição. Nulo quando algum termo não aparece.
  static int? _faixa(
    List<String> termos,
    String busca,
    String nome,
    String categoria,
    String descricao,
  ) {
    final nomeLimpo = normalize(nome);
    if (nomeLimpo == busca) return 5;
    if (nomeLimpo.startsWith(busca)) return 4;

    final doNome = _words(nome);
    final daCategoria = _words(categoria), daDescricao = _words(descricao);
    var faixa = 3;
    for (final termo in termos) {
      final nota = _bestWordScore(termo, doNome);
      final doTermo = nota >= _prefixo
          ? 3
          : nota > 0
          ? 2
          : _bestWordScore(termo, daCategoria) > 0
          ? 1
          : _bestWordScore(termo, daDescricao) > 0
          ? 0
          : null;
      if (doTermo == null) return null;
      if (doTermo < faixa) faixa = doTermo;
    }
    return faixa;
  }

  /// Produtos que combinam com a busca. Os que combinam igualmente seguem a
  /// ordem alfabética: em "bolo de", Chocolate vem antes de Nozes.
  static List<Map<String, dynamic>> searchProducts(
    List<Map<String, dynamic>> products,
    String query,
  ) {
    final busca = normalize(query);
    if (busca.isEmpty) return List.of(products);
    final termos = _terms(query);

    final achados = <({Map<String, dynamic> produto, int faixa, String nome})>[
      for (final produto in products)
        if (_faixa(
              termos,
              busca,
              produto['nome']?.toString() ?? '',
              produto['categoria_nome']?.toString() ??
                  (produto['categorias'] is Map
                      ? '${produto['categorias']['nome'] ?? ''}'
                      : ''),
              produto['descricao']?.toString() ?? '',
            )
            case final faixa?)
          (
            produto: produto,
            faixa: faixa,
            nome: normalize(produto['nome']?.toString() ?? ''),
          ),
    ];
    achados.sort((a, b) {
      final faixa = b.faixa.compareTo(a.faixa);
      return faixa != 0 ? faixa : a.nome.compareTo(b.nome);
    });
    return [for (final achado in achados) achado.produto];
  }
}
