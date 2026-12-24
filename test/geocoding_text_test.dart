import 'package:carrodasdelicias/utils/geocoding_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nome do lugar sai limpo, sem IDs nem traduções', () {
    expect(
      GeocodingText.label({
        'mapbox_id': 'id',
        'translations': {
          'pt': {'name': 'Oculto'},
        },
      }),
      isNull,
    );
    expect(GeocodingText.label(['Cidade']), isNull);
    expect(GeocodingText.label({'name': ' ', 'text': ' Bangu '}), 'Bangu');
    expect(GeocodingText.label(66), '66');
    expect(
      GeocodingText.label({
        'name_preferred': 'Nome preferido',
        'name': 'Outro',
      }),
      'Nome preferido',
    );
  });
}
