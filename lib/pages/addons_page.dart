import 'package:petal/api/builtin_addons.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/api/api_cache.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/addon.dart';
import 'package:petal/api/home_layout.dart';
import 'package:petal/api/petal_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:petal/widgets/addons/addon_tile.dart';
import 'package:petal/widgets/back_button.dart';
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

  void _reloadAddons() {
    setState(() {
      _addonsFuture = ApiCache.getAddons();
    });
  }

  Widget _sectionTitle(String title) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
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
          child: const Text('Retry installed widgets'),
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
    return Scaffold(
      headers: [
        AppBar(title: const Text('Addons'), leading: [BackButton()]),
      ],
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 24,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                _sectionTitle('Addon URL'),
                TextField(
                  controller: _textController,
                  hintText: 'https://example.com (full manifest url)',
                  features: [
                    InputFeature.leading(
                      StatedWidget.builder(
                        builder: (context, states) {
                          if (states.hovered) {
                            return const Icon(LucideIcons.shapes);
                          } else {
                            return const Icon(LucideIcons.shapes)
                                .iconMutedForeground();
                          }
                        },
                      ),
                      visibility: InputFeatureVisibility.textEmpty,
                    ),
                    InputFeature.trailing(
                      IconButton(
                        variance: ButtonVariance.text,
                        density: ButtonDensity.iconDense,
                        icon: const Icon(LucideIcons.plus),
                        onPressed: () async {
                          final url = _textController.text.trim();
                          if (url.isEmpty) return;

                          await BackendApi.addUserAddon(url, false);

                          if (!mounted) return;
                          _textController.clear();
                          _reloadAddons();
                        },
                      ),
                    ),
                    InputFeature.clear(
                      visibility:
                          (InputFeatureVisibility.textNotEmpty &
                              InputFeatureVisibility.focused) |
                          (InputFeatureVisibility.textNotEmpty &
                              InputFeatureVisibility.hovered),
                    ),
                  ],
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                _sectionTitle('Installed widgets'),
                ListenableBuilder(
                  listenable: HomeLayout.instance,
                  builder: (context, _) => AddonTile(
                    name: 'Petal Catalog',
                    onBrowse: () => context.push('/petal-catalog'),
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
                          _sectionTitle('Recommended widgets'),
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
