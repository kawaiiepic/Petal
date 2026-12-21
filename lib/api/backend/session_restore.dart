import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';

Future<PersistCookieJar> openSessionJar(
  Directory cache,
  Directory support,
) async {
  final legacy = Directory('${cache.path}/.cookies');
  final current = Directory('${support.path}/.cookies');
  if (legacy.path != current.path &&
      !await current.exists() &&
      await legacy.exists()) {
    // Move the whole jar so Max-Age still counts from the original login.
    try {
      await legacy.rename(current.path);
    } on FileSystemException {
      // Keep the existing jar usable if migration is temporarily unavailable.
      return PersistCookieJar(storage: FileStorage(legacy.path));
    }
  }
  return PersistCookieJar(storage: FileStorage(current.path));
}

// Only a definitive rejection should route a cold start to Login.
Future<Map<String, dynamic>?> verifiedUser(Dio client, String server) async {
  try {
    final response = await client.get('$server/users/verify');
    final data = response.data;
    if (data is! Map || data['success'] != true || data['user'] is! Map) {
      throw const FormatException('Unexpected verification response');
    }
    return Map<String, dynamic>.from(data['user'] as Map);
  } on DioException catch (error) {
    final status = error.response?.statusCode;
    if (status == 401 || status == 403) return null;
    rethrow;
  }
}
