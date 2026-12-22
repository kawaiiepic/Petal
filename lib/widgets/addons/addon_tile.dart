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
    this.description,
    this.builtIn = false,
    this.features = const [],
    this.actionLabel,
    this.onAction,
  });
  final String name;
  final String? logo, actionLabel, description;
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
        tooltip: (_) => Text(label, style: const TextStyle(fontSize: 14)),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  Text(
                    widget.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (widget.description != null)
                    Text(
                      widget.description!,
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.mutedForeground,
                      ),
                    ),
                ],
              ),
            ),
            if (widget.features.isNotEmpty)
              _iconAction(
                LucideIcons.slidersHorizontal,
                'Features for ${widget.name}',
                () => setState(() => _expanded = !_expanded),
              ),
            if (_saving)
              const Padding(
                padding: EdgeInsets.all(10),
                child: PetalActivityIndicator(),
              )
            else if (widget.onAction != null)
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
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
          ],
        ),
        if (_expanded)
          for (final feature in widget.features)
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    width: .5,
                    color: Theme.of(context).colorScheme.mutedForeground
                        .withValues(alpha: .2),
                  ),
                ),
              ),
              child: Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: PetalButton.ghost(
                      alignment: Alignment.centerLeft,
                      onPressed: _saving
                          ? null
                          : () => _save(() => feature.change(!feature.enabled)),
                      child: Text(
                        feature.label,
                        style: TextStyle(
                          fontSize: 15,
                          color: Theme.of(context).colorScheme.foreground,
                        ),
                      ),
                    ),
                  ),
                  Semantics(
                    label: feature.label,
                    child: PetalSwitch(
                      value: feature.enabled,
                      onChanged: _saving
                          ? null
                          : (value) => _save(() => feature.change(value)),
                    ),
                  ),
                ],
              ),
            ),
        if (_error != null) Text(_error!, style: const TextStyle(fontSize: 14)),
      ],
    ),
  );
}
