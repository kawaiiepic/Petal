import 'dart:async';
import 'dart:collection';
import 'dart:io' show HttpDate;
import 'package:dio/dio.dart';

/// Shared, bounded-concurrency queue for read-only metadata requests.
class MetadataRequestQueue {
  MetadataRequestQueue({this.maxConcurrent = 3, this.maxWait = const Duration(seconds: 30)})
      : assert(maxConcurrent > 0);
  final int maxConcurrent;
  final Duration maxWait;
  final _waiting = Queue<Completer<void>>();
  final _decorations = Queue<Completer<void>>();
  int _active = 0;
  bool _decorationActive = false;
  DateTime? _until;
  DioException? _lastLimit;
  static Duration retryDelay(String? header, {DateTime? now}) {
    final seconds = double.tryParse(header?.trim() ?? '');
    if (seconds != null && seconds.isFinite && seconds >= 0 && seconds <= 31536000) {
      return Duration(milliseconds: (seconds * 1000).ceil() + 250);
    }
    if (header != null) {
      try {
        final delta = HttpDate.parse(header).difference(now ?? DateTime.now());
        return delta > Duration.zero ? delta + const Duration(milliseconds: 250)
            : const Duration(milliseconds: 250);
      } on FormatException { /* Use conservative fallback. */ }
    }
    return const Duration(seconds: 5);
  }
  // Artwork paths and title data take precedence over optional logos and
  // provider badges. Even on an empty queue only one slot goes to decorations.
  void _dispatch() {
    while (_active < maxConcurrent) {
      if (_waiting.isNotEmpty) {
        _waiting.removeFirst().complete();
      } else if (_decorations.isNotEmpty && !_decorationActive) {
        _decorationActive = true;
        _decorations.removeFirst().complete();
      } else {
        break;
      }
      _active++;
    }
  }

  Future<T> read<T>(Future<T> Function() load, {bool decoration = false}) async {
    final slot = Completer<void>();
    (decoration ? _decorations : _waiting).add(slot);
    _dispatch();
    await slot.future;
    try {
      for (var attempt = 0; ; attempt++) {
        final deadline = DateTime.now().add(maxWait);
        while (true) {
          final remaining = _until?.difference(DateTime.now()) ?? Duration.zero;
          if (remaining <= Duration.zero) break;
          if (DateTime.now().add(remaining).isAfter(deadline)) {
            throw _lastLimit!;
          }
          await Future<void>.delayed(remaining);
        }
        try {
          return await load();
        } on DioException catch (error) {
          if (error.response?.statusCode != 429) rethrow;
          final delay = retryDelay(error.response?.headers.value('retry-after'));
          final until = DateTime.now().add(delay);
          _lastLimit = error;
          if (_until == null || until.isAfter(_until!)) _until = until;
          if (attempt >= 1 || delay > maxWait) rethrow;
        }
      }
    } finally {
      _active--;
      if (decoration) _decorationActive = false;
      _dispatch();
    }
  }
}
