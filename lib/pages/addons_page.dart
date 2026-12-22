import 'package:petal/widgets/ios/confirm_change.dart';
import 'package:petal/navigation/ios_navigation_dock.dart';
import 'package:petal/api/builtin_addons.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/api/api_cache.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/addon.dart';
import 'package:petal/widgets/library/library_page_frame.dart';
import 'package:petal/widgets/library/library_page_header.dart';
import 'package:petal/api/home_layout.dart';
import 'package:petal/api/petal_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:petal/widgets/addons/addon_tile.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class AddonsPage extends StatefulWidget {
  const AddonsPage({super.key});

  @override
  State<AddonsPage> createState() => _AddonsPageState();
}

class _AddonsPageState extends State<AddonsPage> {
  final _textController = TextEditingController();
  late final _preferences = SharedPreferences.getInstance();
  Future<List<Addon>>? _addonsFuture;

  @override
  void initState() {
    super.initState();
    HomeLayout.instance.load();
    _reloadAddons();
  }

  bool _installing = false;
  String? _installError;

  Future<void> _install() async {
    if (_installing) return;
    final url = _textController.text.trim();
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !{'https', 'http'}.contains(uri.scheme) ||
        uri.host.isEmpty) {
      setState(() => _installError = 'Enter the full add-on manifest URL.');
      return;
    }
    setState(() {
      _installing = true;
      _installError = null;
    });
    try {
      await BackendApi.addUserAddon(url, false);
      if (!mounted) return;
      _textController.clear();
      _reloadAddons();
    } catch (_) {
      if (mounted)
        setState(
          () => _installError =
              'Couldn’t install the add-on. Check the URL and try again.',
        );
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  void _reloadAddons() {
    setState(() {
      _addonsFuture = ApiCache.getAddons();
    });
  }

  Widget _sectionTitle(String title) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        title,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Widget _remoteAddons() => FutureBuilder<List<Addon>>(
    future: _addonsFuture,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return PetalButton.outline(
          onPressed: () {
            ApiCache.refreshAddons();
            _reloadAddons();
          },
          leading: const Icon(LucideIcons.refreshCw, size: 16),
          child: const Text('Retry loading installed add-ons'),
        );
      }
      if (!snapshot.hasData)
        return const Center(child: PetalActivityIndicator());
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          for (final addon in snapshot.requireData)
            AddonTile(
              key: ValueKey(addon.id),
              name:
                  addon.manifest?['name']?.toString() ??
                  Uri.tryParse(addon.manifestUrl)?.host ??
                  addon.id,
              logo: addon.manifest?['logo']?.toString(),
              actionLabel: 'Remove',
              onAction: addon.forced == 1 && !addon.isCinemeta
                  ? null
                  : () async {
                      final owner = BackendApi.authState.id;
                      final remove = await confirmChange(
                        context,
                        title: 'Remove ${addon.manifest?['name'] ?? 'this add-on'}?',
                        message: 'You’ll need the manifest URL to install it again.',
                        confirm: 'Remove',
                      );
                      if (!mounted || !remove || owner != BackendApi.authState.id) return;
                      await BackendApi.deleteUserAddon(addon.id);
                      if (mounted) _reloadAddons();
                    },
              features: [
                for (final resource in addon.resources)
                  (
                    label: resource.name,
                    enabled: addon.enabledResources.contains(resource.name),
                    change: (bool enabled) async {
                      if (enabled) {
                        await BackendApi.addAddonResource(
                          addon.id,
                          resource.name,
                        );
                        addon.enabledResources.add(resource.name);
                      } else {
                        await BackendApi.delAddonResource(
                          addon.id,
                          resource.name,
                        );
                        addon.enabledResources.remove(resource.name);
                      }
                      if (mounted) setState(() {});
                    },
                  ),
              ],
            ),
        ],
      );
    },
  );

  Widget _subtitleTile(BuiltinAddon addon, SharedPreferences prefs) {
    final installed = addon.installed(prefs);
    return AddonTile(
      key: ValueKey(addon),
      name: addon.label,
      description: addon == BuiltinAddon.openSubtitles
          ? 'Find subtitles while you watch.'
          : 'Read dialogue and jump to a line.',
      builtIn: true,
      actionLabel: installed ? 'Remove' : 'Install',
      onAction: () async {
        await addon.setInstalled(prefs, !installed);
        if (mounted) setState(() {});
      },
      features: [
        if (installed)
          (
            label: addon.feature,
            enabled: addon.active(prefs),
            change: (bool value) async {
              await addon.setEnabled(value);
              if (mounted) setState(() {});
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return LibraryPageFrame(
      header: const LibraryPageHeader(
        title: 'Add-ons',
        description: 'Manage sources, subtitles and Home shelves.',
        icon: LucideIcons.puzzle,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + DockClearance.of(context),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 24,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                _sectionTitle('Install from a URL'),
                Row(
                  children: [
                    Expanded(
                      child: PetalTextField(
                        controller: _textController,
                        keyboardType: TextInputType.url,
                        enabled: !_installing,
                        onSubmitted: (_) => _install(),
                        onChanged: (_) {
                          if (_installError != null)
                            setState(() => _installError = null);
                        },
                        placeholder: const Text('Paste a manifest URL'),
                      ),
                    ),
                    if (_installing)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: PetalActivityIndicator(),
                      )
                    else
                      PetalIconButton(
                        icon: Icon(
                          LucideIcons.circlePlus,
                          color: Theme.of(context).colorScheme.primary,
                          semanticLabel: 'Install add-on',
                        ),
                        onPressed: _install,
                      ),
                  ],
                ),
                if (_installError != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _installError!,
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                _sectionTitle('Installed'),
                ListenableBuilder(
                  listenable: HomeLayout.instance,
                  builder: (context, _) => AddonTile(
                    name: 'Petal Catalog',
                    description: 'Choose which shelves appear on Home.',
                    builtIn: true,
                    features: [
                      for (final feed in CatalogFeed.values)
                        (
                          label: feed.label,
                          enabled: !HomeLayout.instance.hidden.contains(
                            feed.id,
                          ),
                          change: (bool value) =>
                              HomeLayout.instance.setVisible(feed.id, value),
                        ),
                    ],
                  ),
                ),
                _remoteAddons(),
                FutureBuilder<SharedPreferences>(
                  future: _preferences,
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) return const SizedBox.shrink();
                    final prefs = snapshot.requireData;
                    final available = BuiltinAddon.values.where(
                      (addon) => !addon.installed(prefs),
                    );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        for (final addon in BuiltinAddon.values.where(
                          (addon) => addon.installed(prefs),
                        ))
                          _subtitleTile(addon, prefs),
                        if (available.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          _sectionTitle('Recommended'),
                          for (final addon in available)
                            _subtitleTile(addon, prefs),
                        ],
                      ],
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
