final Map<String, String> _lowerCache = {};

/// Нижний регистр с кэшем: в каталоге 15 тысяч болезней,
/// и поиск не должен заново нормализовать все названия на каждый запрос.
String lowerCached(String value) {
  return _lowerCache[value] ??= value.toLowerCase();
}
