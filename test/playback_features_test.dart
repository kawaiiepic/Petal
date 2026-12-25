import 'dart:io';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/petal_catalog.dart';
import 'package:petal/api/tmdb/tmdb.dart';

import 'support/recording_adapter.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/download_manager.dart';
import 'package:petal/api/episode_sources.dart';
import 'package:petal/api/library_status.dart';
import 'package:petal/api/playback_preferences.dart';
import 'package:petal/api/playback_source.dart';
import 'package:petal/api/show_tracks.dart';
import 'package:petal/api/stream_api.dart';
import 'package:petal/models/addon.dart';
import 'package:petal/models/catalog_item.dart';
import 'package:petal/models/downloads/download_entry.dart';
import 'package:petal/models/downloads/download_status.dart';
import 'package:petal/models/episode.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/stream_item.dart';
import 'package:petal/models/tmdb/tmdb_episode.dart';
import 'package:petal/models/tmdb/tmdb_season.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/pages/player/overlay/chapter_skip.dart';
import 'package:petal/utils/show_watch_plan.dart';
import 'package:petal/utils/title_search.dart';
import 'package:shared_preferences/shared_preferences.dart';

StreamItem source(String name, {String id = 'one', bool external = false}) =>
    StreamItem(
      name: name,
      title: '',
      url: 'https://example.com/file?token=secret',
      external: external,
      addon: Addon(id: id, userId: '', manifestUrl: '', baseUrl: '', forced: 0),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
    'public Home fallback is bounded, omits extra fields, and expires',
    () async {
      final adapter = RecordingAdapter()
        ..respond = (_) => jsonBody({
          'results': [
            for (int i = 0; i < 30; i++)
              {'id': i, 'title': 'Title', 'secret': 'not retained'},
          ],
        });
      BackendApi.dio = Dio()..httpClientAdapter = adapter;
      final prefs = await SharedPreferences.getInstance();
      const feed = CatalogFeed.trendingMovies;
      expect(await PetalCatalog.titles(feed), hasLength(30));
      await Future<void>.delayed(Duration.zero);
      final key = 'home.v1.${feed.id}';
      final snapshot = prefs.getString(key)!;
      expect(snapshot, isNot(contains('secret')));
      TMDB.clearCache();
      adapter.respond = (_) => throw const SocketException('Offline');
      expect(await PetalCatalog.titles(feed), hasLength(24));
      await prefs.setString(
        key,
        jsonEncode({...jsonDecode(snapshot) as Map, 'time': 0}),
      );
      await expectLater(PetalCatalog.titles(feed), throwsA(anything));
    },
  );
  test(
    'profiles rank internal sources without changing provider order on ties',
    () {
      final low = source('480p WEB ⚡'),
          high = source('4K'),
          ext = source('4K WEB ⚡', external: true);
      final choices = [low, high, ext];
      expect(
        StreamApi.autoSelectStream(choices, mode: SourceMode.best),
        same(high),
      );
      expect(
        StreamApi.autoSelectStream(choices, mode: SourceMode.saver),
        same(low),
      );
      expect(StreamApi.autoSelectStream([low, source(low.name)]), same(low));
      expect(choices, [low, high, ext]);
    },
  );
  test('automatic selection rejects other titles, episodes and extras', () {
    final addon = source('').addon;
    StreamItem item(String title, [String name = '1080p']) =>
        StreamItem.fromJson({
          'name': name, 'title': title, 'url': 'https://example.com/$title',
        }, addon);
    const titles = ['Solo Leveling', '俺だけレベルアップな件'];
    const pack = 'Solo Leveling - S01E01-E12 [1080p]';
    final right = item('Solo.Leveling.S01E01.1080p.mkv\n👤 4');
    final other = item(
      'SOLO (2016) STAGIONE 01 [WEBDL-HHWEB]\nSolo S01_EP01.mkv\n👤 2',
      '⚡ 4K Atmos',
    );
    final extra = item(
      '$pack WEB-DL\nSpecials/Solo Leveling Documentary Part 1.mkv\n👤 2',
      '⚡ 4K',
    );
    for (final mode in SourceMode.values) {
      expect(
        StreamApi.autoSelectStream([other, extra, right], mode: mode,
          titles: titles, preferred: EpisodeSources.fingerprint(other)),
        same(right),
      );
    }
    expect(StreamApi.autoSelectStream([other], titles: titles), same(other));
    expect(item('Solo Leveling S01 E03 (1080p)').episode, 3);
    expect(item('$pack\nSolo Leveling S01E05.mkv\n👤 2').episode, 5);
  });
  test(
    'show preferences remember labels, not signed URLs, scoped by profile',
    () async {
      final saved = source('1080p dual-GROUP.mkv', id: 'two');
      await EpisodeSources.remember('a', 8, saved);
      final labels = await EpisodeSources.preferred('a', 8);
      expect(labels, containsAll(['two', 'group:group', 'dual']));
      expect(labels.join(), isNot(contains('secret')));
      expect(await EpisodeSources.preferred('b', 8), isEmpty);
      expect(
        StreamApi.autoSelectStream([source('1080p'), saved], preferred: labels),
        same(saved),
      );
      final tracks = ShowTracks('a', 8)
        ..audio = 'ja'
        ..subtitle = 'pt-BR'
        ..enabled = false;
      await tracks.save();
      final restored = ShowTracks('a', 8);
      await restored.load();
      expect(
        (restored.audio, restored.subtitle, restored.enabled),
        ('ja', 'pt-br', false),
      );
      final other = ShowTracks('b', 8);
      await other.load();
      expect(other.audio, isNull);
    },
  );
  test(
    'autoplay, chapter and selection preferences persist and validate',
    () async {
      await PlaybackPreferences().update(
        autoplaySeconds: 0,
        sourceMode: SourceMode.saver,
        chapterMode: ChapterMode.off,
        preferDownloads: false,
        autoRecover: false,
      );
      final prefs = PlaybackPreferences();
      await prefs.load();
      await prefs.update(autoplaySeconds: -1);
      expect(
        (
          prefs.autoplaySeconds,
          prefs.sourceMode,
          prefs.chapterMode,
          prefs.preferDownloads,
          prefs.autoRecover,
        ),
        (0, SourceMode.saver, ChapterMode.off, false, false),
      );
    },
  );
  test(
    'download first never overrides explicit picks or accepts incomplete files',
    () async {
      final dir = await Directory.systemTemp.createTemp('petal-choice-');
      addTearDown(() async {
        DownloadManager.items.value = [];
        await dir.delete(recursive: true);
      });
      final file = await File('${dir.path}/ep1.mkv').writeAsString('abcd');
      final entry = DownloadEntry(
        id: 'show-8-1-1',
        tmdbId: 8,
        title: 'Show',
        season: 1,
        episode: 1,
        path: file.path,
        status: DownloadStatus.done,
        totalBytes: 4,
      );
      DownloadManager.items.value = [entry];
      final ep = Episode(seasonNumber: 1, episodeNumber: 1);
      expect(
        (await PlaybackSource.resolve(mediaId: 8, episode: ep))!.download,
        same(entry),
      );
      final explicit = source('720p');
      expect(
        await PlaybackSource.resolve(
          mediaId: 8,
          episode: ep,
          selected: explicit,
        ),
        same(explicit),
      );
      expect(await EpisodeSources.local(8, null), isNull);
      entry.totalBytes = 12;
      expect(await EpisodeSources.local(8, ep), isNull);
      entry.totalBytes = 4;
      await file.delete();
      expect(await EpisodeSources.local(8, ep), isNull);
    },
  );
  test(
    'library statuses are reversible, isolated by profile and media type',
    () async {
      await LibraryStatuses.load('a');
      await LibraryStatuses.set('a', 8, MediaType.movie, LibraryStatus.hidden);
      expect(LibraryStatuses.get(8, MediaType.show), isNull);
      await LibraryStatuses.load('b');
      expect(LibraryStatuses.values.value, isEmpty);
      await LibraryStatuses.load('a');
      expect(LibraryStatuses.get(8, MediaType.movie), LibraryStatus.hidden);
      await LibraryStatuses.set('a', 8, MediaType.movie, null);
      expect(LibraryStatuses.values.value, isEmpty);
    },
  );
  test('through uses verified aired episodes, skipping specials, holes and future seasons', () async {
    final show = TmdbShow.fromJson({
      'id': 8,
      'seasons': [
        for (int n = 0; n < 3; n++)
          {'id': n, 'season_number': n, 'episode_count': 5},
      ],
    });
    final plan = await ShowWatchPlan.load(
      show,
      through: (season: 1, episode: 4),
      now: DateTime(2025),
      loadSeason: (n) async {
        expect(n, 1);
        return TmdbSeason(
          id: '1',
          name: 'Season',
          seasonNumber: 1,
          voteAverage: 0,
          episodes: [
            for (final e in [1, 3, 4, 5])
              TmdbEpisode.fromJson({
                'id': e,
                'season_number': 1,
                'episode_number': e,
                'air_date': e == 3 ? null : '2024-01-01',
              }),
          ],
        );
      },
    );
    expect(plan, [(season: 1, episode: 1), (season: 1, episode: 4)]);
  });
  test('skip only exact chapter labels', () {
    expect(skipLabel(' End Credits '), 'credits');
    expect(skipLabel('Opening a door'), isNull);
    expect(skipLabel('Chapter 1'), isNull);
  });
  test('search ranks exact titles, disambiguates remakes and preserves numeric names', () {
    CatalogItem item(int id, String name, int year) => CatalogItem.fromJson({
      'id': '$id',
      'name': name,
      'type': 'movie',
      'year': '$year',
    });
    final rows = [
      item(1, 'Dune: Part Two', 2024),
      item(2, 'Dune', 1984),
      item(3, 'Dune', 2021),
    ];
    expect(TitleSearch('dune').rank(rows).map((e) => e.id), ['2', '3', '1']);
    expect(TitleSearch('Dune (2021)').rank(rows).single.id, '3');
    expect(TitleSearch('Blade Runner 2049').year, isNull);
    expect(TitleSearch('1917').title, '1917');
  });
}
