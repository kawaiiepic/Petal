import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';

class InvitePush with WidgetsBindingObserver {
  static final instance = InvitePush();
  static const _channel = MethodChannel('petal/invite-push');
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  VoidCallback? _open;
  Future<void>? _pending;
  String? _bound;
  bool _again = false;

  void start(VoidCallback openFriends) {
    if (!supported) return;
    _open = openFriends;
    WidgetsBinding.instance.addObserver(this);
    BackendApi.authState.addListener(_changed);
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'refresh') _bound = null;
      _changed();
    });
    _changed();
  }

  void stop() {
    if (!supported) return;
    _open = null;
    WidgetsBinding.instance.removeObserver(this);
    BackendApi.authState.removeListener(_changed);
    _channel.setMethodCallHandler(null);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _bound = null;
      _changed();
    }
  }

  void _changed() {
    if (BackendApi.profileCacheKey == null) _bound = null;
    unawaited(refresh().catchError((Object _) {}));
  }

  Future<void> refresh() {
    _again = true;
    return _pending ??= _sync().whenComplete(() => _pending = null);
  }

  Future<void> _sync() async {
    while (_again) {
      _again = false;
      final key = BackendApi.profileCacheKey;
      final profile = BackendApi.authState.selectedProfile?.id;
      if (key == null || profile == null || _open == null) continue;
      if (await _channel.invokeMethod<bool>('consumeInvite') == true)
        _open?.call();
      if (_bound == key) continue;
      final device = await _channel
          .invokeMapMethod<String, String>('register');
      if (device == null || key != BackendApi.profileCacheKey) continue;
      await BackendApi.dio.put(
        '${Api.ServerUrl}/push/device',
        data: {...device, 'profile': profile},
      );
      _bound = key;
    }
  }

  Future<String> test() async {
    try {
      if (supported) {
        _bound = null;
        await refresh();
      }
      await BackendApi.dio.post('${Api.ServerUrl}/push/test');
      return 'Apple accepted the test notification.';
    } on PlatformException catch (e) {
      return e.message ?? 'iOS could not register this device for notifications.';
    } on DioException catch (e) {
      final data = e.response?.data;
      if (data is Map && data['error'] is String)
        return data['error'] as String;
      return 'Could not reach the push service.';
    } catch (_) {
      return 'Could not register this device for notifications.';
    }
  }
}
