import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/pages/petal_catalog_page.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:sizer/sizer.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets('provider grid mixes media types and skips exhausted pages', (
    tester,
  ) async {
    final requested = <Uri>[];
    BackendApi.dio = Dio()
      ..httpClientAdapter = (RecordingAdapter()
        ..respond = (r) {
          final uri = Uri.parse(r.queryParameters['url'] as String);
          requested.add(uri);
          final movie = uri.path == '/discover/movie';
          return jsonBody({
            'total_pages': movie ? 1 : 2,
            'results': [
              {
                'id': 7,
                if (movie) 'title': 'Film' else 'name': 'Series',
                'popularity': movie ? 4 : 8,
              },
            ],
          });
        });
    await tester.pumpWidget(
      glass.LiquidGlassWidgets.wrap(
        theme: glass.GlassThemeData.simple(quality: glass.GlassQuality.minimal),
        child: Sizer(
          builder: (_, _, screen) => TvLayout(
            screenType: screen,
            child: const ShadcnApp(home: PetalCatalogPage(providerId: 8)),
          ),
        ),
      ),
    );
    Future<void> finish() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
    }

    await finish();
    expect(find.textContaining('provider'), findsNothing);
    expect(
      tester
          .widgetList<MediaCard>(find.byType(MediaCard))
          .map((card) => card.label),
      ['Series', 'Film'],
    );
    await tester.tap(find.text('Next'));
    await finish();
    expect(requested.last.path, '/discover/tv');
    expect(requested.length, 3);
    expect(
      requested.every(
        (uri) => uri.queryParameters['with_watch_providers'] == '8',
      ),
      isTrue,
    );
    expect(find.text('Next'), findsNothing);
  });
}
