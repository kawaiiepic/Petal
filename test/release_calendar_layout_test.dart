import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/upcoming_releases.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/upcoming_item.dart';
import 'package:petal/widgets/home/release_tile.dart';
import 'package:petal/widgets/library/library_panel.dart';
import 'package:petal/widgets/release_calendar.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

void main() {
  test('release window uses calendar days across month and year changes', () {
    expect(
      UpcomingReleases.lastDay(DateTime(2026, 12, 21, 21)),
      DateTime(2027, 2, 4),
    );
    expect(
      UpcomingReleases.lastDay(DateTime(2024, 2, 1)),
      DateTime(2024, 3, 17),
    );
  });

  testWidgets(
    'jump to the next release and swipe within the available months at large text',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 850);
      addTearDown(tester.view.reset);
      addTearDown(() => UpcomingReleases.items.value = const []);
      final now = DateTime.now();
      final nextMonth = DateTime(now.year, now.month + 1);
      await tester.pumpWidget(
        const ShadcnApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(320, 850),
              textScaler: TextScaler.linear(1.8),
            ),
            child: Scaffold(
              child: SingleChildScrollView(child: ReleaseCalendar()),
            ),
          ),
        ),
      );
      UpcomingReleases.items.value = [
        for (final n in [2, 1])
          UpcomingItem(
            tmdbId: n,
            showName: 'A very long title with multiple words',
            episodeName: '',
            season: 12,
            episode: n,
            airDate: DateTime(nextMonth.year, nextMonth.month, n),
          ),
      ];
      await tester.pumpAndSettle();
      final panel = find.byType(LibraryPanel).first;
      await tester.ensureVisible(find.textContaining('Next release'));
      await tester.pumpAndSettle();
      final originalY = tester.getTopLeft(panel).dy;
      expect(find.text('No releases today.'), findsOneWidget);
      await tester.tap(find.textContaining('Next release'));
      await tester.pumpAndSettle();
      expect(find.text('S12 · E1'), findsOneWidget);
      expect(tester.getTopLeft(panel).dy, originalY);
      final title = tester.renderObject<RenderParagraph>(
        find.text('A very long title with multiple words'),
      );
      expect(title.didExceedMaxLines, isFalse);
      await tester.fling(panel, const Offset(180, 0), 800);
      await tester.pumpAndSettle();
      expect(find.text('No releases today.'), findsOneWidget);
      await tester.fling(panel, const Offset(180, 0), 800);
      await tester.pumpAndSettle();
      expect(find.text('No releases today.'), findsOneWidget);
      await tester.fling(panel, const Offset(-180, 0), 800);
      await tester.pumpAndSettle();
      expect(find.text('S12 · E1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('release calendar stacks on mobile and opens the selected day', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(() => UpcomingReleases.items.value = const []);
    final now = DateTime.now();
    final release = DateTime(now.year, now.month, now.day == 1 ? 2 : 1);

    await tester.pumpWidget(
      const ShadcnApp(
        home: Scaffold(child: SingleChildScrollView(child: ReleaseCalendar())),
      ),
    );
    UpcomingReleases.items.value = [
      UpcomingItem(
        type: MediaType.movie,
        tmdbId: 42,
        showName: 'Premiere',
        episodeName: '',
        season: 0,
        episode: 0,
        airDate: release,
      ),
    ];
    await tester.pump();
    final panels = find.byType(LibraryPanel);
    expect(panels, findsOneWidget);
    await tester.tap(
      find.bySemanticsLabel(RegExp(r'^[A-Za-z]+ \d+, 1 release$')),
    );
    await tester.pump();
    expect(find.byType(ReleaseTile), findsOneWidget);
    expect(find.text('Movie premiere'), findsOneWidget);

    expect(
      tester.getTopLeft(panels.last).dy,
      greaterThan(tester.getBottomLeft(panels.first).dy),
    );
    tester.view.physicalSize = const Size(1024, 740);
    await tester.pump();
    expect(
      tester.getTopLeft(panels.last).dy,
      tester.getTopLeft(panels.first).dy,
    );
    expect(
      tester.getTopLeft(panels.last).dx,
      greaterThan(tester.getTopRight(panels.first).dx),
    );
    await tester.tap(find.text('Today'));
    await tester.pump();
    expect(find.byType(ReleaseTile), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
