import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/collection_metadata.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/recording_adapter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final adapter = RecordingAdapter();
  setUpAll(() {
    BackendApi.dio = Dio()..httpClientAdapter = adapter;
  });
  setUp(() {
    TMDB.clearCache();
    adapter.requests.clear();
  });

  test('restores cached posters immediately, refreshes stale rows and persists episode stills', () async {
    final key = '${Api.ServerUrl}:movie:27';
    SharedPreferences.setMockInitialValues({
      'collection_metadata_v1': jsonEncode({
        key: {
          'saved_at': 0,
          'data': {'id': 27, 'poster_path': '/old.jpg'},
        },
        '${Api.ServerUrl}:movie:28': {
          'saved_at': DateTime.now().millisecondsSinceEpoch,
          'data': {'id': 28, 'poster_path': '/fresh.jpg'},
        },
      }),
    });
    await CollectionMetadata.restore();
    await CollectionMetadata.get(28, MediaType.movie);
    expect(adapter.requests, isEmpty);
    final response = Completer<ResponseBody>();
    adapter.respond = (_) => response.future;
    final refresh = CollectionMetadata.get(27, MediaType.movie);
    final second = CollectionMetadata.get(27, MediaType.movie);
    final cached = CollectionMetadata.peek(27, MediaType.movie) as TmdbMovie;
    expect(cached.posterPath, '/old.jpg');
    response.complete(
      jsonBody({
        'id': 27,
        'poster_path': '/new.jpg',
        'credits': {'cast': []},
      }),
    );
    final movie = await refresh as TmdbMovie;
    expect(movie.posterPath, '/new.jpg');
    expect(await second, same(movie));
    expect(adapter.requests.single.queryParameters['url'], '/movie/27');
    adapter.respond = (_) => jsonBody({
      'id': 123,
      'season_number': 2,
      'episode_number': 3,
      'still_path': '/still.jpg',
    });
    final episode = await CollectionMetadata.episode(31, 2, 3);
    expect(CollectionMetadata.peekEpisode(31, 2, 3), same(episode));
    expect(CollectionMetadata.peekEpisode(31, 2, 4), isNull);
    expect(
      adapter.requests.last.queryParameters['url'],
      '/tv/31/season/2/episode/3',
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final prefs = await SharedPreferences.getInstance();
    final saved = jsonDecode(prefs.getString('collection_metadata_v1')!);
    expect(saved[key]['data']['poster_path'], '/new.jpg');
    expect(saved[key]['data'].containsKey('credits'), isFalse);
    expect(
      saved['${Api.ServerUrl}:show:31:episode:2:3']['data']['still_path'],
      '/still.jpg',
    );
  });

  test('logo-only lookups avoid loading full detail pages', () async {
    adapter.respond = (_) => jsonBody({
      'logos': [
        {'file_path': '/logo.png'},
      ],
      'backdrops': [
        {'file_path': '/titled.jpg', 'iso_639_1': 'en'},
      ],
    });
    expect(await TMDB.titleLogo(27, MediaType.movie), endsWith('/logo.png'));
    expect(await TMDB.titledBackdrop(27, MediaType.movie), endsWith('/titled.jpg'));
    expect(
      adapter.requests.single.queryParameters['url'],
      '/movie/27/images?include_image_language=en,null',
    );
  });
}
