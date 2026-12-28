import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/catalog_item.dart';
import 'package:petal/widgets/home/featured_title.dart';
import 'package:petal/widgets/home/ios_featured_hero.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets(
    'large type leaves Home, featured title and controls separate on a small phone',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      BackendApi.dio = Dio()..httpClientAdapter = RecordingAdapter();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.reset);
      final items = [
        for (int i = 0; i < 8; i++)
          CatalogItem.fromJson({
            'id': '${i + 101}',
            'name': 'The Disappearance of Eleanor Birch',
            'type': 'movie',
            'genres': ['Adventure', 'Mystery'],
          }),
      ];
      await tester.pumpWidget(
        ShadcnApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 568),
              padding: EdgeInsets.only(top: 20),
              textScaler: TextScaler.linear(2.5),
              disableAnimations: true,
            ),
            child: SingleChildScrollView(child: IosFeaturedHero(items: items)),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      final bottom = tester.getBottomLeft(find.text('Home')).dy;
      final top = tester.getTopLeft(find.byType(FeaturedTitle).first).dy;
      expect(
        top,
        greaterThanOrEqualTo(bottom),
        reason: 'The title should clear the Home header',
      );
      expect(find.byIcon(BootstrapIcons.playFill).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
