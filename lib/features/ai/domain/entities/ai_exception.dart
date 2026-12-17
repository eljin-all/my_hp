enum AiErrorType {
  notConfigured,
  network,
  timeout,
  cancelled,
  unauthorized,
  forbidden,
  rateLimited,
  badResponse,
  badRequest,
  server,
  unknown,
}

class AiException implements Exception {
  final AiErrorType type;
  final String message;
  final int? statusCode;

  const AiException(this.type, this.message, {this.statusCode});

  const AiException.notConfigured(this.message)
      : type = AiErrorType.notConfigured,
        statusCode = null;

  const AiException.cancelled()
      : type = AiErrorType.cancelled,
        message = 'Запрос отменён.',
        statusCode = null;

  bool get isRetryable =>
      type == AiErrorType.network ||
      type == AiErrorType.timeout ||
      type == AiErrorType.server ||
      type == AiErrorType.badResponse;

  @override
  String toString() => message;
}
