import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:petal/api/ai_credential_store.dart';
import 'package:pointycastle/export.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

class PetalAiException implements Exception {
  const PetalAiException(this.message);
  final String message;
  @override
  String toString() => message;
}

class PetalAi {
  PetalAi._();
  static final instance = PetalAi._();
  static const _storage = AiCredentialStore();
  static const _resource = 'https://api.openai.com/v1';
  static const _auth = 'https://auth.openai.com';
  static const _token = '$_auth/api/accounts/oauth/token';
  static const _scope = 'chatgpt.tokens.use.direct';
  static const _key = 'petal.ai.chatgpt.profiles.v1';
  static const _activeKey = 'petal.ai.chatgpt.active.v1';
  final _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 20),
    receiveTimeout: const Duration(minutes: 2),
    followRedirects: false,
  ));
  bool _signingIn = false;
  Future<String>? _refreshing;
  String? _refreshingId;
  static String _random() => base64UrlEncode(List<int>.generate(
    32, (_) => Random.secure().nextInt(256),
  )).replaceAll('=', '');
  static Map<String, dynamic> _map(dynamic value) =>
      Map<String, dynamic>.from(value as Map);
  static Uint8List _decode(String value) =>
      base64Url.decode(base64Url.normalize(value));
  static BigInt _integer(String value) => _decode(value).fold(
    BigInt.zero, (n, byte) => (n << 8) | BigInt.from(byte),
  );
  static bool _allowed(Map<String, dynamic> row) =>
      (row['scope'] as String? ?? '').split(RegExp(r'\s+')).contains(_scope);

  Future<Map<String, dynamic>> _profiles() async {
    final raw = await _storage.read(key: _key);
    return raw == null ? {} : _map(jsonDecode(raw));
  }

  Future<List<Map<String, dynamic>>> accounts() async =>
      (await _profiles()).entries.map((entry) {
        final row = _map(entry.value);
        return <String, dynamic>{
          'id': entry.key, 'email': row['email'],
          'signedIn': row['id_token'] is String,
          'sharing': _allowed(row) && row['access_token'] is String,
        };
      }).toList();

  Future<String?> activeId() => _storage.read(key: _activeKey);

  Future<Map<String, dynamic>?> _active() async {
    final id = await activeId();
    final row = (await _profiles())[id];
    return row == null ? null : _map(row);
  }

  Future<void> select(String id) async {
    if (!(await _profiles()).containsKey(id)) throw StateError('Unknown account');
    await _storage.write(key: _activeKey, value: id);
  }

  Future<Map<String, dynamic>> _exchange(Map<String, dynamic> body) async {
    final form = Uri(queryParameters: body.map((key, value) =>
      MapEntry(key, value.toString()))).query;
    final response = await _dio.post(_token, data: form,
      options: Options(contentType: Headers.formUrlEncodedContentType));
    return _map(response.data);
  }

  Future<Map<String, dynamic>> _verify(
    String token, String client, String nonce,
  ) async {
    final parts = token.split('.');
    if (parts.length != 3) throw const FormatException('Invalid identity token');
    final header = _map(jsonDecode(utf8.decode(_decode(parts[0]))));
    final claims = _map(jsonDecode(utf8.decode(_decode(parts[1]))));
    if (header['alg'] != 'RS256' || header['kid'] is! String) {
      throw const FormatException('Unsupported identity signature');
    }
    final discovery = _map((await _dio.get(
      '$_auth/.well-known/openid-configuration',
    )).data);
    final jwks = Uri.parse(discovery['jwks_uri'] as String);
    if (jwks.scheme != 'https' || jwks.host != 'auth.openai.com' ||
        discovery['issuer'] != _auth) {
      throw const FormatException('Untrusted identity issuer');
    }
    final keys = _map((await _dio.get(jwks.toString())).data)['keys'] as List;
    final key = keys.map(_map).firstWhere(
      (k) => k['kid'] == header['kid'] && k['kty'] == 'RSA',
    );
    final publicKey = RSAPublicKey(_integer(key['n'] as String),
        _integer(key['e'] as String));
    final signer = Signer('SHA-256/RSA')
      ..init(false, PublicKeyParameter<RSAPublicKey>(publicKey));
    if (!signer.verifySignature(
      Uint8List.fromList(ascii.encode('${parts[0]}.${parts[1]}')),
      RSASignature(_decode(parts[2])),
    )) throw const FormatException('Invalid identity signature');
    final audience = claims['aud'];
    final audiences = audience is List ? audience : [audience];
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (claims['iss'] != _auth || !audiences.contains(client) ||
        (audiences.length > 1 && claims['azp'] != client) ||
        claims['nonce'] != nonce || claims['sub'] is! String ||
        (claims['sub'] as String).isEmpty ||
        claims['exp'] is! num || (claims['exp'] as num) <= now ||
        (claims['nbf'] is num && (claims['nbf'] as num) > now)) {
      throw const FormatException('Invalid identity claims');
    }
    return claims;
  }

  Future<void> signIn({String? registration, bool requestConsent = false}) async {
    if (_signingIn) throw StateError('Sign-in already running');
    _signingIn = true;
    HttpServer? server;
    var stage = 'reading saved credentials';
    void progress(String value) {
      stage = value;
      debugPrint('[Petal AI] $value');
    }
    progress(stage);
    try {
      final prefs = await SharedPreferences.getInstance();
      var host = prefs.getString('petal.ai.host');
      if (host == null) {
        host = 'urn:uuid:${const Uuid().v4()}';
        await prefs.setString('petal.ai.host', host);
      }
      final profiles = await _profiles();
      final old = registration == null ? null : _map(profiles[registration]);
      progress('starting the local sign-in callback');
      final state = _random(), nonce = _random(), verifier = _random();
      final challenge = base64UrlEncode(
        sha256.convert(ascii.encode(verifier)).bytes,
      ).replaceAll('=', '');
      final listener = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server = listener;
      final redirect = 'http://127.0.0.1:${listener.port}/auth/callback';
      final callback = Completer<Uri>();
      listener.listen((request) async {
        final params = request.uri.queryParameters;
        final valid = request.method == 'GET' &&
            request.uri.path == '/auth/callback' && params['state'] == state;
        request.response.statusCode = valid ? 200 : 400;
        request.response.headers.contentType = ContentType.text;
        request.response.headers.set('Cache-Control', 'no-store');
        request.response.write(valid
          ? (params['error'] != null
              ? 'Authorization was not completed. Return to Petal.'
              : 'Authorization received. Return to Petal to finish verifying and saving your account.')
          : 'Invalid sign-in callback.');
        if (valid && !callback.isCompleted) {
          debugPrint('[Petal AI] validated browser callback received');
          callback.complete(request.uri);
        }
        await request.response.close();
      });
      final url = Uri.parse('$_auth/api/accounts/authorize').replace(
        queryParameters: {
          'client_id': registration ?? 'dynamic_agent_client',
          if (registration == null) 'agent_name_hint': 'Petal',
          if (requestConsent) 'prompt': 'consent',
          if (old?['email'] is String) 'login_hint': old!['email'] as String,
          if (old?['id_token'] is String) 'id_token_hint': old!['id_token'] as String,
          'ext_agent_host_id': host,
          'response_type': 'code', 'redirect_uri': redirect,
          'scope': 'openid profile email offline_access resource.invoke $_scope',
          'resource': _resource, 'state': state, 'nonce': nonce,
          'code_challenge_method': 'S256', 'code_challenge': challenge,
        },
      );
      progress('opening the browser');
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw StateError('Could not open the browser');
      }
      progress('waiting for the browser callback');
      final params = (await callback.future.timeout(
        const Duration(minutes: 3),
      )).queryParameters;
      if (params['error'] != null) {
        throw const PetalAiException('ChatGPT authorization was declined or cancelled. Try again and approve plan usage.');
      }
      progress('checking the OAuth callback');
      final client = params['client_id'] ?? registration;
      final code = params['code'];
      if (client == null || client.isEmpty || client == 'dynamic_agent_client' ||
          code == null || code.isEmpty ||
          (registration != null && registration != client)) {
        throw const FormatException('Invalid registration callback');
      }
      progress('exchanging the authorization code');
      final data = await _exchange({
        'grant_type': 'authorization_code', 'client_id': client,
        'code': code, 'code_verifier': verifier,
        'redirect_uri': redirect, 'resource': _resource,
      });
      progress('verifying the OpenAI identity token');
      final identity = await _verify(data['id_token'] as String, client, nonce);
      if (old != null && old['sub'] != identity['sub']) {
        throw StateError('Account identity changed');
      }
      if (data['access_token'] is! String ||
          data['expires_in'] is! num ||
          (data['token_type'] as String? ?? '').toLowerCase() != 'bearer') {
        throw const FormatException('Invalid token response');
      }
      final row = <String, dynamic>{
        ...data, 'client_id': client, 'sub': identity['sub'],
        'email': identity['email'],
        'expires_at': DateTime.now().millisecondsSinceEpoch +
            (data['expires_in'] as num).toInt() * 1000,
      };
      progress('saving the account in secure storage');
      final updated = await _profiles();
      updated[client] = row;
      await _storage.write(key: _key, value: jsonEncode(updated));
      await select(client);
      if (await activeId() != client || (await _active())?['sub'] != identity['sub']) {
        throw const PetalAiException('Credential storage did not retain your account.');
      }
      progress(_allowed(row) ? 'ChatGPT account saved with plan usage permission' : 'ChatGPT account saved without plan usage permission');
    } on PetalAiException catch (error) {
      debugPrint('[Petal AI] ${error.message}');
      rethrow;
    } on TimeoutException {
      debugPrint('[Petal AI] timeout while $stage');
      throw PetalAiException('Sign-in timed out while $stage. Keep Petal open and retry.');
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      final requestId = error.response?.headers.value('x-request-id');
      final safeId = requestId != null && RegExp(r'^[a-zA-Z0-9_-]{1,128}
    } on FormatException catch (error) {
      const known = {'Invalid identity token', 'Unsupported identity signature',
        'Untrusted identity issuer', 'Invalid identity signature', 'Invalid identity claims',
        'Invalid registration callback', 'Invalid token response'};
      final reason = known.contains(error.message) ? error.message : 'Invalid response format';
      debugPrint('[Petal AI] $stage: $reason');
      throw PetalAiException('Sign-in failed while $stage: $reason.');
    } catch (error) {
      final diagnostic = 'Sign-in failed while $stage (${error.runtimeType}).';
      debugPrint('[Petal AI] $diagnostic');
      throw PetalAiException(diagnostic);
    } finally {
      await server?.close(force: true);
      _signingIn = false;
    }
  }

  Future<void> disconnect() async {
    final id = await activeId();
    if (id == null) return;
    final profiles = await _profiles();
    final row = _map(profiles[id]);
    try {
      if (row['refresh_token'] is String) {
        final discovery = _map((await _dio.get(
          '$_auth/.well-known/openid-configuration',
        )).data);
        final revoke = Uri.parse(discovery['revocation_endpoint'] as String);
        if (revoke.scheme != 'https' || revoke.host != 'auth.openai.com') {
          throw StateError('Invalid revocation endpoint');
        }
        await _dio.post(revoke.toString(), data: {
          'token': row['refresh_token'], 'token_type_hint': 'refresh_token',
          'client_id': id,
        }, options: Options(contentType: Headers.formUrlEncodedContentType));
      }
    } finally {
      profiles[id] = {'client_id': id, 'sub': row['sub'], 'email': row['email']};
      await _storage.write(key: _key, value: jsonEncode(profiles));
      await _storage.delete(key: _activeKey);
    }
  }

  Future<String> _access() async {
    final row = await _active();
    if (row == null || !_allowed(row) || row['access_token'] is! String) {
      throw StateError('Connect ChatGPT and allow plan usage first');
    }
    if ((row['expires_at'] as num? ?? 0) >
        DateTime.now().millisecondsSinceEpoch + 60000) {
      return row['access_token'] as String;
    }
    final id = row['client_id'] as String;
    if (_refreshing != null) {
      if (_refreshingId != id) throw StateError('AI account changed');
      return _refreshing!;
    }
    final pending = _refresh(row);
    _refreshingId = id;
    _refreshing = pending;
    try { return await pending; } finally {
      _refreshing = null;
      _refreshingId = null;
    }
  }

  Future<String> _refresh(Map<String, dynamic> row) async {
    final id = row['client_id'] as String;
    final refresh = row['refresh_token'];
    if (refresh is! String) throw StateError('Reconnect ChatGPT');
    final data = await _exchange({
      'grant_type': 'refresh_token', 'client_id': id,
      'refresh_token': refresh, 'resource': _resource,
    });
    if (data['access_token'] is! String || data['expires_in'] is! num ||
        (data['token_type'] as String? ?? '').toLowerCase() != 'bearer') {
      throw const FormatException('Invalid refresh response');
    }
    final profiles = await _profiles();
    final current = profiles[id];
    if (current is! Map || current['refresh_token'] != refresh ||
        await activeId() != id) throw StateError('Account changed');
    final next = <String, dynamic>{
      ...row, ...data, 'id_token': row['id_token'],
      'expires_at': DateTime.now().millisecondsSinceEpoch +
          (data['expires_in'] as num).toInt() * 1000,
    };
    profiles[id] = next;
    await _storage.write(key: _key, value: jsonEncode(profiles));
    if (!_allowed(next)) throw StateError('Plan usage permission revoked');
    return next['access_token'] as String;
  }

  Future<List<Map<String, String>>> models() async {
    final token = await _access();
    final result = _map((await _dio.get('$_resource/models',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    )).data);
    return (result['models'] as List).map(_map)
      .where((m) => m['visibility'] == 'list' && m['slug'] is String)
      .map((m) => {'id': m['slug'] as String,
        'name': (m['display_name'] ?? m['slug']) as String}).toList();
  }

  Stream<String> respond(String model, List<Map<String, String>> messages) async* {
    final id = await activeId();
    final token = await _access();
    if (await activeId() != id) throw StateError('AI account changed');
    final response = await _dio.post<ResponseBody>('$_resource/responses',
      data: {'model': model, 'input': messages, 'store': false, 'stream': true},
      options: Options(responseType: ResponseType.stream,
        headers: {'Authorization': 'Bearer $token'}),
    );
    final body = response.data;
    if (body == null) throw StateError('Empty AI response');
    var complete = false;
    await for (final line in body.stream.cast<List<int>>()
        .transform(utf8.decoder).transform(const LineSplitter())) {
      if (!line.startsWith('data:')) continue;
      final payload = line.substring(5).trim();
      if (payload.isEmpty || payload == '[DONE]') continue;
      final event = _map(jsonDecode(payload));
      switch (event['type']) {
        case 'response.output_text.delta':
          if (event['delta'] is String) yield event['delta'] as String;
          break;
        case 'response.completed':
          complete = true;
          break;
        case 'response.failed':
        case 'response.incomplete':
        case 'error':
          throw StateError('AI response did not complete');
      }
    }
    if (!complete) throw StateError('AI stream ended early');
  }
}
).hasMatch(requestId) ? requestId : null;
      final diagnostic = 'OpenAI connection failed while $stage${status == null ? "" : " (HTTP $status)"}${safeId == null ? "" : ", request $safeId"}.';
      debugPrint('[Petal AI] $diagnostic');
      throw PetalAiException(diagnostic);
    } catch (_) {
      throw PetalAiException('Sign-in failed while $stage. ${stage.contains("storage") || stage.contains("credentials") ? "Make sure your system keyring is running and unlocked." : "Try again."}');
    } finally {
      await server?.close(force: true);
      _signingIn = false;
    }
  }

  Future<void> disconnect() async {
    final id = await activeId();
    if (id == null) return;
    final profiles = await _profiles();
    final row = _map(profiles[id]);
    try {
      if (row['refresh_token'] is String) {
        final discovery = _map((await _dio.get(
          '$_auth/.well-known/openid-configuration',
        )).data);
        final revoke = Uri.parse(discovery['revocation_endpoint'] as String);
        if (revoke.scheme != 'https' || revoke.host != 'auth.openai.com') {
          throw StateError('Invalid revocation endpoint');
        }
        await _dio.post(revoke.toString(), data: {
          'token': row['refresh_token'], 'token_type_hint': 'refresh_token',
          'client_id': id,
        }, options: Options(contentType: Headers.formUrlEncodedContentType));
      }
    } finally {
      profiles[id] = {'client_id': id, 'sub': row['sub'], 'email': row['email']};
      await _storage.write(key: _key, value: jsonEncode(profiles));
      await _storage.delete(key: _activeKey);
    }
  }

  Future<String> _access() async {
    final row = await _active();
    if (row == null || !_allowed(row) || row['access_token'] is! String) {
      throw StateError('Connect ChatGPT and allow plan usage first');
    }
    if ((row['expires_at'] as num? ?? 0) >
        DateTime.now().millisecondsSinceEpoch + 60000) {
      return row['access_token'] as String;
    }
    final id = row['client_id'] as String;
    if (_refreshing != null) {
      if (_refreshingId != id) throw StateError('AI account changed');
      return _refreshing!;
    }
    final pending = _refresh(row);
    _refreshingId = id;
    _refreshing = pending;
    try { return await pending; } finally {
      _refreshing = null;
      _refreshingId = null;
    }
  }

  Future<String> _refresh(Map<String, dynamic> row) async {
    final id = row['client_id'] as String;
    final refresh = row['refresh_token'];
    if (refresh is! String) throw StateError('Reconnect ChatGPT');
    final data = await _exchange({
      'grant_type': 'refresh_token', 'client_id': id,
      'refresh_token': refresh, 'resource': _resource,
    });
    if (data['access_token'] is! String || data['expires_in'] is! num ||
        (data['token_type'] as String? ?? '').toLowerCase() != 'bearer') {
      throw const FormatException('Invalid refresh response');
    }
    final profiles = await _profiles();
    final current = profiles[id];
    if (current is! Map || current['refresh_token'] != refresh ||
        await activeId() != id) throw StateError('Account changed');
    final next = <String, dynamic>{
      ...row, ...data, 'id_token': row['id_token'],
      'expires_at': DateTime.now().millisecondsSinceEpoch +
          (data['expires_in'] as num).toInt() * 1000,
    };
    profiles[id] = next;
    await _storage.write(key: _key, value: jsonEncode(profiles));
    if (!_allowed(next)) throw StateError('Plan usage permission revoked');
    return next['access_token'] as String;
  }

  Future<List<Map<String, String>>> models() async {
    final token = await _access();
    final result = _map((await _dio.get('$_resource/models',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    )).data);
    return (result['models'] as List).map(_map)
      .where((m) => m['visibility'] == 'list' && m['slug'] is String)
      .map((m) => {'id': m['slug'] as String,
        'name': (m['display_name'] ?? m['slug']) as String}).toList();
  }

  Stream<String> respond(String model, List<Map<String, String>> messages) async* {
    final id = await activeId();
    final token = await _access();
    if (await activeId() != id) throw StateError('AI account changed');
    final response = await _dio.post<ResponseBody>('$_resource/responses',
      data: {'model': model, 'input': messages, 'store': false, 'stream': true},
      options: Options(responseType: ResponseType.stream,
        headers: {'Authorization': 'Bearer $token'}),
    );
    final body = response.data;
    if (body == null) throw StateError('Empty AI response');
    var complete = false;
    await for (final line in body.stream.cast<List<int>>()
        .transform(utf8.decoder).transform(const LineSplitter())) {
      if (!line.startsWith('data:')) continue;
      final payload = line.substring(5).trim();
      if (payload.isEmpty || payload == '[DONE]') continue;
      final event = _map(jsonDecode(payload));
      switch (event['type']) {
        case 'response.output_text.delta':
          if (event['delta'] is String) yield event['delta'] as String;
          break;
        case 'response.completed':
          complete = true;
          break;
        case 'response.failed':
        case 'response.incomplete':
        case 'error':
          throw StateError('AI response did not complete');
      }
    }
    if (!complete) throw StateError('AI stream ended early');
  }
}
