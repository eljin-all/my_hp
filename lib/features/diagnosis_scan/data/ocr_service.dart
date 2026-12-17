/// Распознавание текста с изображения на устройстве.
abstract class OcrService {
  Future<String> recognizeImage(String imagePath);
}
