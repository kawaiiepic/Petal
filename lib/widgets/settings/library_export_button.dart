import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/api/backend/library_api.dart';
import 'package:petal/api/library_status.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class LibraryExportButton extends StatefulWidget {
  const LibraryExportButton({super.key});
  @override
  State<LibraryExportButton> createState() => _LibraryExportButtonState();
}

class _LibraryExportButtonState extends State<LibraryExportButton> {
  bool _busy = false;
  Future<void> _save() async {
    final profile = BackendApi.profileCacheKey;
    if (_busy || profile == null) return;
    setState(() => _busy = true);
    try {
      final (rows, history) = await (
        LibraryApi.fetch(force: true),
        BackendApi.watchHistory(),
      ).wait;
      if (!mounted || profile != BackendApi.profileCacheKey) return;
      final data = jsonEncode({
        'format': 'petal-library-v1',
        'exported_at': DateTime.now().toUtc().toIso8601String(),
        'library': [
          for (final row in rows)
            {
              for (final key in [
                'tmdb_id',
                'media_type',
                'watchlisted',
                'rating',
              ])
                key: row[key],
            },
        ],
        'history': history.map(historyJson).toList(),
        'local_status': LibraryStatuses.values.value.map(
          (key, v) => MapEntry(key, v.name),
        ),
      });
      final file = await FilePicker.saveFile(
        dialogTitle: 'Export library and watch history',
        fileName: 'Petal-library.json',
        mimeType: 'application/json',
        bytes: utf8.encode(data),
      );
      if (mounted && file != null)
        showToast(
          context: context,
          builder: (_, _) => const Text('Library exported'),
        );
    } catch (_) {
      if (mounted)
        showToast(
          context: context,
          builder: (_, _) => const Text(
            'Could not export library. Check your connection and try again.',
          ),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PetalButton.outline(
    onPressed: _busy || BackendApi.profileCacheKey == null ? null : _save,
    child: Text(
      _busy ? 'Exporting…' : 'Export library and watch history (JSON)',
    ),
  );
}
