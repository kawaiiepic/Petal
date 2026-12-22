import 'package:dio/dio.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:file_picker/file_picker.dart';
import 'package:petal/api/library_import.dart';
import 'package:petal/models/imports/import_source.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class LibraryImportCard extends StatefulWidget {
  const LibraryImportCard({super.key});

  @override
  State<LibraryImportCard> createState() => _LibraryImportCardState();
}

class _LibraryImportCardState extends State<LibraryImportCard> {
  ImportSource _source = ImportSource.auto;
  bool _busy = false;
  String? _status;

  double? _progress;

  Future<void> _pick() async {
    if (_busy) return;
    final profile = BackendApi.profileCacheKey;
    setState(() {
      _busy = true;
      _progress = null;
      _status = null;
    });
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['zip', 'json', 'csv'],
      );
      if (!mounted || file == null) return;
      setState(() => _status = 'Reading export…');
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (profile != BackendApi.profileCacheKey)
        throw const ImportProfileChanged();
      setState(() => _status = 'Checking your library…');
      final report = await LibraryImport.importFile(
        name: file.name,
        bytes: bytes,
        source: _source,
        onProgress: (processed, total) {
          if (!mounted) return;
          setState(() {
            _progress = total == null || total <= 0
                ? null
                : (processed / total).clamp(0.0, 1.0);
            _status = total == null
                ? 'Processed $processed entries'
                : processed >= total
                ? 'Refreshing your library…'
                : 'Importing $processed of $total';
          });
        },
      );
      if (mounted) setState(() => _status = report.summary);
    } catch (error) {
      if (mounted) setState(() => _status = importErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PetalCard(
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Basic(
              leading: Icon(
                LucideIcons.import,
                color: Theme.of(context).colorScheme.primary,
              ),
              leadingAlignment: Alignment.center,
              title: Text('Import library'),
              subtitle: Text(
                'Choose a ZIP, JSON or CSV export. Petal skips titles already in your library.',
              ),
            ),
            PetalPicker<ImportSource>(
              title: 'Import source',
              value: _source,
              options: const {
                ImportSource.auto: 'Auto detect',
                ImportSource.trakt: 'Trakt',
                ImportSource.letterboxd: 'Letterboxd',
                ImportSource.simkl: 'Simkl',
                ImportSource.generic: 'Generic JSON',
              },
              onChanged: _busy
                  ? null
                  : (source) => setState(() => _source = source),
            ),
            PetalButton.primary(
              onPressed: _busy ? null : _pick,
              child: Text(_busy ? 'Importing…' : 'Choose export file'),
            ),
            if (_busy && _status != null)
              LinearProgressIndicator(value: _progress),
            if (_status != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  _status!,
                  style: const TextStyle(fontSize: 14, height: 1.4),
                ),
              ),
          ],
        ),
      ),
    );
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
    'The library check timed out. Nothing was imported. Check your connection and try again.',
  DioException() =>
    'Couldn’t check your library. Try again when you’re connected.',
  FormatException() =>
    'Couldn’t read this export. Check the file format and import source.',
  _ => 'Couldn’t finish the import. Check your library before trying again.',
};
