import 'dart:async';
import 'dart:io' show Platform, pid;

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

/// Media keys, headphone buttons and the desktop's media controls on Linux
/// (MPRIS). Registered only while the player screen is open.
class SystemMedia {
  SystemMedia._();
  static final instance = SystemMedia._();
  static bool get supported => !kIsWeb && Platform.isLinux &&
      !Platform.environment.containsKey('FLUTTER_TEST');

  Object? _owner;
  DBusClient? _client;
  MprisObject? _object;
  final _subscriptions = <StreamSubscription<Object?>>[];
  VoidCallback? _next;

  Future<void> attach(Object owner, Player player) async {
    detach(_owner);
    _owner = owner;
    if (!supported) return;
    try {
      final client = _client = DBusClient.session();
      final object = _object = MprisObject(player)..next = _next;
      await client.registerObject(object);
      // A unique suffix is the MPRIS convention for a second running copy.
      const name = 'org.mpris.MediaPlayer2.petal';
      final reply = await client.requestName(name,
        flags: {DBusRequestNameFlag.doNotQueue});
      if (reply == DBusRequestNameReply.exists) {
        await client.requestName('$name.instance$pid');
      }
      if (!identical(_client, client)) return;
      _subscriptions.addAll([
        player.stream.playing.distinct().listen((_) => object.changed()),
        player.stream.duration.distinct().listen((_) => object.changed()),
        player.stream.rate.distinct().listen((_) => object.changed()),
      ]);
    } catch (_) {
      // No session bus. Keyboard shortcuts in the window still work.
      detach(owner);
    }
  }

  void describe(Object owner, {required String title, String? subtitle, String? artwork}) {
    if (!identical(owner, _owner)) return;
    _object?.describe(title, subtitle, artwork);
  }

  /// Set while another episode can be played.
  set next(VoidCallback? value) {
    _next = value;
    _object?.next = value;
  }
  VoidCallback? get next => _next;

  void detach(Object? owner) {
    if (owner == null || !identical(owner, _owner)) return;
    _owner = null;
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();
    _object = null;
    final client = _client;
    _client = null;
    if (client != null) unawaited(client.close().catchError((Object _) {}));
  }
}

@visibleForTesting
class MprisObject extends DBusObject {
  MprisObject(this.player) : super(DBusObjectPath('/org/mpris/MediaPlayer2'));
  final Player player;
  static const _root = 'org.mpris.MediaPlayer2';
  static const _playerInterface = 'org.mpris.MediaPlayer2.Player';

  VoidCallback? _next;
  String _title = 'Petal';
  String? _subtitle, _artwork;
  int _track = 0;

  set next(VoidCallback? value) {
    if ((value == null) != (_next == null)) {
      _next = value;
      changed();
    }
    _next = value;
  }

  void describe(String title, String? subtitle, String? artwork) {
    if (title != _title || subtitle != _subtitle) _track++;
    _title = title;
    _subtitle = subtitle;
    _artwork = artwork;
    changed();
  }

  DBusObjectPath get _trackId => DBusObjectPath('/dev/blossomvale/petal/track/$_track');

