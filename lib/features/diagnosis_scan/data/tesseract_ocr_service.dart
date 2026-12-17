import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tesseract_ocr/ocr_engine_config.dart';
import 'package:tesseract_ocr/tesseract_ocr.dart';

import 'package:project_hp/features/diagnosis_scan/data/ocr_service.dart';

/// Локальное OCR на Tesseract (русская модель в `assets/tessdata`).
/// Изображение не отправляется в сеть и не сохраняется после распознавания.
class TesseractOcrService implements OcrService {
  const TesseractOcrService();

  @override
  Future<String> recognizeImage(String imagePath) async {
    final tempDir = await getTemporaryDirectory();
    final preparedPath = await compute(
      preprocessDiagnosisImageForOcr,
      {'input': imagePath, 'tempDir': tempDir.path},
    );
    try {
      final text = await TesseractOcr.extractText(
        preparedPath,
        config: const OCRConfig(
          language: 'rus+eng',
          engine: OCREngine.tesseract,
          options: {
            TesseractConfig.pageSegMode: PageSegmentationMode.auto,
            TesseractConfig.preserveInterwordSpaces: '1',
          },
        ),
      );
      return text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    } finally {
      try {
        final file = File(preparedPath);
        if (await file.exists()) await file.delete();
      } catch (_) {
        // Временный файл удалим при следующей очистке кэша.
      }
    }
  }
}

/// Готовит фото к Tesseract в отдельном изоляте: разворачивает по EXIF,
/// уменьшает большие снимки, переводит в серый и слегка повышает контраст.
String preprocessDiagnosisImageForOcr(Map<String, String> args) {
  final inputPath = args['input'];
  final tempDir = args['tempDir'];
  if (inputPath == null || tempDir == null) {
    throw ArgumentError('Не переданы пути для обработки изображения');
  }
  final raw = File(inputPath).readAsBytesSync();
  final decoded = img.decodeImage(raw);
  if (decoded == null) {
    throw const FormatException('Не удалось открыть изображение');
  }

  var image = img.bakeOrientation(decoded);
  final maxSide = math.max(image.width, image.height);
  if (maxSide > 2400) {
    final scale = 2400 / maxSide;
    image = img.copyResize(
      image,
      width: math.max(1, (image.width * scale).round()),
      height: math.max(1, (image.height * scale).round()),
      interpolation: img.Interpolation.average,
    );
  } else if (maxSide < 1000 && maxSide > 0) {
    final scale = math.min(1600 / maxSide, 3.0);
    image = img.copyResize(
      image,
      width: math.max(1, (image.width * scale).round()),
      height: math.max(1, (image.height * scale).round()),
      interpolation: img.Interpolation.cubic,
    );
  }

  image = img.grayscale(image);
  image = img.adjustColor(image, contrast: 1.2, brightness: 1.03);

  final outPath = p.join(
    tempDir,
    'my_hp_ocr_${DateTime.now().microsecondsSinceEpoch}.jpg',
  );
  File(outPath).writeAsBytesSync(img.encodeJpg(image, quality: 92));
  return outPath;
}
