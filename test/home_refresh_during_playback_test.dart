import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/download_manager.dart';
import 'package:petal/api/home_layout.dart';
import 'package:petal/api/retained_player.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/pages/home_page.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sizer/sizer.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets('returning to the app refreshes Home only after the player closes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'home.layout': jsonEncode({
        'orderVersion': 1,
        'order': [],
        'hidden': HomeLayout.labels.keys.toList(),
      }),
    });
    await tester.runAsync(DownloadManager.load);
    await HomeLayout.instance.load();
    final adapter = RecordingAdapter()
      ..respond = (_) => jsonBody({'result': [], 'results': []});
    final dio = BackendApi.dio = Dio()..httpClientAdapter = adapter;
    final auth = BackendApi.authState;
    auth.setLoggedIn({'id': 'user'});
    auth.setProfile(Profile(id: 'me', userId: 'user', name: 'Me', createdAt: ''));
    final watching = RetainedPlayer.instance.watching;
    addTearDown(() {
      watching.value = false;
      auth.setLoggedIn(null);
      dio.close();
    });
    await tester.pumpWidget(Sizer(
      builder: (_, _, screen) => TvLayout(
        screenType: screen,
        child: const ShadcnApp(home: Scaffold(child: HomePage())),
      ),
    ));
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    void pullShade() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    }

    int refreshes() => adapter.requests
        .where((r) => r.path.contains('/track/') || r.path.contains('version'))
        .length;

    await settle();
    adapter.requests.clear();
    pullShade();
    await settle();
    expect(refreshes(), greaterThan(0));

    watching.value = true;
    adapter.requests.clear();
    pullShade();
    pullShade();
    await settle();
    expect(refreshes(), 0);

    watching.value = false;
    await settle();
    expect(refreshes(), greaterThan(0));

    // Nothing was held back, so closing the player again does no extra work.
    adapter.requests.clear();
    watching.value = true;
    watching.value = false;
    await settle();
    expect(refreshes(), 0);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 2));
  });
}
