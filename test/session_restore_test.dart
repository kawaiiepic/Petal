import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/backend/session_restore.dart';

void main() {
  test('upgrade, cache removal, restart and explicit logout', () async {
    final root = await Directory.systemTemp.createTemp('petal-test');
    addTearDown(() => root.delete(recursive: true));
    final cache = await Directory('${root.path}/cache').create();
    final support = await Directory('${root.path}/support').create();
    final server = Uri.parse('https://example.org/users/login');
    final verify = server.resolve('/users/verify');
    final old = PersistCookieJar(
      storage: FileStorage('${cache.path}/.cookies/'),
    );
    await old.saveFromResponse(server, [
      Cookie.fromSetCookieValue(
        'auth=test; Secure; HttpOnly; Path=/; Max-Age=604800',
      ),
    ]);
    final migrated = await openSessionJar(cache, support);
    expect((await migrated.loadForRequest(verify)).single.value, 'test');
    await cache.delete(recursive: true);
    final restarted = await openSessionJar(cache, support);
    expect((await restarted.loadForRequest(verify)).single.value, 'test');
    await restarted.deleteAll();
    final signedOut = await openSessionJar(cache, support);
    expect(await signedOut.loadForRequest(verify), isEmpty);
  });

  test('retry after network errors and reject expired sessions', () async {
    final client = Dio();
    addTearDown(() => client.close());
    var status = 0;
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          final response = Response(
            requestOptions: request,
            statusCode: status,
            data: {
              'success': true,
              'user': {'id': 'test'},
            },
          );
          if (status == 200) {
            handler.resolve(response);
          } else {
            handler.reject(
              DioException(
                requestOptions: request,
                response: status == 0 ? null : response,
              ),
            );
          }
        },
      ),
    );
    Future<Map<String, dynamic>?> verify() =>
        verifiedUser(client, 'https://example.org');
    for (final code in [0, 429, 503]) {
      status = code;
      await expectLater(verify(), throwsA(isA<DioException>()));
    }
    status = 200;
    expect(await verify(), {'id': 'test'});
    status = 401;
    expect(await verify(), isNull);
  });
}
