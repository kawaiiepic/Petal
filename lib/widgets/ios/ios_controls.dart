import 'package:go_router/go_router.dart' show GoRouter;
// Liquid Glass controls with Petal's existing adaptive colors.
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart' as ios;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/theme/app_theme.dart';
import 'package:petal/widgets/ios/petal_action_menu.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart' as sh;

enum _Variant { primary, outline, ghost, card, destructive, secondary }

class PetalButton extends ios.StatelessWidget {
  final ios.VoidCallback? onPressed;
  final ios.Widget child;
  final ios.Widget? leading;
  final ios.Widget? trailing;
  final ios.AlignmentGeometry alignment;
  final _Variant _variant;

  const PetalButton.primary({
    super.key,
    required this.child,
    this.onPressed,
    this.leading,
    this.trailing,
    this.alignment = ios.Alignment.center,
  }) : _variant = _Variant.primary;
  const PetalButton.outline({
    super.key,
    required this.child,
    this.onPressed,
    this.leading,
    this.trailing,
    this.alignment = ios.Alignment.center,
  }) : _variant = _Variant.outline;
  const PetalButton.ghost({
    super.key,
    required this.child,
    this.onPressed,
    this.leading,
    this.trailing,
    this.alignment = ios.Alignment.center,
  }) : _variant = _Variant.ghost;
  const PetalButton.text({
    super.key,
    required this.child,
    this.onPressed,
    this.leading,
    this.trailing,
    this.alignment = ios.Alignment.center,
  }) : _variant = _Variant.ghost;
  const PetalButton.link({
    super.key,
    required this.child,
    this.onPressed,
    this.leading,
    this.trailing,
    this.alignment = ios.Alignment.center,
  }) : _variant = _Variant.ghost;
  const PetalButton.card({
    super.key,
    required this.child,
    this.onPressed,
    this.leading,
    this.trailing,
    this.alignment = ios.Alignment.centerLeft,
  }) : _variant = _Variant.card;
  const PetalButton.secondary({
    super.key,
    required this.child,
    this.onPressed,
    this.leading,
    this.trailing,
    this.alignment = ios.Alignment.center,
  }) : _variant = _Variant.secondary;
  const PetalButton.destructive({
    super.key,
    required this.child,
    this.onPressed,
    this.leading,
    this.trailing,
    this.alignment = ios.Alignment.center,
  }) : _variant = _Variant.destructive;

