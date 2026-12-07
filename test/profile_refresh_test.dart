import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/widgets/profile/profile_picker_dialog.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

import 'support/recording_adapter.dart';

void main() {
  final adapter = RecordingAdapter();
  setUpAll(() {
    BackendApi.dio = Dio()..httpClientAdapter = adapter;
  });
  tearDown(() {
    BackendApi.authState.setLoggedIn(null);
    adapter.respond = null;
    adapter.requests.clear();
  });

  test('avatar is applied to the selected profile only after upload', () async {
    final upload = Completer<ResponseBody>();
    adapter.respond = (_) => upload.future;
    final auth = BackendApi.authState;
    auth.setLoggedIn({'id': 'user'});
    auth.setProfile(
      Profile(
        id: 'second',
        userId: 'user',
        name: 'Second',
        avatar: 'avatars/old.png',
        createdAt: '',
      ),
    );
    final revision = BackendApi.profileListRevision.value;

    final pending = BackendApi.uploadProfile(Uint8List(0));
    expect(auth.selectedProfile?.avatar, 'avatars/old.png');
    expect(BackendApi.profileListRevision.value, revision);
    upload.complete(
      jsonBody({
        'result': {'key': 'avatars/second/new.png'},
      }),
    );
    await pending;

    expect(adapter.requests.single.path, endsWith('/profiles/second/avatar'));
    expect(auth.selectedProfile?.id, 'second');
    expect(auth.selectedProfile?.avatar, 'avatars/second/new.png');
    expect(BackendApi.profileListRevision.value, revision + 1);
  });

  testWidgets('an open profile picker reloads after creating a profile', (
    tester,
  ) async {
    var created = false;
    adapter.respond = (request) {
      if (request.method == 'POST') {
        created = true;
        return jsonBody({});
      }
      return jsonBody({
        'result': [
          if (created)
            {
              'id': 'new',
              'user_id': 'user',
              'name': 'Newly created',
              'created_at': '',
            },
        ],
      });
    };
    await tester.pumpWidget(
      ShadcnApp(home: Scaffold(child: const ProfilePickerDialog())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Newly created'), findsNothing);

    final create = BackendApi.addProfile('Newly created');
    await tester.pumpAndSettle();
    await create;

    expect(find.text('Newly created'), findsOneWidget);
    expect(adapter.count('/profiles'), 3);
  });
}
