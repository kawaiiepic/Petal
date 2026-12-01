import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/widgets/back_button.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  final _label = TextEditingController();
  final _search = TextEditingController();
  final _items = <Map<String, dynamic>>[];
  final _account = BackendApi.authState.id;
  bool _tokens = false;
  bool _busy = false;
  bool _forbidden = false;
  String? _cursor;
  String? _error;
  String? _newToken;
  String? _notice;
  String? _confirmRevoke;

  bool get _allowed => BackendApi.authState.loggedIn &&
      BackendApi.authState.isAdmin && BackendApi.authState.id == _account;
  String get _base => '${Api.ServerUrl}/admin';

  @override
  void initState() {
    super.initState();
    BackendApi.authState.addListener(_authChanged);
    _load();
  }

  void _authChanged() {
    if (mounted && !_allowed) {
      setState(() {
        _items.clear();
        _newToken = null;
        _forbidden = true;
      });
    }
  }

  @override
  void dispose() {
    BackendApi.authState.removeListener(_authChanged);
    _label.dispose();
    _search.dispose();
    super.dispose();
  }

  void _failed(Object error) {
    if (!mounted) return;
    final denied = error is DioException &&
        (error.response?.statusCode == 401 || error.response?.statusCode == 403);
    setState(() {
      if (denied || !_allowed) {
        _forbidden = true;
        _items.clear();
        _newToken = null;
      } else {
        _error = 'Request failed. Refresh and try again.';
      }
    });
  }

  Future<void> _fetch({required bool append}) async {
    final response = await BackendApi.dio.get(
      '$_base/${_tokens ? 'tokens' : 'users'}',
      queryParameters: {if (append && _cursor != null) 'cursor': _cursor},
    );
    final data = response.data as Map;
    if (data['success'] != true) throw StateError('Request failed');
    final rows = (data['items'] as List)
        .map((row) => Map<String, dynamic>.from(row as Map)).toList();
    if (!mounted || !_allowed) return;
    setState(() {
      if (!append) _items.clear();
      _items.addAll(rows);
      _cursor = data['next_cursor'] as String?;
    });
  }

  Future<void> _load({bool append = false}) async {
    if (_busy || !_allowed || _forbidden) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _fetch(append: append);
    } catch (e) {
      _failed(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _switch(bool tokens) {
    if (_busy || _tokens == tokens) return;
    setState(() {
      _tokens = tokens;
      _items.clear();
      _cursor = null;
      _search.clear();
      _confirmRevoke = null;
    });
    _load();
  }

  Future<void> _create() async {
    final label = _label.text.trim();
    if (_busy || !_allowed || label.isEmpty || _newToken != null) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final res = await BackendApi.dio.post('$_base/tokens', data: {'label': label});
      final token = (res.data as Map)['token'] as String;
      if (!mounted || !_allowed) return;
      setState(() {
        _newToken = token;
        _label.clear();
      });
      await _fetch(append: false);
    } catch (e) {
      _failed(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(String id) async {
    if (_busy || !_allowed) return;
    setState(() {
      _busy = true;
      _error = null;
      _confirmRevoke = null;
    });
    try {
      await BackendApi.dio.post('$_base/tokens/$id/revoke');
      if (!mounted || !_allowed) return;
      setState(() => _notice = 'Invitation revoked.');
      await _fetch(append: false);
    } catch (e) {
      _failed(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _userCard(Map<String, dynamic> row) => Card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text('${row['username'] ?? 'Unknown'}${row['is_admin'] == 1 ? ' (Admin)' : ''}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        Text('${row['email'] ?? ''}'),
        if (row['full_name'] != null) Text('Name: ${row['full_name']}'),
        Text('Profiles: ${row['profile_count'] ?? 0}'),
        Text('Joined: ${row['created_at'] ?? 'Unknown'}'),
        Text('Account ID: ${row['id']}'),
      ],
    ),
  );

  Widget _tokenCard(Map<String, dynamic> row) {
    final id = row['id'] as String;
    final used = row['redeemed_at'] != null;
    final revoked = row['revoked_at'] != null;
    final status = used ? 'Used' : revoked ? 'Revoked' : 'Available';
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Text('${row['label']} · $status',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          Text("${row['token_prefix']}…"),
          Text("Created: ${row['created_at']}"),
          if (row['creator_username'] != null)
            Text("Created by: ${row['creator_username']}"),
          if (used) Text("Used by: ${row['redeemer_username'] ?? row['redeemed_by'] ?? 'Deleted account'}"),
          if (used) Text("Used: ${row['redeemed_at']}"),
          if (revoked) Text("Revoked: ${row['revoked_at']}"),
          if (!used && !revoked)
            if (_confirmRevoke == id) ...[
              const Text('Revoke this invitation? It cannot be restored.'),
              PetalButton.destructive(onPressed: _busy ? null : () => _revoke(id),
                  child: const Text('Confirm revoke')),
              PetalButton.ghost(onPressed: _busy ? null : () => setState(() => _confirmRevoke = null),
                  child: const Text('Cancel')),
            ] else
              PetalButton.outline(onPressed: _busy ? null : () => setState(() => _confirmRevoke = id),
                  child: const Text('Revoke invitation')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final visible = _items.where((row) => query.isEmpty ||
        row.values.any((value) => value.toString().toLowerCase().contains(query)));
    return Scaffold(
      headers: [AppBar(title: const Text('Administration'), leading: [BackButton()])],
      child: !_allowed || _forbidden
          ? const Center(child: Text('Administrator access required.'))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                spacing: 12,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(child: _tokens
                        ? PetalButton.outline(onPressed: _busy ? null : () => _switch(false), child: const Text('Users'))
                        : PetalButton.primary(onPressed: () {}, child: const Text('Users'))),
                    const SizedBox(width: 8),
                    Expanded(child: !_tokens
                        ? PetalButton.outline(onPressed: _busy ? null : () => _switch(true), child: const Text('Tokens'))
                        : PetalButton.primary(onPressed: () {}, child: const Text('Tokens'))),
                  ]),
                  if (_tokens) ...[
                    Card(child: Column(
                      spacing: 10,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('Create registration token', style: TextStyle(fontWeight: FontWeight.w600)),
                        const Text('Single-use invitation. Copy the full code when created.'),
                        PetalTextField(controller: _label, placeholder: const Text('Label (e.g. Beta tester)'),
                            maxLength: 100, enabled: !_busy, onChanged: (_) => setState(() {})),
                        PetalButton.primary(onPressed: _busy || _label.text.trim().isEmpty || _newToken != null ? null : _create,
                            child: const Text('Create token')),
                      ],
                    )),
                  ],
                  if (_newToken != null)
                    Card(child: Column(
                      spacing: 8,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('New invitation · shown once'),
                        Text(_newToken!),
                        PetalButton.primary(onPressed: () async {
                          final token = _newToken;
                          if (token == null || !_allowed) return;
                          await Clipboard.setData(ClipboardData(text: token));
                          if (mounted && _allowed) setState(() => _notice = 'Token copied.');
                        }, child: const Text('Copy token')),
                        PetalButton.outline(onPressed: () => setState(() => _newToken = null),
                            child: const Text('Dismiss')),
                      ],
                    )),
                  PetalTextField(controller: _search, placeholder: const Text('Filter loaded entries'),
                      onChanged: (_) => setState(() {})),
                  PetalButton.outline(onPressed: _busy ? null : () => _load(), child: const Text('Refresh')),
                  if (_notice != null) Text(_notice!),
                  if (_error != null) Text(_error!),
                  if (_busy) const Center(child: PetalActivityIndicator()),
                  if (!_busy && _items.isEmpty && _error == null) Text(_tokens ? 'No invitations yet.' : 'No accounts found.'),
                  if (!_busy && _items.isNotEmpty && visible.isEmpty) const Text('No matching loaded entries.'),
                  for (final row in visible) _tokens ? _tokenCard(row) : _userCard(row),
                  if (_cursor != null)
                    PetalButton.outline(onPressed: _busy ? null : () => _load(append: true), child: const Text('Load more')),
                ],
              ),
            ),
    );
  }
}