  @override
  ios.Widget build(ios.BuildContext context) {
    final colors = sh.Theme.of(context).colorScheme;
    final filled =
        _variant == _Variant.primary || _variant == _Variant.destructive;
    final foreground = _variant == _Variant.destructive
        ? (colors.destructive.computeLuminance() > .179
              ? ios.CupertinoColors.black
              : ios.CupertinoColors.white)
        : filled
        ? colors.primaryForeground
        : _variant == _Variant.ghost
        ? colors.primary
        : colors.foreground;
    final tint = _variant == _Variant.ghost
        ? ios.Color.lerp(foreground, colors.foreground, .32)!
        : foreground;
    final content = leading == null && trailing == null
        ? child
        : ios.Row(
            mainAxisSize: ios.MainAxisSize.min,
            children: [
              if (leading != null) ...[leading!, const ios.SizedBox(width: 10)],
              if (_variant == _Variant.card)
                ios.Expanded(child: child)
              else
                ios.Flexible(child: child),
              if (trailing != null) ...[
                const ios.SizedBox(width: 10),
                trailing!,
              ],
            ],
          );
    final radius = _variant == _Variant.card ? 16.0 : 22.0;
    return glass.GlassButton.custom(
      onTap: onPressed ?? () {},
      enabled: onPressed != null,
      useOwnLayer: true,
      shape: glass.LiquidRoundedRectangle(borderRadius: radius),
      style: filled
          ? glass.GlassButtonStyle.filled
          : _variant == _Variant.ghost
          ? glass.GlassButtonStyle.transparent
          : glass.GlassButtonStyle.filled,
      surfaceStyle: filled
          ? glass.GlassSurfaceStyle.solid
          : glass.GlassSurfaceStyle.glass,
      color: _variant == _Variant.destructive
          ? colors.destructive
          : filled
          ? colors.primary
          : null,
      alignment: alignment,
      stretch: 0.15,
      child: ios.Padding(
        padding: const ios.EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: ios.DefaultTextStyle.merge(
          style: ios.TextStyle(
            color: onPressed == null && _variant != _Variant.card
                ? colors.mutedForeground
                : tint,
            fontSize: 15,
            fontWeight: ios.FontWeight.w500,
          ),
          child: ios.IconTheme.merge(
            data: ios.IconThemeData(
              color: onPressed == null ? colors.mutedForeground : tint,
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}

class PetalTextField extends ios.StatefulWidget {
  final ios.TextEditingController? controller;
  final ios.Widget? placeholder;
  final ios.IconData? prefixIcon;
  final ios.ValueChanged<String>? onChanged;
  final ios.ValueChanged<String>? onSubmitted;
  final ios.VoidCallback? onEditingComplete;
  final bool obscureText;
  final bool autofocus;
  final bool enabled;
  final int? maxLines;
  final int? maxLength;
  final ios.TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final ios.FocusNode? focusNode;
  final ios.TextInputAction? textInputAction;
  final ios.TextStyle? style;
  const PetalTextField({
    super.key,
    this.controller,
    this.placeholder,
    this.prefixIcon,
    this.onChanged,
    this.onSubmitted,
    this.onEditingComplete,
    this.obscureText = false,
    this.autofocus = false,
    this.enabled = true,
    this.maxLines = 1,
    this.maxLength,
    this.keyboardType,
    this.focusNode,
    this.textInputAction,
    this.style,
    this.autofillHints,
  });
  @override
  ios.State<PetalTextField> createState() => _PetalTextFieldState();
}

class _PetalTextFieldState extends ios.State<PetalTextField> {
  bool _revealed = false;
  bool _focused = false;

  @override
  void didUpdateWidget(covariant PetalTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.obscureText != widget.obscureText) {
      _revealed = false;
    }
  }

  @override
  ios.Widget build(ios.BuildContext context) {
    final colors = sh.Theme.of(context).colorScheme;
    final hint = widget.placeholder is ios.Text
        ? (widget.placeholder as ios.Text).data
        : null;
    final controller = widget.controller;
    if (controller == null || widget.obscureText)
      return _field(colors, hint, false);
    return ios.ValueListenableBuilder(
      valueListenable: controller,
      builder: (_, value, _) =>
          _field(colors, hint, widget.enabled && value.text.isNotEmpty),
    );
  }

  ios.Widget _field(sh.ColorScheme colors, String? hint, bool canClear) {
    // GlassTextField paints a fixed blue keyboard ring outside its surface.
    // Preserve native text editing and draw the focus cue in Petal's accent.
    final focused = _focused && widget.enabled;
    const radius = ios.BorderRadius.all(ios.Radius.circular(14));
    return ios.Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (value) {
        if (mounted && value != _focused) setState(() => _focused = value);
      },
      child: ios.DecoratedBox(
        position: ios.DecorationPosition.foreground,
        decoration: ios.BoxDecoration(
          borderRadius: radius,
          border: focused
              ? ios.Border.all(color: colors.primary, width: 2)
              : null,
        ),
        child: ios.ClipRRect(
          borderRadius: radius,
          clipBehavior: focused ? ios.Clip.antiAlias : ios.Clip.none,
          child: glass.GlassTextField(
            autofillHints: widget.autofillHints ?? const [],
            controller: widget.controller,
            placeholder: hint,
            prefixIcon: widget.prefixIcon == null
                ? null
                : ios.ExcludeSemantics(
                    child: ios.Icon(
                      widget.prefixIcon,
                      color: colors.mutedForeground,
                      size: 18,
                    ),
                  ),
            onChanged: widget.onChanged,
            onSubmitted: (value) {
              widget.onEditingComplete?.call();
              widget.onSubmitted?.call(value);
            },
            obscureText: widget.obscureText && !_revealed,
            autocorrect:
                !widget.obscureText &&
                widget.autofillHints == null &&
                widget.keyboardType != ios.TextInputType.url &&
                widget.keyboardType != ios.TextInputType.emailAddress,
            enableSuggestions: !widget.obscureText,
            autofocus: widget.autofocus,
            enabled: widget.enabled,
            maxLines: widget.maxLines ?? 1,
            maxLength: widget.maxLength,
            keyboardType: widget.keyboardType,
            focusNode: widget.focusNode,
            textInputAction: widget.textInputAction,
            useOwnLayer: true,
            shape: const glass.LiquidRoundedRectangle(borderRadius: 14),
            suffixIcon: widget.obscureText
                ? ios.Icon(
                    _revealed
                        ? ios.CupertinoIcons.eye_slash
                        : ios.CupertinoIcons.eye,
                    color: colors.mutedForeground,
                    size: 18,
                  )
                : canClear
                ? ios.Icon(
                    ios.CupertinoIcons.clear_circled,
                    color: colors.mutedForeground,
                    size: 18,
                  )
                : null,
            suffixSemanticLabel: widget.obscureText
                ? (_revealed ? 'Hide password' : 'Show password')
                : 'Clear text',
            onSuffixTap: !widget.enabled
                ? null
                : widget.obscureText
                ? () => setState(() => _revealed = !_revealed)
                : canClear
                ? () {
                    widget.controller!.clear();
                    widget.onChanged?.call('');
                  }
                : null,
            padding: ios.EdgeInsets.symmetric(
              horizontal: widget.prefixIcon == null ? 12 : 14,
              vertical: widget.prefixIcon == null ? 11 : 15,
            ),
            textStyle:
                widget.style ??
                ios.TextStyle(
                  color: colors.foreground,
                  fontSize: widget.prefixIcon == null ? 15 : 17,
                ),
            placeholderStyle: ios.TextStyle(
              color: colors.mutedForeground,
              fontSize: widget.prefixIcon == null ? 15 : 17,
            ),
          ),
        ),
      ),
    );
  }
}

class PetalSwitch extends ios.StatelessWidget {
  final bool value;
  final ios.ValueChanged<bool>? onChanged;
  const PetalSwitch({super.key, required this.value, required this.onChanged});
  @override
  ios.Widget build(ios.BuildContext context) => ios.Opacity(
    opacity: onChanged == null ? .5 : 1,
    child: ios.IgnorePointer(
      ignoring: onChanged == null,
      child: glass.GlassSwitch(
        value: value,
        onChanged: onChanged ?? (_) {},
        useOwnLayer: true,
        activeColor: AppTheme.switchOn,
      ),
    ),
  );
}

class PetalActivityIndicator extends ios.StatelessWidget {
  final double size;
  final ios.Color? color;
  final double? value;
  final double? strokeWidth;
  const PetalActivityIndicator({
    super.key,
    this.size = 20,
    this.color,
    this.value,
    this.strokeWidth,
  });
  @override
  ios.Widget build(ios.BuildContext context) =>
      glass.GlassProgressIndicator.circular(
        size: size,
        value: value,
        strokeWidth: strokeWidth ?? 2.5,
        useOwnLayer: true,
        color: color ?? sh.Theme.of(context).colorScheme.mutedForeground,
      );
}

class PetalCard extends ios.StatelessWidget {
  const PetalCard({
    super.key,
    required this.child,
    this.padding = const ios.EdgeInsets.all(12),
  });
  final ios.Widget child;
  final ios.EdgeInsetsGeometry padding;

  @override
  ios.Widget build(ios.BuildContext context) => glass.GlassContainer(
    useOwnLayer: true,
    shape: const glass.LiquidRoundedSuperellipse(borderRadius: 16),
    child: ios.Padding(
      padding: padding,
      child: ios.DefaultTextStyle.merge(
        style: const ios.TextStyle(fontSize: 16, height: 1.3),
        child: child,
      ),
    ),
  );
}

class PetalIconButton extends ios.StatelessWidget {
  const PetalIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
  });
  final ios.Widget icon;
  final ios.VoidCallback? onPressed;

  @override
  ios.Widget build(ios.BuildContext context) => ios.CupertinoButton(
    padding: ios.EdgeInsets.zero,
    onPressed: onPressed,
    child: icon,
  );
}

class PetalCountBadge extends ios.StatelessWidget {
  const PetalCountBadge({super.key, required this.child});
  final ios.Widget child;

  @override
  ios.Widget build(ios.BuildContext context) => ios.DecoratedBox(
    decoration: ios.BoxDecoration(
      color: ios.CupertinoDynamicColor.resolve(
        ios.CupertinoColors.tertiarySystemFill,
        context,
      ),
      borderRadius: ios.BorderRadius.circular(16),
    ),
    child: ios.Padding(
      padding: const ios.EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: ios.DefaultTextStyle.merge(
        style: const ios.TextStyle(fontSize: 13),
        child: child,
      ),
    ),
  );
}

class PetalPicker<T extends Object> extends ios.StatelessWidget {
  const PetalPicker({
    super.key,
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
  });
  final String title;
  final T value;
  final Map<T, String> options;
  final ios.ValueChanged<T>? onChanged;

  @override
  ios.Widget build(ios.BuildContext context) => PetalButton.outline(
    trailing: const ios.Icon(ios.CupertinoIcons.chevron_down, size: 14),
    onPressed: onChanged == null
        ? null
        : () async {
            final selected = await showPetalActionMenu<T>(
              context,
              title: title,
              options: options,
              selected: value,
            );
            if (context.mounted && selected != null) onChanged?.call(selected);
          },
    child: ios.Text(options[value] ?? value.toString()),
  );
}

class PetalNavigationBar extends ios.StatelessWidget {
  const PetalNavigationBar({
    super.key,
    required this.title,
    this.dismissible = false,
    this.trailing,
  }) : assert(!dismissible || trailing == null);
  final ios.Widget? trailing;
  final ios.Widget title;
  final bool dismissible;

  @override
  ios.Widget build(ios.BuildContext context) => ios.CupertinoNavigationBar(
    automaticallyImplyLeading: false,
    transitionBetweenRoutes: false,
    trailing: dismissible
        ? ios.CupertinoButton(
            padding: ios.EdgeInsets.zero,
            onPressed: () {
              final router = GoRouter.maybeOf(context);
              if (router != null && !router.canPop()) {
                router.go('/');
              } else {
                ios.Navigator.of(context).maybePop();
              }
            },
            child: const ios.Text('Done'),
          )
        : trailing,
    border: null,
    backgroundColor: sh.Theme.of(context).colorScheme.background
        .withValues(alpha: .84),
    middle: ios.DefaultTextStyle.merge(
      maxLines: 1,
      overflow: ios.TextOverflow.ellipsis,
      child: title,
    ),
  );
}
