/// Extracts display labels without leaking provider IDs or structured metadata.
class GeocodingText {
  static String? label(dynamic value) {
    if (value is String) {
      final text = value.trim();
      return text.isEmpty ? null : text;
    }
    if (value is num) return value.toString();
    if (value is Map) {
      for (final key in const ['name_preferred', 'name', 'text']) {
        final text = label(value[key]);
        if (text != null) return text;
      }
    }
    return null;
  }
}
