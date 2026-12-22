import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/library_import.dart';
import 'package:petal/api/library_import_session.dart';
import 'package:petal/models/imports/library_import_report.dart';
import 'package:petal/models/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/recording_adapter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  BackendApi.dio = Dio();
  var id = 0;
  late RecordingAdapter adapter;
  late String timeoutAt;
  setUp(() {
    timeoutAt = '';
    adapter = RecordingAdapter()
      ..respond = (request) {
        final path = request.uri.path;
        if (path.startsWith('/sync/')) return jsonBody({}, status: 404);
        if (request.method == 'GET') {
          expect(request.receiveTimeout, const Duration(minutes: 1));
        }
        if (timeoutAt.isNotEmpty && path.contains(timeoutAt)) {
          throw DioException(
            requestOptions: request,
            type: DioExceptionType.receiveTimeout,
          );
        }
        return jsonBody({'result': []});
      };
    BackendApi.dio.httpClientAdapter = adapter;
    BackendApi.authState.setLoggedIn({'id': 'reader'});
    BackendApi.authState.setProfile(
      Profile(id: 'test${++id}', userId: 'reader', name: 'Alex', createdAt: ''),
    );
  });

  Future<LibraryImportReport> runImport() => LibraryImport.importFile(
    name: 'watchlist.json',
    bytes: Uint8List.fromList(utf8.encode('[{"tmdb_id":42}]')),
  );
  Iterable<RequestOptions> writes() =>
      adapter.requests.where((r) => r.method == 'PUT');

  Future<LibraryExport> pick() async => (
    name: 'watchlist.json',
    read: () async => Uint8List.fromList(utf8.encode('[{"tmdb_id":42}]')),
  );

  test(
    'ZIP imports ignore Finder metadata and read nested export files',
    () async {
      final archive = Archive()
        ..addFile(ArchiveFile.string('README.txt', 'Export notes'))
        ..addFile(ArchiveFile.string('__MACOSX/._watchlist.json', 'ignored'))
        ..addFile(ArchiveFile.string('archive/._ratings.csv', 'ignored'))
        ..addFile(ArchiveFile.string('archive/user-settings.json', 'ignored'))
        ..addFile(
          ArchiveFile.string('./archive/WATCHLIST.JSON', '[{"tmdb_id":42}]'),
        )
        ..addFile(
          ArchiveFile.string(
            'archive/simkl.json',
            '{"tv":[{"tmdb_id":43,"status":"plantowatch"}]}',
          ),
        );
      final totals = <int?>[];
      final report = await LibraryImport.importFile(
        name: 'export.zip',
        bytes: Uint8List.fromList(ZipEncoder().encode(archive)),
        onProgress: (count, total) => totals.add(total),
      );
      expect(report.watchlisted, 2);
      expect(writes(), hasLength(2));
      expect(writes().last.uri.path, endsWith('/show/43'));
      expect(totals.toSet(), {2});
    },
  );

  test('ZIP without supported files leaves the library untouched', () async {
    final archive = Archive()
      ..addFile(ArchiveFile.string('README.txt', 'Notes'));
    final report = await LibraryImport.importFile(
      name: 'export.zip',
      bytes: Uint8List.fromList(ZipEncoder().encode(archive)),
    );
    expect(report.summary, contains('No supported entries'));
    expect(writes(), isEmpty);
  });

  test(
    'retrying a preflight timeout and then refreshing never repeats a write',
    () async {
      final task = LibraryImportSession();
      addTearDown(task.dispose);
      timeoutAt = '/track/states/';
      await task.start(pick);
      expect(task.canRetry, isTrue);
      expect(task.retryName, 'watchlist.json');
      expect(writes(), isEmpty);
      timeoutAt = '/track/continue/';
      await task.retry();
      expect(task.report?.refreshPending, isTrue);
      expect(task.report?.watchlisted, 1);
      expect(task.retryName, isNull);
      await task.retry();
      await task.refresh();
      expect(task.report?.refreshPending, isTrue);
      timeoutAt = '';
      await task.refresh();
      expect(task.report?.refreshPending, isFalse);
      expect(task.report?.watchlisted, 1);
      expect(writes(), hasLength(1));
    },
  );

  test('switching profiles discards the retry handle and result', () async {
    final task = LibraryImportSession();
    addTearDown(task.dispose);
    timeoutAt = '/track/states/';
    await task.start(pick);
    expect(task.canRetry, isTrue);
    final original = BackendApi.authState.selectedProfile!;
    BackendApi.authState.setProfile(
      Profile(id: 'another', userId: 'reader', name: 'Other', createdAt: ''),
    );
    BackendApi.authState.setProfile(original);
    expect(task.canRetry, isFalse);
    expect(task.status, isNull);
    expect(task.retryName, isNull);
    await task.retry();
    expect(writes(), isEmpty);
  });

  test(
    'switching away and back during preflight still stops all writes',
    () async {
      final original = BackendApi.authState.selectedProfile!;
      final pending = runImport();
      BackendApi.authState.setProfile(
        Profile(id: 'another', userId: 'reader', name: 'Other', createdAt: ''),
      );
      BackendApi.authState.setProfile(original);
      await expectLater(pending, throwsA(isA<ImportProfileChanged>()));
      expect(writes(), isEmpty);
    },
  );

  for (final path in ['/track/states/', '/track/library/']) {
    test('timeout checking $path stops before any writes', () async {
      timeoutAt = path;
      try {
        await runImport();
        fail('Expected a timeout');
      } on DioException catch (error) {
        expect(importErrorMessage(error), contains('Nothing was imported'));
        expect(importErrorMessage(error), isNot(contains('DioException')));
      }
      expect(writes(), isEmpty);
    });
  }

  test(
    'timeout after a write retains the result and never resubmits it',
    () async {
      timeoutAt = '/track/continue/';
      final report = await runImport();
      expect(report.refreshPending, isTrue);
      expect(report.watchlisted, 1);
      expect(report.summary, contains('couldn’t refresh'));
      expect(writes(), hasLength(1));
    },
  );

  test('unconfirmed write is distinct from an unsupported entry', () async {
    timeoutAt = '/movie/42';
    final report = await runImport();
    expect(report.unconfirmed, 1);
    expect(report.skipped, 0);
    expect(report.watchlisted, 0);
    expect(writes(), hasLength(1));
  });

  test('parallel imports cannot submit the same file twice', () async {
    final first = runImport();
    await expectLater(runImport(), throwsA(isA<ImportInProgress>()));
    await first;
    expect(writes(), hasLength(1));
  });
}
