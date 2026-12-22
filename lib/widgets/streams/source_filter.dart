import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/ios/petal_filters.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Keep short provider names one tap away. When the whole set cannot fit,
/// offer every provider by name in the platform picker.
class SourceFilter extends StatelessWidget {
  const SourceFilter({
    super.key,
    required this.providers,
    required this.selected,
    required this.onChanged,
  });

  final Map<String, String> providers;
  final String? selected;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final options = <String?, String>{null: 'All', ...providers};
      final painter = TextPainter(
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      );
      final style = DefaultTextStyle.of(context).style
          .copyWith(fontSize: 14, fontWeight: FontWeight.w600);
      var width = 6.0 * (options.length - 1);
      for (final label in options.values) {
        painter.text = TextSpan(text: label, style: style);
        painter.layout();
        width += painter.width.ceil() + (options.length > 4 ? 20 : 28);
        if (width > bounds.maxWidth) break;
      }
      painter.dispose();
      if (width <= bounds.maxWidth) {
        return PetalFilters<String?>(
          options: options,
          value: selected,
          onChanged: onChanged,
        );
      }
      final ids = options.keys.toList();
      return SizedBox(
        width: double.infinity,
        child: PetalPicker<int>(
          title: 'Filter by add-on',
          value: ids.indexOf(selected),
          options: {
            0: 'All add-ons',
            for (var i = 1; i < ids.length; i++) i: options[ids[i]]!,
          },
          onChanged: (i) => onChanged(ids[i]),
        ),
      );
    },
  );
}
