import 'package:flutter/services.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;

class DiscordLinkCard extends StatefulWidget {
  const DiscordLinkCard({super.key});
  @override
  State<DiscordLinkCard> createState() => _DiscordLinkCardState();
}

class _DiscordLinkCardState extends State<DiscordLinkCard> {
  final _account = BackendApi.authState.id;
  bool _busy = false;
  bool _loaded = false;
  bool _linked = false;
  String? _code;
  String? _message;
  String get _url => '${Api.ServerUrl}/discord/account';
  bool get _allowed => mounted && BackendApi.authState.loggedIn &&
      BackendApi.authState.id == _account;
  @override
  void initState() {
    super.initState();
    BackendApi.authState.addListener(_authChanged);
    _refresh();
  }
  void _authChanged() {
    if (mounted && !_allowed) setState(() {
      _code = null;
      _linked = false;
      _loaded = false;
      _message = null;
    });
  }
  @override
  void dispose() {
    BackendApi.authState.removeListener(_authChanged);
    super.dispose();
  }
  Future<void> _run(Future<void> Function() action) async {
    if (_busy || !_allowed) return;
    setState(() { _busy = true; _message = null; });
    try { await action(); }
    catch (_) {
      if (_allowed) setState(() { _message = 'Discord connection request failed. Try again.'; });
    } finally {
      if (mounted) setState(() { _busy = false; });
    }
  }
  Future<void> _refresh() => _run(() async {
    final response = await BackendApi.dio.get('$_url/');
    if (!_allowed) return;
    setState(() {
      _loaded = true;
      _linked = response.data['link'] != null;
      if (_linked) _code = null;
    });
  });
  Future<void> _pair() => _run(() async {
    final profile = BackendApi.authState.selectedProfile;
    if (profile == null) {
      if (_allowed) setState(() { _message = 'Choose a Petal profile first.'; });
      return;
    }
    final response = await BackendApi.dio.post('$_url/pair', data: {'profile_id': profile.id});
    if (!_allowed) return;
    setState(() {
      _code = response.data['code'] as String?;
      _message = 'Use /link in the Petal Discord server within 10 minutes. Keep this pairing code private.';
    });
  });
  Future<void> _unlink() => _run(() async {
    await BackendApi.dio.delete('$_url/');
    if (!_allowed) return;
    setState(() {
      _linked = false;
      _code = null;
      _message = 'Discord account disconnected.';
    });
  });
  @override
  Widget build(BuildContext context) {
    if (!_allowed) return const SizedBox.shrink();
    return glass.GlassContainer(
      useOwnLayer: true,
      shape: const glass.LiquidRoundedSuperellipse(borderRadius: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            const Row(spacing: 10, children: [
              Icon(BootstrapIcons.discord, size: 18),
              Expanded(child: Text('Discord account', style: TextStyle(fontWeight: FontWeight.w600))),
            ]),
            Text(_linked ? 'Connected to Petal Discord. Your watchlist and stats are private.'
                : 'Optional. Link the selected profile to use personalized Discord commands.'),
            if (_code != null) ...[
              SelectableText(_code!),
              PetalButton.secondary(
                onPressed: () async {
                  final code = _code;
                  if (code != null && _allowed) await Clipboard.setData(ClipboardData(text: code));
                },
                child: const Text('Copy pairing code'),
              ),
            ],
            if (_message != null) Text(_message!),
            if (_loaded)
              PetalButton.secondary(
                onPressed: _busy ? null : (_linked ? _unlink : _pair),
                child: Text(_linked ? 'Disconnect Discord' : 'Generate pairing code'),
              ),
            PetalButton.secondary(
              onPressed: _busy ? null : _refresh,
              child: Text(_busy ? 'Working…' : 'Refresh connection'),
            ),
          ],
        ),
      ),
    );
  }
}
