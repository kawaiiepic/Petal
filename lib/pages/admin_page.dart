import 'package:petal/api/invite_push.dart';
import 'package:dio/dio.dart';
import 'package:go_router/go_router.dart';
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
  final _reason = TextEditingController();
  String? _moderationId;
  String? _moderationAction;
  String _status = 'all';
  bool _audit = false;
  bool get _users => !_registration && !_audit;
  String _userQuery = '';
  int? _userTotal;
  final _search = TextEditingController();
  final _items = <Map<String, dynamic>>[];
  final _account = BackendApi.authState.id;
  bool? _registrationEnabled;
  bool _registration = false;
  bool _busy = false;
  bool _testingPush = false;
  Future<void> _testPush() async {
    setState(() => _testingPush = true);
    final message = await InvitePush.instance.test();
    if (mounted) setState(() { _testingPush = false; _notice = message; });
  }

  bool _forbidden = false;
  String? _cursor;
  String? _error;
  String? _notice;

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
        _userTotal = null;
        _moderationId = null;
        _moderationAction = null;
        _reason.clear();
        _forbidden = true;
      });
    }
  }

  @override
  void dispose() {
    BackendApi.authState.removeListener(_authChanged);
    _reason.dispose();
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
        _userTotal = null;
        _moderationId = null;
        _moderationAction = null;
        _reason.clear();
      } else {
        _error = 'Request failed. Refresh and try again.';
      }
    });
  }

  Future<void> _fetch({required bool append}) async {
    if (_registration) {
      final response = await BackendApi.dio.get('$_base/registration');
      if (mounted && _allowed) setState(() => _registrationEnabled = response.data['enabled'] as bool);
      return;
    }
    final response = await BackendApi.dio.get(
      '$_base/${_audit ? 'audit' : 'users'}',
      queryParameters: {
        if (append && _cursor != null) 'cursor': _cursor,
        if (_users && _userQuery.isNotEmpty) 'q': _userQuery,
        if (_users) 'status': _status,
      },
    );
    final data = response.data as Map;
    if (data['success'] != true) throw StateError('Request failed');
    final rows = (data['items'] as List)
        .map((row) => Map<String, dynamic>.from(row as Map)).toList();
    if (!mounted || !_allowed) return;
    setState(() {
      if (!append) {
        _items.clear();
      }
      if (_users) _userTotal = (data['total'] as num?)?.toInt();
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

  void _switch(bool registration, {bool audit = false}) {
    if (_busy || (_registration == registration && _audit == audit)) return;
    setState(() {
      _registration = registration;
      _registrationEnabled = null;
      _audit = audit;
      _moderationId = null;
      _moderationAction = null;
      _reason.clear();
      _items.clear();
      _cursor = null;
      _search.clear();
      _userQuery = '';
      _userTotal = null;
    });
    _load();
  }

  Future<void> _toggleRegistration() async {
    final enabled = _registrationEnabled;
    if (enabled == null || _busy || !_allowed) return;
    setState(() { _busy = true; _error = null; });
    try {
      final response = await BackendApi.dio.post('$_base/registration', data: {'enabled': !enabled});
      if (mounted && _allowed) setState(() => _registrationEnabled = response.data['enabled'] as bool);
    } catch (e) {
      _failed(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _searchUsers() {
    if (_busy || !_allowed || !_users) return;
    setState(() {
      _userQuery = _search.text.trim();
      _items.clear();
      _cursor = null;
      _userTotal = null;
    });
    _load();
  }

  void _filterStatus(String status) {
    if (_busy || !_users || _status == status) return;
    setState(() {
      _status = status;
      _moderationId = null;
      _moderationAction = null;
      _reason.clear();
      _items.clear();
      _cursor = null;
      _userTotal = null;
    });
    _load();
  }

  void _confirmModeration(String id, String action) {
    setState(() {
      _moderationId = id;
      _moderationAction = action;
      _reason.clear();
    });
  }

  String _actionName(String? action) => switch (action) {
    'suspend' => 'Suspend account',
    'reinstate' => 'Reinstate account',
    'revoke_sessions' => 'Sign out all devices',
    'view_profile_activity' => 'Viewed profile activity',
    _ => 'Unknown action',
  };

  Future<void> _moderate() async {
    final id = _moderationId;
    final action = _moderationAction;
    final reason = _reason.text.trim();
    if (_busy || !_allowed || id == null || action == null || reason.isEmpty) return;
    setState(() { _busy = true; _error = null; _notice = null; });
    try {
      final res = await BackendApi.dio.post('$_base/users/$id/moderation',
        data: {'action': action, 'reason': reason});
      final data = res.data as Map;
      if (data['success'] != true) throw StateError('Request failed');
      if (!mounted || !_allowed) return;
      setState(() {
        _notice = action == 'reinstate' ? 'Account reinstated. The user can sign in again.'
            : action == 'suspend' ? 'Account suspended. Sessions revoked.'
            : '${data['revoked_sessions'] ?? 0} sessions revoked.';
        _moderationId = null;
        _moderationAction = null;
        _reason.clear();
      });
      await _fetch(append: false);
    } catch (e) {
      _failed(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _dateTime(dynamic value) {
    if (value == null) return 'Unknown';
    final raw = value.toString();
    final parsed = value is num ? DateTime.fromMillisecondsSinceEpoch(value.toInt() * 1000, isUtc: true) : DateTime.tryParse(raw);
    if (parsed == null) return raw;
    final t = parsed.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}:${two(t.second)} (local)';
  }

  Widget _userCard(Map<String, dynamic> row) {
    final id = row['id'] as String;
    final suspended = row['suspended_at'] != null;
    final protected = row['is_admin'] == 1 || id == _account;
    return PetalCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text('${row['username'] ?? 'Unknown'}${row['is_admin'] == 1 ? ' (Admin)' : ''}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        Text('${row['email'] ?? ''}'),
        if (row['full_name'] != null) Text('Name: ${row['full_name']}'),
        Text('Profiles: ${row['profile_count'] ?? 0}'),
        PetalButton.outline(onPressed: _busy ? null : () => context.push('/settings/admin/profiles?user=$id'), child: const Text('View profiles & activity')),
        Text('Signed up: ${_dateTime(row['created_at'])}'),
        Text('Account ID: ${row['id']}'),
        Text(suspended ? 'Status: Suspended' : 'Status: Active'),
        Text('Last active: ${_dateTime(row['last_active_at'])}'),
        Text('Active sessions: ${row['active_sessions'] ?? 0}'),
        if (suspended) ...[
          Text('Suspended: ${_dateTime(row['suspended_at'])}'),
          Text('Reason: ${row['suspension_reason'] ?? 'Not recorded'}'),
        ],
        if (protected)
          const Text('Protected administrator account')
        else if (_moderationId == id) ...[
          Text(_actionName(_moderationAction), style: const TextStyle(fontWeight: FontWeight.w600)),
          Text(_moderationAction == 'suspend'
              ? 'Blocks sign-ins and revokes sessions. Account data is preserved.'
              : _moderationAction == 'reinstate'
                  ? 'Restores sign-in access. Old sessions remain revoked.'
                  : 'Revokes current sessions. The user can sign in again.'),
          PetalTextField(controller: _reason, placeholder: const Text('Reason (required)'),
              maxLength: 500, enabled: !_busy, onChanged: (_) => setState(() {})),
          PetalButton.destructive(onPressed: _busy || _reason.text.trim().isEmpty ? null : _moderate,
              child: const Text('Confirm action')),
          PetalButton.ghost(onPressed: _busy ? null : () => setState(() {
            _moderationId = null; _moderationAction = null; _reason.clear();
          }), child: const Text('Cancel')),
        ] else ...[
          if (suspended)
            PetalButton.outline(onPressed: _busy ? null : () => _confirmModeration(id, 'reinstate'), child: const Text('Reinstate account'))
          else
            PetalButton.destructive(onPressed: _busy ? null : () => _confirmModeration(id, 'suspend'), child: const Text('Suspend account')),
          if (!suspended)
            PetalButton.outline(onPressed: _busy ? null : () => _confirmModeration(id, 'revoke_sessions'), child: const Text('Sign out all devices')),
        ],
      ],
    ),
  );
  }

  Widget _auditCard(Map<String, dynamic> row) => PetalCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text(_actionName(row['action'] as String?), style: const TextStyle(fontWeight: FontWeight.w600)),
        Text("Account: ${row['target_username'] ?? row['target_id']}"),
        Text("Administrator: ${row['actor_username'] ?? row['actor_id']}"),
        if (row['profile_name'] != null) Text("Profile: ${row['profile_name']}"),
        Text(row['action'] == 'view_profile_activity' ? "Section: ${row['reason']}" : "Reason: ${row['reason']}"),
        Text(_dateTime(row['created_at'])),
      ],
    ),
  );


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      headers: [PetalNavigationBar(title: const Text('Administration'), leading: const BackButton())],
      child: !_allowed || _forbidden
          ? const Center(child: Text('Administrator access required.'))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                spacing: 12,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(child: !_users
                        ? PetalButton.outline(onPressed: _busy ? null : () => _switch(false), child: const Text('Users'))
                        : PetalButton.primary(onPressed: () {}, child: const Text('Users'))),
                    const SizedBox(width: 8),
                    Expanded(child: !_registration
                        ? PetalButton.outline(onPressed: _busy ? null : () => _switch(true), child: const Text('Registration'))
                        : PetalButton.primary(onPressed: () {}, child: const Text('Registration'))),
                    const SizedBox(width: 8),
                    Expanded(child: !_audit
                        ? PetalButton.outline(onPressed: _busy ? null : () => _switch(false, audit: true), child: const Text('Audit log'))
                        : PetalButton.primary(onPressed: () {}, child: const Text('Audit log'))),
                  ]),
                  PetalButton.outline(onPressed: _testingPush ? null : _testPush,
                    child: Text(_testingPush ? 'Sending…' : 'Send test notification')),
                  if (_registration && _registrationEnabled != null) ...[
                    Text(_registrationEnabled! ? 'Registration is open.' : 'Registration is closed.'),
                    PetalButton.outline(onPressed: _busy ? null : _toggleRegistration,
                        child: Text(_registrationEnabled! ? 'Disable registration' : 'Enable registration')),
                  ],
                  if (_users) ...[
                    Text(_userTotal == null ? 'Registered accounts · newest first' : '$_userTotal ${_userQuery.isEmpty ? 'registered accounts' : 'matching accounts'} · newest first'),
                    PetalTextField(controller: _search, placeholder: const Text('Search all users'),
                        maxLength: 100, onChanged: (_) => setState(() {}), onSubmitted: (_) => _searchUsers()),
                    PetalButton.outline(onPressed: _busy ? null : _searchUsers, child: const Text('Search users')),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final status in ['all', 'active', 'suspended'])
                        if (_status == status)
                          PetalButton.primary(onPressed: () {}, child: Text(status))
                        else
                          PetalButton.outline(onPressed: _busy ? null : () => _filterStatus(status), child: Text(status)),
                    ]),
                  ],
                  PetalButton.outline(onPressed: _busy ? null : () => _load(), child: const Text('Refresh')),
                  if (_notice != null) Text(_notice!),
                  if (_error != null) Text(_error!),
                  if (_busy) const Center(child: PetalActivityIndicator()),
                  if (!_registration && !_busy && _items.isEmpty && _error == null) Text(_audit ? 'No moderation actions yet.' : 'No accounts found.'),
                  for (final row in _items) _audit ? _auditCard(row) : _userCard(row),
                  if (_cursor != null)
                    PetalButton.outline(onPressed: _busy ? null : () => _load(append: true), child: const Text('Load more')),
                ],
              ),
            ),
    );
  }
}
