import 'package:dio/dio.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';

class OnlineSubtitle {
  const OnlineSubtitle(this.fileId, this.language, this.release, this.hearingImpaired);
  final int fileId;
  final String language;
  final String release;
  final bool hearingImpaired;

  factory OnlineSubtitle.fromJson(Map<String, dynamic> json) => OnlineSubtitle(
    json['fileId'] as int, json['language'] as String,
    json['release'] as String, json['hearingImpaired'] == true,
  );
}

class OpenSubtitlesApi {
  static Future<List<OnlineSubtitle>> search({
    required int mediaId, int? season, int? episode, String? language,
  }) async {
    final response = await BackendApi.dio.get(
      '${Api.ServerUrl}/subtitles/search',
      queryParameters: {
        'tmdbId': mediaId,
        if (season != null) 'season': season,
        if (episode != null) 'episode': episode,
        if (language != null && RegExp(r'^[a-z]{2,3}(-[a-z]{2,4})?$', caseSensitive: false).hasMatch(language))
          'language': language,
      },
    );
    return (response.data['results'] as List)
        .map((item) => OnlineSubtitle.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  static Future<String> download(OnlineSubtitle subtitle) async {
    final response = await BackendApi.dio.post(
      '${Api.ServerUrl}/subtitles/download', data: {'fileId': subtitle.fileId},
    );
    final url = Uri.parse(response.data['link'] as String);
    if (url.scheme != 'https') throw const FormatException('Invalid subtitle URL');
    // Do not forward Petal's session cookies to the subtitle CDN.
    final client = Dio(BaseOptions(connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20), responseType: ResponseType.plain));
    try {
      final file = await client.get<String>(url.toString());
      final data = file.data;
      if (data == null || data.isEmpty || data.length > 2 * 1024 * 1024 ||
          !data.contains('-->')) throw const FormatException('Invalid subtitle file');
      return data;
    } finally {
      client.close();
    }
  }

  static String errorMessage(Object error) {
    if (error is DioException) {
      switch (error.response?.statusCode) {
        case 429: return 'OpenSubtitles limit reached. Try again later.';
        case 503: return 'OpenSubtitles is not configured yet.';
      }
    }
    return 'Could not load subtitles. Please try again.';
  }
}
