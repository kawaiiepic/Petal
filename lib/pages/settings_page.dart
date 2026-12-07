import 'package:petal/api/device_release_alerts.dart';
import 'package:petal/api/release_notifications.dart';
import 'package:petal/api/upcoming_releases.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/widgets/settings/offline_sync_card.dart';
import 'package:petal/widgets/settings/discord_link_card.dart';
import 'package:petal/widgets/settings/playback_preferences_card.dart';

import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/query_proxy.dart';
import 'package:petal/git_stamp/git_stamp.dart';
import 'package:petal/theme/app_theme.dart';
import 'package:petal/widgets/back_button.dart';
import 'package:petal/widgets/library_import_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

enum SettingsCategory {
  appearance('General', 'Theme, Home layout and Discord', '/settings/appearance', LucideIcons.lightbulb),
  playback('Playback', 'Player, audio and subtitles', '/settings/playback', LucideIcons.play),
  library('Library & Downloads', 'History, imports and offline storage', '/settings/library', LucideIcons.library),
  storage('Downloads & Storage', 'Offline sync and image cache', '/settings/storage', LucideIcons.refreshCcwDot),
  network('Advanced', 'Network settings', '/settings/network', LucideIcons.globe);

  const SettingsCategory(this.title, this.description, this.path, this.icon);
  final String title;
  final String description;
  final String path;
  final IconData icon;
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, this.category});
  final SettingsCategory? category;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const _playerPrefsKey = 'external_player';

  String selectedPlayer = "Disabled";
  late final Future<PackageInfo> _packageInfo;
  late final Future<Response<dynamic>> _contributors;
  late final Future<Response<dynamic>> _latestRemoteCommit;
  late final TextEditingController _proxyUrlController;

  @override
  void initState() {
    super.initState();
    BackendApi.authState.addListener(_authChanged);
    if (widget.category == null) {
      _packageInfo = PackageInfo.fromPlatform();
      _contributors = BackendApi.dio.get(
        'https://api.github.com/repos/kawaiiepic/Petal/contributors',
      );
      _latestRemoteCommit = BackendApi.dio.get(
        'https://api.github.com/repos/kawaiiepic/Petal/commits/${GitStamp.buildBranch}',
      );
    } else if (widget.category == SettingsCategory.network) {
      _proxyUrlController = TextEditingController(text: QueryProxy.url.value);
      QueryProxy.url.addListener(_syncProxyField);
    } else if (widget.category == SettingsCategory.playback) {
      _loadSelectedPlayer();
    }
  }

  Widget _deviceAlerts(String profile) => FutureBuilder<bool>(
    key: ValueKey('device-alerts:$profile'), future: DeviceReleaseAlerts.enabled(profile),
    builder: (context, snapshot) => Card(child: Basic(
      title: const Text('Device release notifications'),
      subtitle: const Text('Notify me at 9 AM on scheduled release days, even when Petal is closed.'),
      trailing: PetalSwitch(value: snapshot.data ?? false,
        onChanged: !snapshot.hasData ? null : (value) async {
          final granted = await DeviceReleaseAlerts.setEnabled(profile, value);
          if (!mounted) return;
          setState(() {});
          if (!granted) {
            showToast(context: context, builder: (_, _) => const Text('Allow Petal notifications in device settings.'));
          } else if (value) {
            UpcomingReleases.fetch().ignore();
          }
        }),
    )),
  );

  void _authChanged() {
    if (mounted) setState(() {});
  }

  void _syncProxyField() {
    if (_proxyUrlController.text != QueryProxy.url.value) {
      _proxyUrlController.text = QueryProxy.url.value;
    }
  }

  List<dynamic> _asList(dynamic data) {
    if (data is List) return data;
    if (data is String) return jsonDecode(data) as List<dynamic>;
    return const [];
  }

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is String) return jsonDecode(data) as Map<String, dynamic>;
    return <String, dynamic>{};
  }

  Future<void> _loadSelectedPlayer() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_playerPrefsKey);
    if (stored != null && mounted) {
      setState(() => selectedPlayer = stored);
    }
  }

  Future<void> _setSelectedPlayer(String value) async {
    setState(() => selectedPlayer = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_playerPrefsKey, value);
  }

  void _launchUrl(String url) async {
    final uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw 'Could not launch $url';
    }
  }

  Future<void> _clearImageCache() async {
    await DefaultCacheManager().emptyCache();
    if (!mounted) return;
  }

  @override
  void dispose() {
    BackendApi.authState.removeListener(_authChanged);
    if (widget.category == SettingsCategory.network) {
      QueryProxy.url.removeListener(_syncProxyField);
      _proxyUrlController.dispose();
    }
    super.dispose();
  }

  Widget _categoryLink({
    required String title,
    required String description,
    required IconData icon,
    required String path,
  }) => PetalButton.card(
    key: ValueKey('settings-category:$path'),
    leading: Icon(icon),
    trailing: const Icon(LucideIcons.chevronRight),
    onPressed: () => context.push(path),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        Text(description),
      ],
    ),
  );

  List<Widget> _mainSettings() => [
            glass.GlassContainer(
              key: const ValueKey('settings-app-info'),
              useOwnLayer: true,
              shape: const glass.LiquidRoundedSuperellipse(borderRadius: 16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  const Row(
                    spacing: 10,
                    children: [
                      Icon(LucideIcons.info),
                      Text('App Info', style: TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ),
                  FutureBuilder<PackageInfo>(
                future: _packageInfo,
                builder: (context, infoSnapshot) {
                  if (infoSnapshot.hasError) {
                    return const Text("Couldn't load app info");
                  }

                  switch (infoSnapshot.connectionState) {
                    case ConnectionState.active:
                    case ConnectionState.done:
                      {
                        final data = infoSnapshot.data;
                        if (data == null)
                          return const Text("Couldn't load app info");

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: 2,
                          children: [
                            Text("App: ${data.appName}"),
                            Text(
                              "Version: ${data.version}+${data.buildNumber}",
                            ),
                            FutureBuilder<Response<dynamic>>(
                              future: _contributors,
                              builder: (context, snapshot) {
                                if (snapshot.hasError) {
                                  return const Text(
                                    "Couldn't load contributors",
                                  );
                                }
                                if (!snapshot.hasData) {
                                  return const SizedBox.shrink();
                                }

                                final response = snapshot.data!;
                                if (response.statusCode != 200) {
                                  return const Text(
                                    "Couldn't load contributors",
                                  );
                                }

                                final List<dynamic> contributorsJson = _asList(
                                  response.data,
                                );

                                final List<Widget>
                                contributorChips = contributorsJson
                                    .map(
                                      (entry) => PetalButton.link(
                                        onPressed: () => _launchUrl(
                                          "https://github.com/kawaiiepic/Petal/commits?author=${entry["login"]}",
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          spacing: 8,
                                          children: [
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadiusGeometry.circular(
                                                    20,
                                                  ),
                                              child: Image.network(
                                                entry['avatar_url'],
                                                width: 20,
                                                height: 20,
                                              ),
                                            ),
                                            Text(entry["login"]),
                                            Text("(${entry["contributions"]})"),
                                          ],
                                        ),
                                      ),
                                    )
                                    .toList();

                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: 8,
                                  children: [
                                    const Text("Contributors: "),
                                    Wrap(
                                      spacing: 8,
                                      children: contributorChips,
                                    ),
                                  ],
                                );
                              },
                            ),
                            FutureBuilder<Response<dynamic>>(
                              future: _latestRemoteCommit,
                              builder: (context, snapshot) {
                                if (snapshot.connectionState !=
                                    ConnectionState.done) {
                                  return const Text("Checking latest commit…");
                                }
                                if (snapshot.hasError ||
                                    snapshot.data?.statusCode != 200) {
                                  return const Text(
                                    "Couldn't check latest commit",
                                  );
                                }

                                final Map<String, dynamic> commit = _asMap(
                                  snapshot.data!.data,
                                );
                                final String latestSha =
                                    commit['sha'] as String;
                                final bool isUpToDate =
                                    latestSha == GitStamp.latestCommit?.hash;

                                return PetalButton.link(
                                  leading: Icon(LucideIcons.link2),
                                  onPressed: () => _launchUrl(
                                    "https://github.com/kawaiiepic/Petal/commit/$latestSha",
                                  ),
                                  child: Text(
                                    isUpToDate
                                        ? "Up to date (${latestSha.substring(0, 7)})"
                                        : "Latest on ${GitStamp.buildBranch}: ${latestSha.substring(0, 7)} — build is behind",
                                  ),
                                );
                              },
                            ),
                            Text("Build-Time: ${GitStamp.buildDateTime}"),
                          ],
                        );
                      }
                    case _:
                      return const Text('Loading app info…');
                  }
                },
                  ),
                ],
              ),
              ),
            ),
    for (final category in const [
      SettingsCategory.appearance,
      SettingsCategory.playback,
      SettingsCategory.library,
      SettingsCategory.network,
    ])
      _categoryLink(
        title: category.title,
        description: category.description,
        icon: category.icon,
        path: category.path,
      ),
    if (BackendApi.authState.isAdmin)
      _categoryLink(
        title: 'Administration',
        description: 'Accounts and registration invitations',
        icon: LucideIcons.lock,
        path: '/settings/admin',
      ),
    Divider(),
            PetalButton.card(
              leading: const Icon(LucideIcons.newspaper),
              trailing: Icon(LucideIcons.link2),
              onPressed: () =>
                  _launchUrl("https://github.com/kawaiiepic/Petal/releases"),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("What's New"),
                  const Text("View the changelog on GitHub"),
                ],
              ),
            ),

            PetalButton.card(
              leading: const Icon(LucideIcons.bug),
              trailing: Icon(LucideIcons.link2),
              onPressed: () =>
                  _launchUrl("https://github.com/kawaiiepic/Petal/issues/new"),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Report a Problem"),
                  const Text("File an issue or send feedback"),
                ],
              ),
            ),
            PetalButton.card(
              leading: const Icon(LucideIcons.badgeInfo),
              trailing: Icon(LucideIcons.link2),
              onPressed: () async {
                final info = await _packageInfo;
                if (!context.mounted) return;
                final name = Uri.encodeQueryComponent(info.appName);
                final version = Uri.encodeQueryComponent(
                  '${info.version}+${info.buildNumber}',
                );
                context.push('/licenses?name=$name&version=$version');
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Licenses"),
                  const Text("Open source licenses"),
                ],
              ),
            ),

            Divider(),

    glass.GlassContainer(
      useOwnLayer: true,
      shape: const glass.LiquidRoundedSuperellipse(borderRadius: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            const Row(
              spacing: 10,
              children: [
                Icon(LucideIcons.messageSquareWarning),
                Expanded(child: Text('Community', style: TextStyle(fontWeight: FontWeight.w600))),
              ],
            ),
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: PetalButton.secondary(
                    onPressed: () => _launchUrl('https://discord.gg/D6a4p2G7Yn'),
                    leading: const Icon(BootstrapIcons.discord, size: 16),
                    child: const Text('Discord', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
                Expanded(
                  child: PetalButton.secondary(
                    onPressed: () => _launchUrl('https://github.com/kawaiiepic/Petal'),
                    leading: const Icon(LucideIcons.github, size: 16),
                    child: const Text('GitHub', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
    PetalButton.card(
      leading: const Icon(LucideIcons.wallet),
      trailing: const Icon(LucideIcons.link2),
      onPressed: () => _launchUrl('https://github.com/sponsors/kawaiiepic'),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Donate'),
          Text('Support development of the app'),
        ],
      ),
    ),
  ];

  List<Widget> _settingsFor(SettingsCategory category) => switch (category) {
    SettingsCategory.appearance => [
            Card(
              child: ValueListenableBuilder<ThemeMode>(
                valueListenable: AppTheme.mode,
                builder: (context, mode, _) => Basic(
                  leading: const Icon(LucideIcons.lightbulb),
                  leadingAlignment: Alignment.center,
                  title: const Text("Theme"),
                  subtitle: const Text("Choose light, dark, or system"),
                  trailing: Select<ThemeMode>(
                    itemBuilder: (context, item) {
                      return Text(item.name.toUpperCase());
                    },
                    popupConstraints: const BoxConstraints(
                      maxHeight: 300,
                      maxWidth: 200,
                    ),
                    onChanged: (value) {
                      setState(() {
                        if (value == null) return;
                        AppTheme.set(value);
                      });
                    },
                    value: mode,
                    placeholder: const Text('Change theme'),
                    popup: const SelectPopup(
                      items: SelectItemList(
                        children: [
                          SelectItemButton(
                            value: ThemeMode.system,
                            child: Text('System'),
                          ),
                          SelectItemButton(
                            value: ThemeMode.light,
                            child: Text('Light'),
                          ),
                          SelectItemButton(
                            value: ThemeMode.dark,
                            child: Text('Dark'),
                          ),
                        ],
                      ),
                    ).call,
                  ),
                ),
              ),
            ),
      _categoryLink(
        title: 'Customize Home',
        description: 'Sections and layout',
        icon: LucideIcons.library,
        path: '/home-layout',
      ),
    if (BackendApi.profileCacheKey case final String profile)
      FutureBuilder<bool>(
        key: ValueKey('release-alerts:$profile'),
        future: ReleaseNotifications.enabled(profile),
        builder: (context, snapshot) => Card(child: Basic(
          title: const Text('New release notifications'),
          subtitle: const Text('Show an alert in Petal on release day for watchlist movies and new episodes of shows you watch or save.'),
          trailing: PetalSwitch(value: snapshot.data ?? false,
            onChanged: !snapshot.hasData ? null : (value) async {
              await ReleaseNotifications.setEnabled(profile, value);
              if (!mounted) return;
              setState(() {});
              if (value) UpcomingReleases.fetch().ignore();
            }),
        )),
      ),
    if (DeviceReleaseAlerts.supported && BackendApi.profileCacheKey != null)
      _deviceAlerts(BackendApi.profileCacheKey!),
    if (BackendApi.authState.loggedIn)
      DiscordLinkCard(key: ValueKey('discord-link:${BackendApi.authState.id}')),
    ],
    SettingsCategory.playback => [
            Card(
              child: Basic(
                leading: const Icon(LucideIcons.play),
                leadingAlignment: Alignment.center,
                title: const Text("External Player"),
                subtitle: const Text("Choose your preferred player"),
                trailing: Select<String>(
                  itemBuilder: (context, item) {
                    return Text(item);
                  },
                  popupConstraints: const BoxConstraints(
                    maxHeight: 300,
                    maxWidth: 200,
                  ),
                  onChanged: (value) {
                    setState(() {
                      if (value == null) return;
                      _setSelectedPlayer(value);
                    });
                  },
                  value: selectedPlayer,
                  placeholder: const Text('Select a player'),
                  popup: const SelectPopup(
                    items: SelectItemList(
                      children: [
                        SelectItemButton(
                          value: 'Disabled',
                          child: Text('Disabled'),
                        ),
                        SelectItemButton(
                          value: 'Outplayer',
                          child: Text('Outplayer'),
                        ),
                        SelectItemButton(
                          value: 'MX Player',
                          child: Text('MX Player'),
                        ),
                      ],
                    ),
                  ).call,
                ),
              ),
            ),
      const PlaybackPreferencesCard(),
    ],
    SettingsCategory.library => [
      PetalButton.outline(
        onPressed: () => context.push('/history'),
        child: const Text('Manage playback history'),
      ),
      const LibraryImportCard(),
      _categoryLink(
        title: 'Downloads & Storage',
        description: 'Offline sync and image cache',
        icon: LucideIcons.refreshCcwDot,
        path: SettingsCategory.storage.path,
      ),
    ],
    SettingsCategory.storage => [
      const OfflineSyncCard(),
            PetalButton.card(
              leading: const Icon(LucideIcons.refreshCcwDot),
              trailing: const Icon(LucideIcons.chevronRight),
              onPressed: _clearImageCache,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Clear Image Cache"),
                  const Text("Free up space used by cached thumbnails"),
                ],
              ),
            ),
    ],
    SettingsCategory.network => [
            Card(
              child: ValueListenableBuilder<bool>(
                valueListenable: QueryProxy.enabled,
                builder: (context, proxyOn, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Basic(
                      leading: const Icon(LucideIcons.globe),
                      leadingAlignment: Alignment.center,
                      title: const Text("Proxy all queries"),
                      subtitle: const Text(
                        "Send catalog, search, and addon requests through your backend",
                      ),
                      trailing: PetalSwitch(
                        value: proxyOn,
                        onChanged: (value) => QueryProxy.setEnabled(value),
                      ),
                    ),
                    if (proxyOn) ...[
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: TextField(
                          controller: _proxyUrlController,
                          placeholder: Text(QueryProxy.defaultUrl),
                          onSubmitted: QueryProxy.setUrl,
                          onEditingComplete: () =>
                              QueryProxy.setUrl(_proxyUrlController.text),
                          features: const [
                            InputFeature.clear(
                              visibility: InputFeatureVisibility.textNotEmpty,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
    ],
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    headers: [
      AppBar(
        title: Text(widget.category?.title ?? 'Settings & About'),
        leading: [BackButton()],
      ),
    ],
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: widget.category == null
            ? _mainSettings()
            : _settingsFor(widget.category!),
      ),
    ),
  );
}
