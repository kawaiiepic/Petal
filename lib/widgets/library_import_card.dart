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

  Future<void> _pick() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['zip', 'json', 'csv'],
    );
    if (!mounted || file == null) return;

    setState(() {
      _busy = true;
      _status = 'Importing ${file.name}…';
    });

    try {
      final bytes = await file.readAsBytes();
      final report = await LibraryImport.importFile(
        name: file.name,
        bytes: bytes,
        source: _source,
        onProgress: (processed, total) {
          if (!mounted) return;
          setState(() {
            if (total != null) {
              _status = 'Importing… ($processed/$total)';
            } else {
              _status = 'Importing… ($processed)';
            }
          });
        },
      );
      if (mounted) setState(() => _status = report.summary);
    } catch (_) {
      if (mounted) setState(() => _status = 'Couldn’t import this file. Check the export format and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PetalCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            const Basic(
              leading: Icon(LucideIcons.import),
              leadingAlignment: Alignment.center,
              title: Text('Import library'),
              subtitle: Text(
                'Trakt, Letterboxd, Simkl, or a generic JSON/CSV. Existing titles are left alone.',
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
            if (_status != null) Semantics(liveRegion: true, child: Text(_status!)),
          ],
        ),
      ),
    );
  }
}
