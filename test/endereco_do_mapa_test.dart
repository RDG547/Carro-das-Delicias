import 'package:carrodasdelicias/utils/endereco_do_mapa.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _lugar(
  String tipo,
  String nome, [
  Map<String, dynamic> contexto = const {},
]) => {
  'properties': <String, dynamic>{
    'mapbox_id': 'id-$tipo',
    'feature_type': tipo,
    'name': nome,
    'context': contexto,
  },
};

const _bairroECidade = {
  'neighborhood': {'mapbox_id': 'n', 'name': 'Vila Aliança'},
  'locality': {'mapbox_id': 'l', 'name': 'Senador Camará'},
  'postcode': {'mapbox_id': 'p', 'name': '21840-000'},
  'place': {'mapbox_id': 'c', 'name': 'Rio de Janeiro', 'wikidata_id': 'Q8678'},
};

final _mapboxComNumero = <String, dynamic>{
  'features': [
    _lugar('address', 'Rua Capitão Borges Couto 66', {
      'address': {
        'name': 'Rua Capitão Borges Couto 66',
        'street_name': 'Rua Capitão Borges Couto',
        'address_number': '66',
      },
      'street': {'name': 'Rua Capitão Borges Couto'},
      ..._bairroECidade,
    }),
    _lugar('postcode', '21840-000'),
    _lugar('place', 'Rio de Janeiro'),
  ],
};

const _vazio = (
  rua: '',
  numero: '',
  complemento: '',
  bairro: '',
  cidade: '',
  cep: '',
);

void main() {
  group('Mapbox', () {
    test('cada parte do endereço vai para o seu campo', () {
      final campos = EnderecoDoMapa.doMapbox(
        _mapboxComNumero,
      ).aplicarEm(_vazio);
      expect(campos, (
        rua: 'Rua Capitão Borges Couto',
        numero: '66',
        complemento: '',
        bairro: 'Vila Aliança',
        cidade: 'Rio de Janeiro',
        cep: '21840-000',
      ));
    });

    test('ponto sem número usa o nome da rua', () {
      final endereco = EnderecoDoMapa.doMapbox({
        'features': [
          _lugar('street', 'Rua Fonseca', _bairroECidade),
          _lugar('postcode', '21810-011'),
        ],
      });
      expect(endereco.rua, 'Rua Fonseca');
      expect(endereco.numero, isNull);
      expect(endereco.bairro, 'Vila Aliança');
    });

    test('CEP e bairro nunca viram rua', () {
      final endereco = EnderecoDoMapa.doMapbox({
        'features': [
          _lugar('postcode', '21840-000', {
            'place': {'name': 'Rio de Janeiro'},
          }),
          _lugar('neighborhood', 'Bangu'),
          _lugar('place', 'Rio de Janeiro'),
        ],
      });
      expect(endereco.rua, isNull);
      expect(endereco.bairro, 'Bangu');
      expect(endereco.cidade, 'Rio de Janeiro');
      expect(endereco.cep, '21840-000');
    });

    test('resposta vazia ou estranha não quebra', () {
      expect(EnderecoDoMapa.doMapbox({}).rua, isNull);
      expect(EnderecoDoMapa.doMapbox({'features': []}).rua, isNull);
      expect(
        EnderecoDoMapa.doMapbox({
          'features': [null, 'x', {}],
        }).rua,
        isNull,
      );
    });
  });

  test('Nominatim: rua, bairro, cidade e CEP; lugar vizinho fica de fora', () {
    final campos = EnderecoDoMapa.doNominatim({
      'address': {
        'amenity': 'Escola Municipal',
        'house_number': '67',
        'road': 'Rua Biriba',
        'quarter': 'Rio da Prata',
        'suburb': 'Bangu',
        'city': 'Rio de Janeiro',
        'postcode': '21825-060',
      },
    }).aplicarEm(_vazio);
    expect(campos, (
      rua: 'Rua Biriba',
      numero: '67',
      complemento: '',
      bairro: 'Bangu',
      cidade: 'Rio de Janeiro',
      cep: '21825-060',
    ));
  });

  group('duas respostas do mesmo ponto', () {
    const reserva = EnderecoDoMapa(
      rua: 'R. Fonseca',
      numero: '20',
      bairro: 'Bangu',
      cep: '21810-011',
    );

    test('mesma rua: aproveita o número e o CEP da rua', () {
      final endereco = const EnderecoDoMapa(
        rua: 'Rua Fonseca',
        cep: '21810-000',
      ).completar(reserva);
      expect(endereco.rua, 'Rua Fonseca');
      expect(endereco.numero, '20');
      expect(endereco.bairro, 'Bangu');
      expect(endereco.cep, '21810-011');
    });

    test('ruas diferentes: não mistura o número nem o CEP', () {
      final endereco = const EnderecoDoMapa(
        rua: 'Rua Biriba',
        cep: '21825-000',
      ).completar(reserva);
      expect(endereco.rua, 'Rua Biriba');
      expect(endereco.numero, isNull);
      expect(endereco.cep, '21825-000');
    });

    test('sem rua no primeiro, a rua vem do segundo', () {
      final endereco = const EnderecoDoMapa(
        cidade: 'Rio de Janeiro',
      ).completar(reserva);
      expect(endereco.rua, 'R. Fonseca');
      expect(endereco.numero, '20');
      expect(endereco.cidade, 'Rio de Janeiro');
    });
  });

  group('formulário já preenchido', () {
    const digitado = (
      rua: 'R. Fonseca',
      numero: '112',
      complemento: 'Casa 2',
      bairro: 'Bangu',
      cidade: 'Rio de Janeiro',
      cep: '21810-011',
    );

    test('mesma rua: mantém o número e o complemento digitados', () {
      final campos = const EnderecoDoMapa(
        rua: 'Rua Fonseca',
        numero: '98',
      ).aplicarEm(digitado);
      expect(campos.numero, '112');
      expect(campos.complemento, 'Casa 2');
      expect(campos.bairro, 'Bangu');
      expect(campos.cep, '21810-011');
    });

    test('outra rua: nada do endereço antigo sobra', () {
      final campos = const EnderecoDoMapa(
        rua: 'Rua Biriba',
        bairro: 'Padre Miguel',
      ).aplicarEm(digitado);
      expect(campos, (
        rua: 'Rua Biriba',
        numero: '',
        complemento: '',
        bairro: 'Padre Miguel',
        cidade: '',
        cep: '',
      ));
    });

    test('sem rua encontrada: o que foi digitado fica', () {
      expect(
        const EnderecoDoMapa(bairro: 'Padre Miguel').aplicarEm(digitado),
        digitado,
      );
    });

    test('rua que a versão antiga deixou no complemento é apagada', () {
      final campos = const EnderecoDoMapa(rua: 'Rua Fonseca').aplicarEm((
        rua: 'Rua Fonseca',
        numero: '112',
        complemento: 'Rua Fonseca 112',
        bairro: 'Bangu',
        cidade: 'Rio de Janeiro',
        cep: '21810-011',
      ));
      expect(campos.numero, '112');
      expect(campos.complemento, '');
    });
  });
}
