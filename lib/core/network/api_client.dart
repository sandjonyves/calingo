import 'package:dio/dio.dart';

import '../error/failures.dart';

/// Fournit le jeton d'accès courant (Supabase), ou `null` si déconnecté.
typedef TokenProvider = Future<String?> Function();

/// Client HTTP du backend FastAPI.
///
/// Ajoute le jeton `Authorization: Bearer …` à chaque requête et convertit
/// toutes les erreurs en [Failure] (corps d'erreur `{code, message}` du
/// contrat d'API).
class ApiClient {
  ApiClient({required String baseUrl, required TokenProvider token, Dio? dio})
    : dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 60),
              sendTimeout: const Duration(seconds: 60),
            ),
          ) {
    this.dio.options.baseUrl = baseUrl;
    this.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final value = await token();
          if (value != null) {
            options.headers['Authorization'] = 'Bearer $value';
          }
          handler.next(options);
        },
      ),
    );
  }

  final Dio dio;

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
  }) => _send(() => dio.get<Object?>(path, queryParameters: query));

  Future<List<dynamic>> getList(String path, {Map<String, dynamic>? query}) =>
      _call(() => dio.get<Object?>(path, queryParameters: query), (data) {
        if (data is List) return data;
        throw const FormatException('Liste attendue');
      });

  Future<Map<String, dynamic>> post(String path, {Object? body}) =>
      _send(() => dio.post<Object?>(path, data: body));

  Future<Map<String, dynamic>> patch(String path, {Object? body}) =>
      _send(() => dio.patch<Object?>(path, data: body));

  Future<Map<String, dynamic>> _send(
    Future<Response<Object?>> Function() request,
  ) => _call(request, (data) {
    if (data is Map<String, dynamic>) return data;
    if (data == null || data == '') return <String, dynamic>{};
    throw const FormatException('Objet JSON attendu');
  });

  Future<T> _call<T>(
    Future<Response<Object?>> Function() request,
    T Function(Object? data) parse,
  ) async {
    try {
      final response = await request();
      return parse(response.data);
    } on DioException catch (e) {
      throw failureFromDio(e);
    } on FormatException {
      throw const UnknownFailure('Réponse du serveur inattendue.');
    } on TypeError {
      throw const UnknownFailure('Réponse du serveur inattendue.');
    }
  }
}

/// Convertit une erreur réseau ou HTTP en [Failure] présentable.
Failure failureFromDio(DioException e) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.connectionError:
      return const NetworkFailure();
    case DioExceptionType.cancel:
      return const UnknownFailure('Requête annulée.');
    case DioExceptionType.badCertificate:
      return const NetworkFailure('Connexion non sécurisée refusée.');
    default:
      break;
  }
  final status = e.response?.statusCode;
  final body = e.response?.data;
  String? code;
  String? message;
  if (body is Map) {
    code = body['code'] as String?;
    message = body['message'] as String?;
    // Format d'erreur par défaut de FastAPI : {"detail": "..."}.
    if (message == null && body['detail'] is String) {
      message = body['detail'] as String;
    }
  }
  if (status == null) return const NetworkFailure();
  if (status == 401) {
    return AuthFailure(
      message ?? 'Session expirée. Reconnectez-vous.',
      code: code ?? 'UNAUTHENTICATED',
    );
  }
  if (status >= 500) {
    return ProcessingFailure(
      message ?? 'Le serveur rencontre un problème. Réessayez plus tard.',
      code: code ?? 'SERVER_ERROR',
    );
  }
  return BusinessRuleFailure(
    message ?? 'Action impossible (erreur $status).',
    code: code ?? 'HTTP_$status',
  );
}
