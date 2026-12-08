import 'package:petal/widgets/ios/ios_controls.dart';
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
    this.builtIn = false,
    this.features = const [],
    this.actionLabel,
    this.onAction,
  });
  final String name;
  final String? logo, actionLabel;
  final bool builtIn;
  final List<AddonFeature> features;
  final Future<void> Function()? onAction;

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

  Widget _iconAction(IconData icon, String label, VoidCallback? onPressed) =>
      Tooltip(
        tooltip: (_) => Text(label, style: const TextStyle(fontSize: 11)),
        child: PetalIconButton(
          onPressed: onPressed,
          icon: Icon(icon, size: 17, semanticLabel: label),
        ),
      );

  @override
  Widget build(BuildContext context) => PetalCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (widget.builtIn)
              const AddonLogo.petal()
            else if (widget.logo?.isNotEmpty == true)
              AddonLogo(logo: widget.logo)
            else
              const Icon(LucideIcons.puzzle),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                widget.name,
                style: const TextStyle(fontSize: 12),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (widget.features.isNotEmpty)
              _iconAction(
                LucideIcons.slidersHorizontal,
                'Features for ${widget.name}',
                () => setState(() => _expanded = !_expanded),
              ),
            if (widget.onAction != null)
              if (widget.actionLabel == 'Remove')
                _iconAction(
                  LucideIcons.trash2,
                  'Remove ${widget.name}',
                  _saving ? null : () => _save(widget.onAction!),
                )
              else
                PetalButton.ghost(
                  onPressed: _saving ? null : () => _save(widget.onAction!),
                  child: Text(
                    widget.actionLabel!,
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
          ],
        ),
        if (_expanded)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final feature in widget.features)
                Semantics(
                  toggled: feature.enabled,
                  child: PetalButton.secondary(
                    leading: Icon(
                      feature.enabled ? LucideIcons.check : LucideIcons.minus,
                      size: 12,
                    ),
                    onPressed: _saving
                        ? null
                        : () => _save(() => feature.change(!feature.enabled)),
                    child: Text(
                      feature.label,
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ),
            ],
          ),
        if (_error != null) Text(_error!, style: const TextStyle(fontSize: 11)),
      ],
    ),
  );
}
