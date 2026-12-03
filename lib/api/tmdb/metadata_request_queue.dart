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
  int _active = 0;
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
  Future<void> _acquire() async {
    if (_active < maxConcurrent) { _active++; return; }
    final next = Completer<void>();
    _waiting.add(next);
    await next.future;
  }
  void _release() {
    if (_waiting.isNotEmpty) {
      _waiting.removeFirst().complete();
    } else {
      _active--;
    }
  }
  Future<T> read<T>(Future<T> Function() load) async {
    await _acquire();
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
      _release();
    }
  }
}
