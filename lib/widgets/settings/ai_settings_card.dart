import 'package:go_router/go_router.dart';
import 'package:petal/api/petal_ai.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:url_launcher/url_launcher.dart';

class AiSettingsCard extends StatefulWidget {
  const AiSettingsCard({super.key});
  @override
  State<AiSettingsCard> createState() => _AiSettingsCardState();
}

class _AiSettingsCardState extends State<AiSettingsCard> {
  final _ai = PetalAi.instance;
  List<Map<String, dynamic>> _accounts = [];
  List<Map<String, String>> _models = [];
  String? _active, _model, _message;
  bool _busy = true, _spoilers = true;

  @override
  void initState() {
    super.initState();
    _run(_load);
  }

  Future<void> _load() async {
    final accounts = await _ai.accounts();
    final active = await _ai.activeId();
    final prefs = await SharedPreferences.getInstance();
    List<Map<String, String>> models = [];
    if (accounts.any((a) => a['id'] == active && a['sharing'] == true)) {
      try { models = await _ai.models(); }
      catch (_) { _message = 'Could not load models. Reconnect or try again.'; }
    }
    if (!mounted) return;
    setState(() {
      _accounts = accounts; _active = active; _models = models;
      _model = prefs.getString('petal.ai.model.${active ?? ""}');
      _spoilers = prefs.getBool('petal.ai.spoilers') ?? true;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (!mounted) return;
    setState(() { _busy = true; _message = null; });
    try { await action(); }
    catch (_) {
      if (mounted) setState(() => _message =
        'Could not complete the connection. Return to Petal and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final connected = _accounts.any((a) => a['id'] == _active &&
        a['sharing'] == true);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            const Text('Artificial intelligence',
              style: TextStyle(fontWeight: FontWeight.w600)),
            const Text('Connect an eligible ChatGPT plan. Your prompts are sent '
              'directly to OpenAI, not through Petal’s backend.'),
            Text(connected ? 'Connected to ChatGPT' : 'ChatGPT not connected'),
            PetalButton.primary(
              onPressed: _busy ? null : () => _run(() async {
                await _ai.signIn(); await _load();
              }),
              child: const Text('Continue with ChatGPT'),
            ),
            for (final account in _accounts)
              Basic(
                title: Text(account['email'] as String? ?? 'ChatGPT account'),
                subtitle: Text(account['id'] == _active ? 'Selected account' :
                    'Saved account'),
                trailing: PetalButton.secondary(
                  onPressed: _busy ? null : () => _run(() async {
                    if (account['sharing'] == true) {
                      await _ai.select(account['id'] as String);
                    } else {
                      await _ai.signIn(registration: account['id'] as String);
                    }
                    await _load();
                  }),
                  child: Text(account['sharing'] == true ? 'Use' : 'Reconnect'),
                ),
              ),
            if (_active != null)
              PetalButton.outline(
                onPressed: _busy ? null : () => _run(() async {
                  try { await _ai.disconnect(); }
                  finally { await _load(); }
                }),
                child: const Text('Disconnect ChatGPT'),
              ),
            if (connected) ...[
              const Text('AI model'),
              Select<String>(
                itemBuilder: (context, item) => Text(
                  item.isEmpty ? 'Automatic' : _models.firstWhere(
                    (m) => m['id'] == item,
                    orElse: () => {'name': item},
                  )['name']!,
                ),
                value: _models.any((m) => m['id'] == _model) ? _model : '',
                onChanged: _busy ? null : (value) async {
                  if (value == null) return;
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setString('petal.ai.model.${_active ?? ""}', value);
                  if (mounted) setState(() => _model = value);
                },
                popup: SelectPopup(items: SelectItemList(children: [
                  const SelectItemButton(value: '', child: Text('Automatic')),
                  for (final model in _models)
                    SelectItemButton(value: model['id']!,
                      child: Text(model['name']!)),
                ])).call,
              ),
              PetalButton.secondary(
                onPressed: _busy ? null : () => _run(_load),
                child: const Text('Refresh models'),
              ),
            ],
            Basic(
              title: const Text('Spoiler protection'),
              subtitle: const Text('Ask the AI to avoid plot spoilers.'),
              trailing: PetalSwitch(value: _spoilers,
                onChanged: _busy ? null : (value) async {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setBool('petal.ai.spoilers', value);
                  if (mounted) setState(() => _spoilers = value);
                }),
            ),
            const Text('Library and watch history are not shared in this preview. '
              'ChatGPT conversations and memories are not accessible.'),
            PetalButton.link(
              onPressed: () => launchUrl(
                Uri.parse('https://chatgpt.com/#settings/usage'),
                mode: LaunchMode.externalApplication),
              child: const Text('Manage ChatGPT usage and access'),
            ),
            if (_busy) const PetalActivityIndicator(),
            if (_message != null) Text(_message!),
          ],
        ),
      ),
    );
  }
}

class PetalAiChat extends StatefulWidget {
  const PetalAiChat({super.key});
  @override
  State<PetalAiChat> createState() => _PetalAiChatState();
}

class _PetalAiChatState extends State<PetalAiChat> {
  final _controller = TextEditingController();
  final _messages = <Map<String, String>>[];
  bool _busy = false;
  String _draft = '';
  String? _error;

  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  Future<void> _send() async {
    final prompt = _controller.text.trim();
    if (prompt.isEmpty || _busy) return;
    setState(() { _busy = true; _error = null; _draft = ''; });
    try {
      final ai = PetalAi.instance;
      final id = await ai.activeId();
      if (id == null) throw StateError('Not connected');
      final models = await ai.models();
      if (models.isEmpty) throw StateError('No available models');
      final prefs = await SharedPreferences.getInstance();
      final selected = prefs.getString('petal.ai.model.$id');
      final model = models.any((m) => m['id'] == selected)
          ? selected! : models.first['id']!;
      final spoilers = prefs.getBool('petal.ai.spoilers') ?? true;
      if (!mounted) return;
      setState(() {
        _messages.add({'role': 'user', 'content': prompt});
        _controller.clear();
      });
      await for (final delta in ai.respond(model, [
        {'role': 'developer', 'content': 'You are Petal’s movie and TV assistant. '
          'Recommend and discuss media. ${spoilers ? "Avoid plot spoilers unless the user explicitly asks for them." : ""}'},
        ..._messages,
      ])) {
        if (!mounted) return;
        setState(() => _draft += delta);
      }
      if (mounted) setState(() {
        _messages.add({'role': 'assistant', 'content': _draft});
        _draft = '';
      });
    } catch (_) {
      if (mounted) setState(() => _error =
        'Unable to complete the request. Check your AI connection in Settings.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 420,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 300),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                if (_messages.isEmpty) const Text(
                  'Ask about movies, shows, or recommendations. Connect ChatGPT in Settings first.'),
                for (final message in _messages)
                  Text('${message["role"] == "user" ? "You" : "AI"}: ${message["content"]}'),
                if (_draft.isNotEmpty) Text(_draft),
                if (_error != null) Text(_error!),
              ],
            ),
          ),
        ),
        PetalTextField(controller: _controller,
          placeholder: const Text('Ask about movies or shows'),
          enabled: !_busy, onSubmitted: (_) => _send()),
        PetalButton.primary(onPressed: _busy ? null : _send,
          child: Text(_busy ? 'Thinking…' : 'Send')),
        PetalButton.link(onPressed: _busy ? null : () {
          final router = GoRouter.of(context);
          Navigator.of(context).pop();
          router.push('/settings');
        }, child: const Text('AI settings')),
      ],
    ),
  );
}
