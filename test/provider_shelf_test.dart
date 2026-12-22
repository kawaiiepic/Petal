import 'package:dio/dio.dart';
import 'package:flutter/material.dart' show InkWell;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/widgets/catalog/petal_catalog_shelf.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:sizer/sizer.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets(
    'Provider shelf uses compact tiles and opens the selected catalog',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final dio = BackendApi.dio = Dio()
        ..httpClientAdapter = (RecordingAdapter()
          ..respond = (request) {
            final uri = Uri.parse(request.queryParameters['url'] as String);
            expect(uri.path, '/watch/providers/movie');
            expect(uri.queryParameters['watch_region'], 'CA');
            return jsonBody({
              'results': [
                {
                  'provider_id': 8,
                  'provider_name': 'Example Streaming Service',
                },
              ],
            });
          });
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Center(child: ProviderShelf()),
          ),
          GoRoute(
            path: '/petal-catalog',
            builder: (_, _) => const Text('Provider catalog'),
          ),
        ],
      );
      addTearDown(() {
        router.dispose();
        dio.close();
      });
      await tester.pumpWidget(
        Sizer(
          builder: (_, _, _) => ShadcnApp.router(
            routerConfig: router,
            locale: const Locale('en', 'CA'),
            supportedLocales: const [Locale('en', 'CA')],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Providers'), findsOneWidget);
      expect(find.text('E'), findsOneWidget);
      final name = find.text('Example Streaming Service');
      final tile = find.ancestor(of: name, matching: find.byType(InkWell));
      expect(tester.getSize(tile), const Size(152, 66));
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
      expect(tester.getSize(tile), const Size(188, 76));
      await tester.tap(name);
      await tester.pumpAndSettle();
      expect(router.state.uri.toString(), '/petal-catalog?provider=8');
      expect(router.state.extra, 'Example Streaming Service');
      expect(find.text('Provider catalog'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
