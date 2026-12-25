import 'package:flutter/widgets.dart';
import 'package:petal/api/collection_metadata.dart';
import 'package:petal/models/media_type.dart';

class TitleMetadataBuilder extends StatefulWidget {
  final int tmdbId;
  final MediaType type;
  final AsyncWidgetBuilder<Object> builder;

  const TitleMetadataBuilder({
    super.key,
    required this.tmdbId,
    required this.type,
    required this.builder,
  });

  @override
  State<TitleMetadataBuilder> createState() => _TitleMetadataBuilderState();
}

class _TitleMetadataBuilderState extends State<TitleMetadataBuilder> {
  late Future<Object> _metadata = _load();

  Future<Object> _load() => CollectionMetadata.get(widget.tmdbId, widget.type);

  @override
  void didUpdateWidget(TitleMetadataBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tmdbId != widget.tmdbId || oldWidget.type != widget.type) {
      _metadata = _load();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Object>(
    key: ValueKey((widget.type, widget.tmdbId)),
    initialData: CollectionMetadata.peek(widget.tmdbId, widget.type),
    future: _metadata,
    builder: widget.builder,
  );
}
