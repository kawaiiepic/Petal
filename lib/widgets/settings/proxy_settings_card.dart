import 'package:petal/api/query_proxy.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class ProxySettingsCard extends StatefulWidget {
  const ProxySettingsCard({super.key});

  @override
  State<ProxySettingsCard> createState() => _ProxySettingsCardState();
}

class _ProxySettingsCardState extends State<ProxySettingsCard> {
  final _controller = TextEditingController(text: QueryProxy.url.value);
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save(String input) async {
    if (_saving) return;
    final value = input.trim().isEmpty ? QueryProxy.defaultUrl : input.trim();
    final uri = Uri.tryParse(value.replaceAll('{url}', 'target'));
    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.hasFragment ||
        value.contains(RegExp(r'\s'))) {
      setState(() => _error = 'Enter a valid HTTP or HTTPS proxy URL.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await QueryProxy.setUrl(value);
      if (!mounted) return;
      _controller.text = value;
      showToast(
        context: context,
        builder: (_, _) => const Text('Proxy URL saved.'),
      );
    } catch (_) {
      if (mounted)
        setState(() => _error = 'Could not save the proxy URL. Try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PetalCard(
    child: ValueListenableBuilder<bool>(
      valueListenable: QueryProxy.enabled,
      builder: (context, proxyOn, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Basic(
            leading: const Icon(LucideIcons.globe),
            leadingAlignment: Alignment.center,
            title: const Text('Proxy all queries'),
            subtitle: const Text(
              'Route catalog, search and add-on requests through your server.',
            ),
            trailing: PetalSwitch(
              value: proxyOn,
              onChanged: QueryProxy.setEnabled,
            ),
          ),
          if (proxyOn) ...[
            const Text(
              'Proxy URL',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            PetalTextField(
              controller: _controller,
              placeholder: Text(QueryProxy.defaultUrl),
              enabled: !_saving,
              keyboardType: TextInputType.url,
              onSubmitted: _save,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.destructive,
                ),
              ),
            const Text(
              'Use {url} to place the request URL in a custom proxy address.',
            ),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                PetalButton.outline(
                  onPressed: _saving
                      ? null
                      : () => _save(QueryProxy.defaultUrl),
                  child: const Text('Restore default'),
                ),
                PetalButton.primary(
                  onPressed: _saving ? null : () => _save(_controller.text),
                  child: Text(_saving ? 'Saving…' : 'Save URL'),
                ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}
