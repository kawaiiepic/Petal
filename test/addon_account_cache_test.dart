import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/api_cache.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/profile.dart';

import 'support/recording_adapter.dart';

void main() {
  test(
    'installed addons are cached for the account, not the profile',
    () async {
      final auth = BackendApi.authState;
      final adapter = RecordingAdapter();
      BackendApi.dio = Dio()..httpClientAdapter = adapter;
      auth.addListener(ApiCache.onAuthChanged);
      addTearDown(() {
        auth.setLoggedIn(null);
        auth.removeListener(ApiCache.onAuthChanged);
      });
      adapter.respond = (request) => request.uri.path == '/addons'
          ? jsonBody({
              'result': [
                if (auth.id == 'first')
                  {
                    'id': 'first-addon',
                    'user_id': 'first',
                    'manifest_url': 'https://example.com/manifest.json',
                    'resources': <String>[],
                  },
              ],
            })
          : jsonBody(<String, dynamic>{});

      auth.setLoggedIn({'id': 'first'});
      final first = ApiCache.getAddons();
      expect((await first).single.id, 'first-addon');
      auth.setProfile(
        Profile(
          id: 'other-profile',
          userId: 'first',
          name: 'Other',
          createdAt: '',
        ),
      );
      expect(identical(ApiCache.getAddons(), first), isTrue);
      expect(adapter.count('/addons'), 1);

      auth.setLoggedIn(null);
      auth.setLoggedIn({'id': 'second'});
      expect(await ApiCache.getAddons(), isEmpty);
      expect(adapter.count('/addons'), 2);

      auth.setLoggedIn(null);
      expect(await ApiCache.getAddons(), isEmpty);
      expect(adapter.count('/addons'), 2);
    },
  );
}
