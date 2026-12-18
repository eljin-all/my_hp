import 'package:project_hp/features/catalog/domain/entities/disease.dart';
import 'package:project_hp/features/catalog/domain/services/catalog_gateway.dart';
import 'package:project_hp/features/diagnosis_scan/domain/services/icd_code_parser.dart';

/// Резолв диагнозов из текста по каталогу с учётом пола.
///
/// Для названий без кода использует более строгую проверку, чем обычный
/// fuzzy-поиск: не даёт общим словам вроде «болезнь» привязать запись
/// к случайной болезни из справочника.
class DiagnosisCatalogResolver {
  DiagnosisCatalogResolver(this._catalog);

  final CatalogGateway _catalog;

  static const _stopWords = {
    'без',
    'при',
    'для',
    'или',
    'как',
    'что',
    'это',
    'под',
    'над',
    'из',
    'от',
    'до',
    'на',
    'по',
    'с',
    'у',
    'в',
    'и',
    'а',
    'о',
    'к',
    'не',
    'за',
  };

  Future<Disease?> resolveByCode(String code, String gender) async {
    final cleaned = code.trim();
    if (cleaned.isEmpty) return null;
    if (!IcdCodeParser.isDiseaseClassCode(cleaned)) return null;
    final disease = await _catalog.resolveDisease(
      code: cleaned,
      name: '',
      gender: gender,
    );
    if (disease == null) return null;
    if (!IcdCodeParser.isDiseaseClassCode(disease.id)) return null;
    return disease;
  }

  Future<Disease?> resolveByName(String name, String gender) async {
    final query = normalizeName(name);
    if (query.isEmpty) return null;
    final candidates = await _catalog.retrieve(
      text: name,
      gender: gender,
      diseaseLimit: 28,
    );
    // Если в тексте именно симптом/фактор (например, R51 «Головная боль»),
    // не подменяем его похожей болезнью вроде «Головная боль напряжения».
    final exactNonDisease = candidates.diseases.any(
      (disease) =>
          !IcdCodeParser.isDiseaseClassCode(disease.id) &&
          normalizeName(disease.name) == query,
    );
    if (exactNonDisease) return null;
    final usable = candidates.diseases
        .where(
          (disease) =>
              IcdCodeParser.isDiseaseClassCode(disease.id) &&
              nameMatchesSegment(name, disease.name),
        )
        .toList();
    if (usable.isEmpty) return null;
    usable.sort((a, b) {
      final byPriority = _priority(
        query,
        normalizeName(a.name),
      ).compareTo(_priority(query, normalizeName(b.name)));
      if (byPriority != 0) return byPriority;
      return a.name.length.compareTo(b.name.length);
    });
    return usable.first;
  }

  /// Точное имя или вхождение названия целиком; пословное совпадение — только
  /// при близком числе слов, чтобы длинные описания не цеплялись за общие
  /// термины.
  static bool nameMatchesSegment(String segment, String diseaseName) {
    final query = normalizeName(segment);
    final candidate = normalizeName(diseaseName);
    if (query.isEmpty || candidate.isEmpty) return false;
    if (query == candidate ||
        candidate.contains(query) ||
        query.contains(candidate)) {
      return true;
    }
    final queryTokens = _tokens(query);
    final candidateTokens = _tokens(candidate);
    if (queryTokens.length < 2 || candidateTokens.isEmpty) return false;
    if ((candidateTokens.length - queryTokens.length).abs() > 2) return false;
    var covered = 0;
    for (final token in queryTokens) {
      if (candidateTokens.any(
        (other) =>
            other == token ||
            other.startsWith(token) ||
            token.startsWith(other),
      )) {
        covered++;
      }
    }
    return covered == queryTokens.length && covered >= 2;
  }

  static String normalizeName(String value) {
    return value
        .toLowerCase()
        .replaceAll('ё', 'е')
        .replaceAll(RegExp(r'[^а-яa-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static List<String> _tokens(String normalized) {
    return normalized
        .split(' ')
        .where((token) => token.length > 2 && !_stopWords.contains(token))
        .toList();
  }

  /// Чем меньше число, тем точнее совпадение: точное имя → имя начинается
  /// с запроса → имя содержит запрос → запрос содержит имя.
  static int _priority(String query, String candidate) {
    if (candidate == query) return 0;
    if (candidate.startsWith(query)) return 1;
    if (candidate.contains(query)) return 2;
    if (query.contains(candidate)) return 3;
    return 4;
  }
}
