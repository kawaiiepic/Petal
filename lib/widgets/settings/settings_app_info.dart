import 'dart:convert';

import 'package:package_info_plus/package_info_plus.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/git_stamp/git_stamp.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class SettingsAppInfo extends StatefulWidget {
  const SettingsAppInfo({super.key, required this.info, required this.openUrl});

  final Future<PackageInfo> info;
  final ValueChanged<String> openUrl;

  @override
  State<SettingsAppInfo> createState() => _SettingsAppInfoState();
}

class _SettingsAppInfoState extends State<SettingsAppInfo> {
  static const _repo = 'https://github.com/kawaiiepic/Petal';
  bool _expanded = false;
  Future<dynamic>? _contributors;
  Future<dynamic>? _commit;

  Future<dynamic> _fetch(String path) async {
    try {
      final response = await BackendApi.dio.get(
        'https://api.github.com/repos/kawaiiepic/Petal/$path',
      );
      final data = response.data;
      return data is String ? jsonDecode(data) : data;
    } on Exception {
      // GitHub can be unavailable while local package details still work.
      return null;
    }
  }

  void _toggle() {
    setState(() {
      _expanded = !_expanded;
      if (_expanded) {
        _contributors = _fetch('contributors');
        _commit = _fetch('commits/${GitStamp.buildBranch}');
      }
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      PetalButton.card(
        leading: const Icon(LucideIcons.info),
        trailing: Icon(
          _expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
        ),
        onPressed: _toggle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'About Petal',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            FutureBuilder<PackageInfo>(
              future: widget.info,
              builder: (_, snapshot) {
                final info = snapshot.data;
                if (info == null) {
                  return Text(
                    snapshot.hasError
                        ? 'Version unavailable'
                        : 'Loading version…',
                  );
                }
                return Text(
                  'Version ${info.version} (build ${info.buildNumber})',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.mutedForeground,
                  ),
                );
              },
            ),
          ],
        ),
      ),
      if (_expanded)
        PetalCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Text('Built ${GitStamp.buildDateTime}'),
              FutureBuilder<dynamic>(
                future: _commit,
                builder: (_, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Text('Checking latest commit…');
                  }
                  final data = snapshot.data;
                  final sha = data is Map ? data['sha'] : null;
                  if (sha is! String ||
                      !RegExp(r'^[a-fA-F0-9]{7,64}$').hasMatch(sha)) {
                    return const Text('Latest commit unavailable');
                  }
                  final label = sha == GitStamp.latestCommit?.hash
                      ? 'Up to date'
                      : 'Latest on ${GitStamp.buildBranch}';
                  return PetalButton.link(
                    leading: const Icon(LucideIcons.link2),
                    onPressed: () => widget.openUrl('$_repo/commit/$sha'),
                    child: Text('$label (${sha.substring(0, 7)})'),
                  );
                },
              ),
              const Text(
                'Contributors',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              FutureBuilder<dynamic>(
                future: _contributors,
                builder: (_, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const PetalActivityIndicator();
                  }
                  final data = snapshot.data;
                  final contributors = data is List
                      ? data.whereType<Map>().where(
                          (entry) => entry['login'] is String,
                        )
                      : const <Map>[];
                  if (contributors.isEmpty) {
                    return PetalButton.link(
                      onPressed: () =>
                          widget.openUrl('$_repo/graphs/contributors'),
                      child: const Text('View contributors on GitHub'),
                    );
                  }
                  return Wrap(
                    spacing: 8,
                    children: [
                      for (final entry in contributors)
                        PetalButton.link(
                          onPressed: () => widget.openUrl(
                            '$_repo/commits?author=${Uri.encodeQueryComponent(entry["login"])}',
                          ),
                          leading: entry['avatar_url'] is String
                              ? ClipOval(
                                  child: Image.network(
                                    entry['avatar_url'],
                                    width: 20,
                                    height: 20,
                                    errorBuilder: (_, _, _) =>
                                        const Icon(LucideIcons.user, size: 20),
                                  ),
                                )
                              : null,
                          child: Text(
                            '${entry["login"]} (${entry["contributions"] ?? 0})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
    ],
  );
}
