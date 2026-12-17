class SafetyService {
  static const _redFlags = [
    'боль в груди',
    'болит грудь',
    'не могу дышать',
    'тяжело дышать',
    'задыхаюсь',
    'потерял сознание',
    'потеряла сознание',
    'сильное кровотечение',
    'кровь не останавливается',
    'инсульт',
    'сердечный приступ',
    'онемела половина',
    'не двигается половина',
    'суицид',
    'не хочу жить',
    'покончить с собой',
  ];

  static bool hasEmergencySigns(String text) {
    final lower = text.toLowerCase().replaceAll('ё', 'е');
    return _redFlags.any(lower.contains);
  }
}
