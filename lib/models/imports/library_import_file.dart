import 'dart:typed_data';

import 'package:petal/models/imports/import_source.dart';

class LibraryImportFile {
  const LibraryImportFile({
    required this.name,
    required this.bytes,
    required this.count,
    required this.source,
  });

  final String name;
  final Uint8List bytes;
  final int count;
  final ImportSource source;
}