  Map<String, DBusValue> _properties(String interface) => switch (interface) {
    _root => {
      'CanQuit': const DBusBoolean(false),
      'CanRaise': const DBusBoolean(false),
      'HasTrackList': const DBusBoolean(false),
      'Identity': const DBusString('Petal'),
      'DesktopEntry': const DBusString('dev.blossomvale.petal'),
      'SupportedUriSchemes': DBusArray.string(const []),
      'SupportedMimeTypes': DBusArray.string(const []),
    },
    _playerInterface => {
      'PlaybackStatus': DBusString(player.state.playing ? 'Playing' : 'Paused'),
      'Rate': DBusDouble(player.state.rate),
      'MinimumRate': const DBusDouble(1),
      'MaximumRate': const DBusDouble(1),
      'Volume': DBusDouble(player.state.volume / 100),
      'Position': DBusInt64(player.state.position.inMicroseconds),
      'Metadata': DBusDict.stringVariant({
        'mpris:trackid': _trackId,
        if (player.state.duration > Duration.zero)
          'mpris:length': DBusInt64(player.state.duration.inMicroseconds),
        'xesam:title': DBusString(_subtitle?.isNotEmpty == true ? _subtitle! : _title),
        if (_subtitle?.isNotEmpty == true) 'xesam:artist': DBusArray.string([_title]),
        if (_artwork?.startsWith('https://') == true)
          'mpris:artUrl': DBusString(_artwork!),
      }),
      'CanControl': const DBusBoolean(true),
      'CanPlay': const DBusBoolean(true),
      'CanPause': const DBusBoolean(true),
      'CanSeek': const DBusBoolean(true),
      'CanGoNext': DBusBoolean(_next != null),
      'CanGoPrevious': const DBusBoolean(false),
    },
    _ => const {},
  };

  void changed() {
    if (client == null) return;
    // Clients read Position on demand; the spec asks not to announce it.
    final properties = _properties(_playerInterface)..remove('Position');
    unawaited(emitPropertiesChanged(_playerInterface, changedProperties: properties)
        .catchError((Object _) {}));
  }

  Future<void> _seek(Duration to) async {
    final end = player.state.duration;
    if (end <= Duration.zero) return;
    final target = to < Duration.zero ? Duration.zero : to > end ? end : to;
    await player.seek(target);
    await emitSignal(_playerInterface, 'Seeked', [DBusInt64(target.inMicroseconds)]);
  }

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface == _root) {
      return const {'Raise', 'Quit'}.contains(call.name)
          ? DBusMethodSuccessResponse() : DBusMethodErrorResponse.unknownMethod();
    }
    if (call.interface != _playerInterface) return DBusMethodErrorResponse.unknownInterface();
    switch ((call.name, call.values)) {
      case ('PlayPause', _): await player.playOrPause();
      case ('Play', _): await player.play();
      case ('Pause' || 'Stop', _): await player.pause();
      case ('Next', _): _next?.call();
      case ('Previous', _): await _seek(Duration.zero);
      case ('Seek', [DBusInt64(:final value)]):
        await _seek(player.state.position + Duration(microseconds: value));
      case ('SetPosition', [final DBusObjectPath track, DBusInt64(:final value)]):
        if (track == _trackId) await _seek(Duration(microseconds: value));
      default: return DBusMethodErrorResponse.unknownMethod();
    }
    return DBusMethodSuccessResponse();
  }

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    final value = _properties(interface)[name];
    return value == null
        ? DBusMethodErrorResponse.unknownProperty() : DBusGetPropertyResponse(value);
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async =>
      DBusGetAllPropertiesResponse(_properties(interface));

  @override
  List<DBusIntrospectInterface> introspect() {
    DBusIntrospectInterface describe(String name, List<DBusIntrospectMethod> methods) =>
        DBusIntrospectInterface(name, methods: methods, properties: [
          for (final e in _properties(name).entries)
            DBusIntrospectProperty(e.key, e.value.signature,
              access: DBusPropertyAccess.read),
        ]);
    DBusIntrospectArgument input(String name, String type) =>
        DBusIntrospectArgument(DBusSignature(type), DBusArgumentDirection.in_, name: name);
    return [
      describe(_root, [DBusIntrospectMethod('Raise'), DBusIntrospectMethod('Quit')]),
      describe(_playerInterface, [
        for (final name in const ['Next', 'Previous', 'Pause', 'PlayPause', 'Stop', 'Play'])
          DBusIntrospectMethod(name),
        DBusIntrospectMethod('Seek', args: [input('Offset', 'x')]),
        DBusIntrospectMethod('SetPosition', args: [input('TrackId', 'o'), input('Position', 'x')]),
      ]),
    ];
  }
}
