import '../services/fuzzy_search_service.dart';
import 'geocoding_text.dart';

/// Endereço de um ponto do mapa, com cada parte no seu campo.
///
/// Não existe complemento aqui: nenhum mapa sabe a casa, o bloco ou o
/// apartamento do cliente, e o que eles mandam com esse jeito é o próprio
/// endereço ou o nome de um lugar vizinho.
class EnderecoDoMapa {
  const EnderecoDoMapa({
    this.rua,
    this.numero,
    this.bairro,
    this.cidade,
    this.cep,
  });

  /// Resposta do Mapbox Geocoding v6: um lugar por nível, do mais específico
  /// (número da casa) para o mais amplo (cidade).
  factory EnderecoDoMapa.doMapbox(Map<String, dynamic> resposta) {
    final porTipo = <String, Map<String, dynamic>>{};
    for (final lugar in resposta['features'] as List? ?? const []) {
      final dados = lugar is Map ? lugar['properties'] : null;
      if (dados is! Map<String, dynamic>) continue;
      porTipo.putIfAbsent('${dados['feature_type']}', () => dados);
    }
    if (porTipo.isEmpty) return const EnderecoDoMapa();

    final principal =
        porTipo['address'] ?? porTipo['street'] ?? porTipo.values.first;
    final contexto = principal['context'];
    String? parte(String tipo) =>
        GeocodingText.label(contexto is Map ? contexto[tipo] : null) ??
        GeocodingText.label(porTipo[tipo]);
    final casa = contexto is Map ? contexto['address'] : null;

    return EnderecoDoMapa(
      rua:
          _texto(casa is Map ? casa['street_name'] : null) ??
          GeocodingText.label(contexto is Map ? contexto['street'] : null) ??
          GeocodingText.label(porTipo['street']),
      numero: _numero(casa is Map ? casa['address_number'] : null),
      bairro: parte('neighborhood') ?? parte('locality') ?? parte('district'),
      cidade: parte('place'),
      cep: _cep(parte('postcode')),
    );
  }

  /// Resposta do Nominatim (OpenStreetMap).
  factory EnderecoDoMapa.doNominatim(Map<String, dynamic> resposta) {
    final partes = resposta['address'];
    if (partes is! Map) return const EnderecoDoMapa();
    String? primeiro(List<String> nomes) =>
        nomes.map((nome) => _texto(partes[nome])).nonNulls.firstOrNull;

    return EnderecoDoMapa(
      rua: primeiro(const ['road', 'pedestrian', 'footway']),
      numero: _numero(partes['house_number']),
      bairro: primeiro(const [
        'suburb',
        'neighbourhood',
        'quarter',
        'city_district',
      ]),
      cidade: primeiro(const ['city', 'town', 'municipality', 'village']),
      cep: _cep(partes['postcode']),
    );
  }

  final String? rua;
  final String? numero;
  final String? bairro;
  final String? cidade;
  final String? cep;

  /// Preenche o que falta com outra resposta do mesmo ponto. O número só vem
  /// junto quando as duas falam da mesma rua.
  EnderecoDoMapa completar(EnderecoDoMapa? outro) {
    if (outro == null) return this;
    if (rua == null && outro.rua != null) return outro.completar(this);
    final daRua = mesmaRua(rua, outro.rua);
    // CEP terminado em 000 é o da região, e não o da rua.
    final cepGeral = cep == null || cep!.endsWith('-000');
    return EnderecoDoMapa(
      rua: rua,
      numero: numero ?? (daRua ? outro.numero : null),
      bairro: bairro ?? outro.bairro,
      cidade: cidade ?? outro.cidade,
      cep: cepGeral && (cep == null || daRua) ? outro.cep ?? cep : cep,
    );
  }

  /// Endereço do formulário depois de usar a localização ou o mapa.
  ///
  /// Na mesma rua, o número e o complemento que a pessoa digitou valem mais
  /// que a aproximação do mapa. Em outra rua, os antigos não servem.
  CamposDeEndereco aplicarEm(CamposDeEndereco atual) {
    if (rua == null) return atual;
    final daRua = mesmaRua(rua, atual.rua);
    String campo(String? novo, String antigo) => novo ?? (daRua ? antigo : '');
    return (
      rua: rua!,
      numero: daRua && atual.numero.trim().isNotEmpty
          ? atual.numero.trim()
          : numero ?? '',
      // Versões antigas punham a própria rua no complemento.
      complemento: daRua && !_chave(atual.complemento).startsWith(_chave(rua!))
          ? atual.complemento
          : '',
      bairro: campo(bairro, atual.bairro),
      cidade: campo(cidade, atual.cidade),
      cep: campo(cep, atual.cep),
    );
  }

  static bool mesmaRua(String? a, String? b) {
    if (a == null || b == null) return false;
    final rua = _chave(a);
    return rua.isNotEmpty && rua == _chave(b);
  }

  static const _abreviados = {
    'r': 'rua',
    'av': 'avenida',
    'ave': 'avenida',
    'est': 'estrada',
    'estr': 'estrada',
    'tv': 'travessa',
    'trav': 'travessa',
    'pc': 'praca',
    'pca': 'praca',
    'rod': 'rodovia',
    'al': 'alameda',
  };

  static String _chave(String rua) {
    final palavras = FuzzySearchService.normalize(rua).split(' ');
    palavras[0] = _abreviados[palavras[0]] ?? palavras[0];
    return palavras.join(' ');
  }

  static String? _texto(dynamic valor) {
    final texto = valor?.toString().trim() ?? '';
    return texto.isEmpty ? null : texto;
  }

  static String? _numero(dynamic valor) {
    final texto = _texto(valor);
    return texto != null &&
            RegExp(r'^\d{1,5}\s?[a-zA-Z]?(-\d+)?$').hasMatch(texto)
        ? texto
        : null;
  }

  static String? _cep(dynamic valor) {
    final digitos = '${valor ?? ''}'.replaceAll(RegExp(r'\D'), '');
    return digitos.length == 8
        ? '${digitos.substring(0, 5)}-${digitos.substring(5)}'
        : null;
  }
}

/// Campos do endereço no formulário de entrega.
typedef CamposDeEndereco = ({
  String rua,
  String numero,
  String complemento,
  String bairro,
  String cidade,
  String cep,
});
