import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/library_import_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class TraktImportPage extends StatelessWidget {
  const TraktImportPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      headers: [
        PetalNavigationBar(
          dismissible: true,
          title: Text('Import library'),
        ),
      ],
      child: SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: LibraryImportCard(showHeading: false),
          ),
        ),
      ),
    );
  }
}
