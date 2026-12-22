import 'package:flutter/cupertino.dart' as ios;
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:flutter/foundation.dart';
import 'package:petal/models/package_license.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class OpenSourceLicensesPage extends StatefulWidget {
  const OpenSourceLicensesPage({
    super.key,
    required this.applicationName,
    required this.applicationVersion,
  });

  final String applicationName;
  final String applicationVersion;

  @override
  State<OpenSourceLicensesPage> createState() => _OpenSourceLicensesPageState();
}

class _OpenSourceLicensesPageState extends State<OpenSourceLicensesPage> {
  late Future<List<PackageLicense>> _licenses = _load();
  final _filter = TextEditingController();

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  Future<List<PackageLicense>> _load() async {
    final byName = <String, PackageLicense>{};
    await for (final entry in LicenseRegistry.licenses) {
      final text = entry.paragraphs
          .map((paragraph) => paragraph.text)
          .join('\n\n');
      for (final package in entry.packages) {
        byName
            .putIfAbsent(package, () => PackageLicense(package))
            .texts
            .add(text);
      }
    }

    final packages = byName.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return packages;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      headers: [
        PetalNavigationBar(
          title: const Text('Open Source Licenses'),
          dismissible: true,
        ),
      ],
      child: FutureBuilder<List<PackageLicense>>(
        future: _licenses,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: PetalButton.outline(
                onPressed: () => setState(() => _licenses = _load()),
                child: const Text('Retry loading licenses'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: PetalActivityIndicator());
          }

          final packages = snapshot.data!;
          final version = widget.applicationVersion.isEmpty
              ? ''
              : ' ${widget.applicationVersion}';

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: PetalTextField(
                  controller: _filter,
                  placeholder: const Text('Search packages'),
                ),
              ),
              Expanded(
                child: ValueListenableBuilder(
                  valueListenable: _filter,
                  builder: (context, value, _) {
                    final query = value.text.trim().toLowerCase();
                    final results = packages
                        .where((p) => p.name.toLowerCase().contains(query))
                        .toList();
                    return ListView.builder(
                      key: ValueKey(query),
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                      itemCount: results.length + 1,
                      itemBuilder: (context, index) {
                        if (index == 0)
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              results.isEmpty
                                  ? 'No matching packages'
                                  : '${widget.applicationName}$version · ${results.length} ${results.length == 1 ? 'package' : 'packages'}',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .mutedForeground,
                              ),
                            ),
                          );
                        final package = results[index - 1];
                        return ios.CupertinoExpansionTile(
                          key: ValueKey(package.name),
                          title: Text(package.name),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: SelectableText(package.texts.join('\n\n')),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
