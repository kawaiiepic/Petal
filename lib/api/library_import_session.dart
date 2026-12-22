import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/library_import.dart';
import 'package:petal/models/imports/import_source.dart';
import 'package:petal/models/imports/library_import_report.dart';

typedef LibraryExport = ({String name, Future<Uint8List> Function() read});

/// A single in-memory operation shared by both import screens. No export
/// bytes or results are saved to preferences or shared across profiles.
class LibraryImportSession extends ChangeNotifier {
  LibraryImportSession() {
    BackendApi.authState.addListener(_checkOwner);
  }

  static final shared = LibraryImportSession();
  String? _owner = BackendApi.profileCacheKey;
  int _generation = 0;
  LibraryExport? _retryFile;
  ImportSource source = ImportSource.auto;
  bool busy = false;
  String? status;
  double? progress;
  LibraryImportReport? report;
  String? get retryName => _retryFile?.name;
  bool get canRetry => _retryFile != null && !busy;

  void _checkOwner() {
    final current = BackendApi.profileCacheKey;
    if (current == _owner) return;
    _owner = current;
    _generation++;
    busy = false;
    source = ImportSource.auto;
    clear();
  }

  @override
  void dispose() {
    BackendApi.authState.removeListener(_checkOwner);
    _generation++;
    super.dispose();
  }

  void clear() {
    if (busy) return;
    _retryFile = null;
    status = null;
    progress = null;
    report = null;
    notifyListeners();
  }

  void selectSource(ImportSource value) {
    if (busy || source == value) return;
    source = value;
    clear();
  }

  Future<void> retry() async {
    final file = _retryFile;
    if (file != null) await start(() async => file);
  }

  Future<void> start(Future<LibraryExport?> Function() pick) async {
    if (busy) return;
    final generation = _generation;
    busy = true;
    notifyListeners();
    LibraryExport? file;
    // Only a failure before the first progress callback can offer a safe
    // retry. Once processing starts the server may have accepted writes.
    var checking = false;
    try {
      file = await pick();
      if (generation != _generation || file == null) return;
      _retryFile = null;
      report = null;
      progress = null;
      status = 'Reading export…';
      notifyListeners();
      final bytes = await file.read();
      if (generation != _generation) return;
      checking = true;
      status = 'Checking your library…';
      notifyListeners();
      final result = await LibraryImport.importFile(
        name: file.name,
        bytes: bytes,
        source: source,
        onProgress: (count, total) {
          checking = false;
          if (generation != _generation) return;
          progress = total == null || total <= 0
              ? null
              : (count / total).clamp(0.0, 1.0);
          status = total == null
              ? 'Processed $count entries'
              : count >= total
              ? 'Refreshing your library…'
              : 'Importing $count of $total';
          notifyListeners();
        },
      );
      if (generation != _generation) return;
      report = result;
      status = null;
    } catch (error) {
      if (generation != _generation) return;
      report = null;
      _retryFile = checking && error is DioException ? file : null;
      status = importErrorMessage(error);
    } finally {
      if (generation == _generation) {
        busy = false;
        progress = null;
        notifyListeners();
      }
    }
  }

  Future<void> refresh() async {
    final result = report;
    if (busy || result == null || !result.refreshPending) return;
    final generation = _generation;
    busy = true;
    status = 'Refreshing your library…';
    notifyListeners();
    try {
      await LibraryImport.refreshLibrary();
      result.refreshPending = false;
    } catch (_) {
      // Keep the report and the refresh-only action available.
    } finally {
      if (generation == _generation) {
        busy = false;
        status = null;
        notifyListeners();
      }
    }
  }
}

String importErrorMessage(Object error) => switch (error) {
  ImportInProgress() => 'An import is already running. Wait for it to finish.',
  ImportProfileChanged() =>
    'Import stopped. Check the selected profile before trying again.',
  DioException(
    type: DioExceptionType.receiveTimeout ||
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout,
  ) =>
    'The library check timed out. Nothing was imported.',
  DioException() =>
    'Couldn’t check your library. Try again when you’re connected.',
  FormatException() =>
    'Couldn’t read this export. Check the file format and import source.',
  _ => 'Couldn’t finish the import. Check your library before trying again.',
};
