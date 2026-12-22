import 'package:file_picker/file_picker.dart';
import 'package:petal/api/library_import_session.dart';
import 'package:petal/models/imports/import_source.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

export 'package:petal/api/library_import_session.dart' show importErrorMessage;

class LibraryImportCard extends StatelessWidget {
  const LibraryImportCard({super.key, this.session, this.showHeading = true});

  final LibraryImportSession? session;
  final bool showHeading;

  static String _instructions(ImportSource source) => switch (source) {
    ImportSource.auto =>
      'Choose a ZIP, JSON or CSV export from Trakt, Letterboxd or Simkl.',
    ImportSource.trakt => 'Choose a Trakt ZIP or a JSON file for your history, watchlist or ratings.',
    ImportSource.letterboxd => 'Choose a Letterboxd ZIP or a CSV file for watched films, ratings or your watchlist.',
    ImportSource.simkl =>
      'Choose a Simkl JSON export with your movies and shows.',
    ImportSource.generic => 'Choose a JSON list of titles with TMDB IDs.',
  };

  static Future<LibraryExport?> _pick() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['zip', 'json', 'csv'],
    );
    if (file == null) return null;
    return (name: file.name, read: file.readAsBytes);
  }

  @override
  Widget build(BuildContext context) {
    final task = session ?? LibraryImportSession.shared;
    final colors = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: task,
      builder: (context, _) {
        final report = task.report;
        final pending = report?.refreshPending == true;
        final message = task.status ?? report?.summary;
        return PetalCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              if (showHeading)
                Row(
                  spacing: 10,
                  children: [
                    Icon(LucideIcons.import, size: 21, color: colors.primary),
                    const Expanded(
                      child: Text(
                        'Import library',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                        ),
                      ),
                    ),
                  ],
                ),
              if (!task.busy && message == null) ...[
                Text(
                  '${_instructions(task.source)} Petal skips titles already in your library.',
                  style: TextStyle(
                    color: colors.mutedForeground,
                    fontSize: 15,
                    height: 1.35,
                  ),
                ),
                Semantics(
                  label: 'Import source',
                  child: PetalPicker<ImportSource>(
                    title: 'Import source',
                    value: task.source,
                    options: const {
                      ImportSource.auto: 'Auto detect',
                      ImportSource.trakt: 'Trakt',
                      ImportSource.letterboxd: 'Letterboxd',
                      ImportSource.simkl: 'Simkl',
                      ImportSource.generic: 'Generic JSON',
                    },
                    onChanged: task.selectSource,
                  ),
                ),
                PetalButton.primary(
                  leading: const Icon(LucideIcons.folderOpen, size: 18),
                  onPressed: () => task.start(_pick),
                  child: const Text('Choose export file'),
                ),
              ] else ...[
                if (task.busy && task.progress != null)
                  LinearProgressIndicator(value: task.progress),
                Semantics(
                  liveRegion: true,
                  child: Row(
                    spacing: 10,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (task.busy)
                        PetalActivityIndicator(size: 20, color: colors.primary)
                      else
                        Icon(
                          report == null || report.needsReview
                              ? LucideIcons.circleAlert
                              : LucideIcons.circleCheck,
                          size: 20,
                          color: colors.primary,
                        ),
                      Expanded(
                        child: Text(
                          message ?? 'Choosing export…',
                          style: const TextStyle(fontSize: 15, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!task.busy) ...[
                  if (task.retryName case final name?)
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.mutedForeground,
                        fontSize: 14,
                      ),
                    ),
                  if (task.canRetry || pending)
                    PetalButton.primary(
                      leading: const Icon(LucideIcons.refreshCw, size: 17),
                      onPressed: pending ? task.refresh : task.retry,
                      child: Text(pending ? 'Refresh library' : 'Retry import'),
                    ),
                  PetalButton.outline(
                    onPressed: task.clear,
                    child: Text(
                      report == null ? 'Change file or source' : 'Done',
                    ),
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}
