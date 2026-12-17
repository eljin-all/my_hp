import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/features/ai/presentation/ai_providers.dart';
import 'package:project_hp/features/diagnosis_scan/data/ocr_service.dart';
import 'package:project_hp/features/diagnosis_scan/data/tesseract_ocr_service.dart';
import 'package:project_hp/features/diagnosis_scan/domain/services/diagnosis_prompt_builder.dart';
import 'package:project_hp/features/diagnosis_scan/domain/services/diagnosis_response_validator.dart';
import 'package:project_hp/features/diagnosis_scan/domain/use_cases/analyze_diagnosis_text.dart';

final ocrServiceProvider = Provider<OcrService>((ref) {
  return const TesseractOcrService();
});

final diagnosisPromptBuilderProvider = Provider<DiagnosisPromptBuilder>((ref) {
  return DiagnosisPromptBuilder();
});

final diagnosisResponseValidatorProvider =
    Provider<DiagnosisResponseValidator>((ref) {
  return DiagnosisResponseValidator(ref.watch(catalogRetrieverProvider));
});

final analyzeDiagnosisTextProvider = Provider<AnalyzeDiagnosisText>((ref) {
  return AnalyzeDiagnosisText(
    catalog: ref.watch(catalogRetrieverProvider),
    prompts: ref.watch(diagnosisPromptBuilderProvider),
    validator: ref.watch(diagnosisResponseValidatorProvider),
  );
});
