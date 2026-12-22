import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class EmptyCollectionRow extends StatelessWidget {
  final String text;
  const EmptyCollectionRow({required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: Text(
        text,
        style: TextStyle(fontSize: 15, height: 1.35, color: Theme.of(context).colorScheme.mutedForeground),
      ),
    );
  }
}
