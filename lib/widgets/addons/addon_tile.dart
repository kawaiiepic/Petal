import 'package:petal/widgets/addons/addon_logo.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

typedef AddonFeature = ({
  String label,
  bool enabled,
  Future<void> Function(bool) change,
});

class AddonTile extends StatefulWidget {
  const AddonTile({
    super.key,
    required this.name,
    this.logo,
    this.features = const [],
    this.actionLabel,
    this.onAction,
    this.onBrowse,
  });
  final String name;
  final String? logo, actionLabel;
  final List<AddonFeature> features;
  final Future<void> Function()? onAction;
  final VoidCallback? onBrowse;

  @override
  State<AddonTile> createState() => _AddonTileState();
}

class _AddonTileState extends State<AddonTile> {
  bool _expanded = false, _saving = false;
  String? _error;

  Future<void> _save(Future<void> Function() change) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await change();
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not save. Try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (widget.logo?.isNotEmpty == true)
              AddonLogo(logo: widget.logo)
            else
              const Icon(LucideIcons.puzzle),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                widget.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (widget.onBrowse != null)
              Button.ghost(
                onPressed: widget.onBrowse,
                child: const Text('Browse'),
              ),
            if (widget.features.isNotEmpty)
              Button.ghost(
                onPressed: () => setState(() => _expanded = !_expanded),
                child: const Text('Features'),
              ),
            if (widget.onAction != null)
              Button.ghost(
                onPressed: _saving ? null : () => _save(widget.onAction!),
                child: Text(widget.actionLabel!),
              ),
          ],
        ),
        if (_expanded)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final feature in widget.features)
                Toggle(
                  value: feature.enabled,
                  style: ButtonStyle.primary(density: ButtonDensity.dense),
                  onChanged: _saving
                      ? null
                      : (v) => _save(() => feature.change(v)),
                  child: Text(feature.label),
                ),
            ],
          ),
        if (_error != null) Text(_error!),
      ],
    ),
  );
}
