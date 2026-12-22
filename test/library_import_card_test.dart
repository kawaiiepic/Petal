import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/library_import_session.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/models/imports/import_source.dart';
import 'package:petal/widgets/library_import_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets('file instructions follow the selected import source', (
    tester,
  ) async {
    final task = LibraryImportSession();
    addTearDown(task.dispose);
    await tester.pumpWidget(
      ShadcnApp(
        home: Scaffold(
          child: LibraryImportCard(session: task, showHeading: false),
        ),
      ),
    );
    expect(find.text('Import library'), findsNothing);
    expect(find.textContaining('Trakt, Letterboxd or Simkl'), findsOneWidget);
    for (final option in {
      ImportSource.letterboxd: 'Letterboxd ZIP',
      ImportSource.trakt: 'Trakt ZIP',
      ImportSource.simkl: 'Simkl JSON',
      ImportSource.generic: 'TMDB IDs',
    }.entries) {
      task.selectSource(option.key);
      await tester.pumpAndSettle();
      expect(find.textContaining(option.value), findsOneWidget);
      expect(find.text('Choose export file'), findsOneWidget);
    }
  });

  testWidgets(
    'import status survives leaving the screen and offers a safe retry',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final adapter = RecordingAdapter();
      BackendApi.dio = Dio()..httpClientAdapter = adapter;
      BackendApi.authState.setLoggedIn({'id': 'reader'});
      BackendApi.authState.setProfile(
        Profile(id: 'p1', userId: 'reader', name: 'Alex', createdAt: ''),
      );
      var timeout = true;
      adapter.respond = (request) {
        if (request.uri.path.startsWith('/sync/'))
          return jsonBody({}, status: 404);
        if (timeout && request.uri.path.contains('/track/states/')) {
          throw DioException(
            requestOptions: request,
            type: DioExceptionType.receiveTimeout,
          );
        }
        return jsonBody({'result': []});
      };
      Iterable<RequestOptions> writes() =>
          adapter.requests.where((r) => r.method == 'PUT');
      final session = LibraryImportSession();
      addTearDown(session.dispose);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      Widget screen() => ShadcnApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.8),
          ),
          child: Scaffold(
            child: SingleChildScrollView(
              child: LibraryImportCard(session: session),
            ),
          ),
        ),
      );
      final bytes = Completer<Uint8List>();

      await tester.pumpWidget(screen());
      Future<void> finishImport() async {
        for (var tick = 0; tick < 40 && session.busy; tick++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(session.busy, isFalse, reason: session.status);
        await tester.pumpAndSettle();
      }

      final pending = session.start(
        () async => (name: 'watchlist.json', read: () => bytes.future),
      );
      await tester.pump();
      expect(find.text('Reading export…'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(screen());
      expect(find.text('Reading export…'), findsOneWidget);
      bytes.complete(Uint8List.fromList(utf8.encode('[{"tmdb_id":42}]')));
      await finishImport();
      await pending;
      expect(find.text('Retry import'), findsOneWidget);
      expect(find.text('watchlist.json'), findsOneWidget);
      expect(find.textContaining('DioException'), findsNothing);
      expect(writes(), isEmpty);
      timeout = false;
      await tester.tap(find.text('Retry import'));
      await finishImport();
      expect(writes(), hasLength(1));
      expect(find.text('1 added to your watchlist'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Choose export file'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
