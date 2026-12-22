import 'package:flutter/cupertino.dart' as ios;
import 'package:petal/widgets/admin/admin_scaffold.dart';
import 'package:petal/widgets/ios/petal_status.dart';
import 'package:petal/widgets/profile/social_avatar.dart';
import 'package:petal/widgets/ios/petal_filters.dart';
import 'package:petal/api/invite_push.dart';
import 'package:dio/dio.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  final _reason = TextEditingController();
  String? _expanded;
  void _expand(String? id) {
    _expanded = id;
    _moderationId = null;
    _moderationAction = null;
    _reason.clear();
  }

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
    if (mounted && _allowed)
      setState(() {
        _testingPush = false;
        if (_registration) _notice = message;
      });
  }

  bool _forbidden = false;
  String? _cursor;
  String? _error;
  String? _notice;

  bool get _allowed =>
      BackendApi.authState.loggedIn &&
      BackendApi.authState.isAdmin &&
      BackendApi.authState.id == _account;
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
    final denied =
        error is DioException &&
        (error.response?.statusCode == 401 ||
            error.response?.statusCode == 403);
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
      if (mounted && _allowed)
        setState(() => _registrationEnabled = response.data['enabled'] as bool);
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
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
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
      if (!append) _cursor = null;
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
      _expand(null);
      _notice = null;
      _registration = registration;
      _registrationEnabled = null;
      _audit = audit;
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
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await BackendApi.dio.post(
        '$_base/registration',
        data: {'enabled': !enabled},
      );
      if (mounted && _allowed)
        setState(() => _registrationEnabled = response.data['enabled'] as bool);
    } catch (e) {
      _failed(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _searchUsers() {
    if (_busy || !_allowed || !_users) return;
    setState(() {
      _expand(null);
      _userQuery = _search.text.trim();
      _items.clear();
      _cursor = null;
      _userTotal = null;
    });
    _load();
  }

  void _filterStatus(String status) {
    if (_busy || !_allowed || !_users || _status == status) return;
    setState(() {
      _expand(null);
      _status = status;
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
    if (_busy || !_allowed || id == null || action == null || reason.isEmpty)
      return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final res = await BackendApi.dio.post(
        '$_base/users/${Uri.encodeComponent(id)}/moderation',
        data: {'action': action, 'reason': reason},
      );
      final data = res.data as Map;
      if (data['success'] != true) throw StateError('Request failed');
      if (!mounted || !_allowed) return;
      setState(() {
        _notice = action == 'reinstate'
            ? 'Account reinstated. The user can sign in again.'
            : action == 'suspend'
            ? 'Account suspended. Sessions revoked.'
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

  Widget _userCard(Map<String, dynamic> row) {
    final id = row['id'] as String;
    final suspended = row['suspended_at'] != null;
    final protected =
        row['is_admin'] == 1 || row['is_admin'] == true || id == _account;
    final expanded = _expanded == id;
    final name = row['username']?.toString() ?? 'Unknown';
    final profiles = row['profile_count'] ?? 0;
    final sessions = row['active_sessions'] ?? 0;
    final colors = Theme.of(context).colorScheme;
    return PetalCard(
      key: ValueKey(id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Semantics(
            expanded: expanded,
            child: ios.CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: _busy
                  ? null
                  : () => setState(() => _expand(expanded ? null : id)),
              child: Row(
                spacing: 10,
                children: [
                  SocialAvatar(name: row['full_name']?.toString() ?? name),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 3,
                      children: [
                        Text(
                          name,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 17,
                            color: colors.foreground,
                          ),
                        ),
                        Text(
                          [
                            if (protected) 'Admin',
                            suspended ? 'Suspended' : 'Active',
                            '$sessions ${sessions == 1 ? 'session' : 'sessions'}',
                          ].join(' · '),
                          style: TextStyle(
                            fontSize: 14,
                            color: suspended
                                ? colors.primary
                                : colors.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                    size: 18,
                    color: colors.primary,
                  ),
                ],
              ),
            ),
          ),
          if (row['email']?.toString().isNotEmpty == true)
            Text(row['email'].toString(), style: const TextStyle(fontSize: 15)),
          PetalButton.outline(
            onPressed: _busy
                ? null
                : () => context.push(
                    Uri(
                      path: '/settings/admin/profiles',
                      queryParameters: {'user': id},
                    ).toString(),
                    extra: {'accountName': name},
                  ),
            leading: const Icon(LucideIcons.users, size: 17),
            child: Text(
              '$profiles ${profiles == 1 ? 'profile' : 'profiles'} · View activity',
            ),
          ),
          if (expanded) ...[
            if (row['full_name'] != null)
              Text(
                row['full_name'].toString(),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            AdminCaption('Account ID · $id'),
            AdminCaption('Joined · ${adminDate(row['created_at'])}'),
            AdminCaption('Last active · ${adminDate(row['last_active_at'])}'),
            if (suspended) ...[
              AdminCaption('Suspended · ${adminDate(row['suspended_at'])}'),
              Text(
                row['suspension_reason']?.toString() ?? 'No reason recorded',
              ),
            ],
            if (protected)
              const Text('Protected administrator account')
            else if (_moderationId == id) ...[
              Text(
                '${_actionName(_moderationAction)} for $name?',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                _moderationAction == 'suspend'
                    ? 'Blocks sign-ins and revokes sessions. Account data is preserved.'
                    : _moderationAction == 'reinstate'
                    ? 'Restores sign-in access. Old sessions remain revoked.'
                    : 'Revokes current sessions. The user can sign in again.',
              ),
              PetalTextField(
                controller: _reason,
                placeholder: const Text('Reason (required)'),
                maxLength: 500,
                enabled: !_busy,
                onChanged: (_) => setState(() {}),
              ),
              PetalButton.destructive(
                onPressed: _busy || _reason.text.trim().isEmpty
                    ? null
                    : _moderate,
                child: Text('Confirm · ${_actionName(_moderationAction)}'),
              ),
              PetalButton.ghost(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _moderationId = null;
                        _moderationAction = null;
                        _reason.clear();
                      }),
                child: const Text('Cancel'),
              ),
            ] else ...[
              if (suspended)
                PetalButton.outline(
                  onPressed: _busy
                      ? null
                      : () => _confirmModeration(id, 'reinstate'),
                  child: const Text('Reinstate account'),
                )
              else
                PetalButton.destructive(
                  onPressed: _busy
                      ? null
                      : () => _confirmModeration(id, 'suspend'),
                  child: const Text('Suspend account'),
                ),
              if (!suspended)
                PetalButton.outline(
                  onPressed: _busy
                      ? null
                      : () => _confirmModeration(id, 'revoke_sessions'),
                  child: const Text('Sign out all devices'),
                ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _auditCard(Map<String, dynamic> row) {
    final view = row['action'] == 'view_profile_activity';
    final target =
        row['target_username'] ?? row['target_id'] ?? 'Unknown account';
    final actor =
        row['actor_username'] ?? row['actor_id'] ?? 'Unknown administrator';
    return PetalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Row(
            spacing: 10,
            children: [
              Icon(
                view ? LucideIcons.eye : LucideIcons.shield,
                size: 20,
                color: Theme.of(context).colorScheme.primary,
              ),
              Expanded(
                child: Text(
                  _actionName(row['action'] as String?),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          Text('Account · $target'),
          if (row['profile_name'] != null)
            Text('Profile · ${row['profile_name']}'),
          if (row['reason'] != null)
            Text('${view ? 'Section' : 'Reason'} · ${row['reason']}'),
          AdminCaption('By $actor · ${adminDate(row['created_at'])}'),
        ],
      ),
    );
  }

  void _resetSearch() {
    _search.clear();
    _status = 'all';
    _searchUsers();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _userQuery.isNotEmpty || _status != 'all';
    final count = _userTotal == null
        ? 'Accounts'
        : '$_userTotal ${_userTotal == 1 ? 'account' : 'accounts'}';
    return AdminScaffold(
      title: 'Administration',
      allowed: _allowed && !_forbidden,
      section: (_registration, _audit, _status, _userQuery),
      busy: _busy,
      error: _error,
      onRefresh: () => _load(),
      onMore: _cursor == null ? null : () => _load(append: true),
      count: _items.length,
      itemBuilder: (_, index) =>
          _audit ? _auditCard(_items[index]) : _userCard(_items[index]),
      empty: _registration
          ? null
          : PetalStatus(
              icon: _audit ? LucideIcons.history : LucideIcons.users,
              title: _audit ? 'No activity yet' : 'No accounts found',
              action: !_audit && filtered
                  ? PetalButton.secondary(
                      onPressed: _resetSearch,
                      child: const Text('Clear filters'),
                    )
                  : null,
            ),
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          PetalFilters<int>(
            options: const {0: 'Users', 2: 'Audit log', 1: 'Settings'},
            value: _users
                ? 0
                : _registration
                ? 1
                : 2,
            onChanged: _busy
                ? null
                : (index) => _switch(index == 1, audit: index == 2),
          ),
          if (_users) ...[
            Row(
              spacing: 6,
              children: [
                Expanded(
                  child: PetalTextField(
                    controller: _search,
                    placeholder: const Text('Search accounts'),
                    maxLength: 100,
                    enabled: !_busy,
                    onSubmitted: (_) => _searchUsers(),
                  ),
                ),
                PetalIconButton(
                  icon: const Icon(
                    LucideIcons.search,
                    semanticLabel: 'Search users',
                  ),
                  onPressed: _busy ? null : _searchUsers,
                ),
              ],
            ),
            PetalFilters<String>(
              options: const {
                'all': 'All',
                'active': 'Active',
                'suspended': 'Suspended',
              },
              value: _status,
              onChanged: _busy ? null : _filterStatus,
            ),
            if (_userQuery.isNotEmpty)
              PetalButton.ghost(
                onPressed: _busy ? null : _resetSearch,
                leading: const Icon(LucideIcons.x, size: 16),
                child: Text('Clear “$_userQuery”'),
              ),
          ],
          AdminHeading(
            _users
                ? '$count · Newest first'
                : _audit
                ? 'Recent activity'
                : 'Registration',
            refresh: _busy ? null : () => _load(),
          ),
          if (_registration) ...[
            if (_registrationEnabled != null)
              PetalCard(
                child: Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          const Text(
                            'Allow new accounts',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          AdminCaption(
                            _registrationEnabled!
                                ? 'New users can sign up.'
                                : 'Only existing users can sign in.',
                          ),
                        ],
                      ),
                    ),
                    Semantics(
                      label: 'Allow new accounts',
                      child: PetalSwitch(
                        value: _registrationEnabled!,
                        onChanged: _busy ? null : (_) => _toggleRegistration(),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            const Text(
              'Notifications',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            PetalButton.outline(
              onPressed: _testingPush ? null : _testPush,
              leading: const Icon(LucideIcons.bell, size: 17),
              child: Text(_testingPush ? 'Sending…' : 'Send test notification'),
            ),
          ],
          if (_notice != null)
            Semantics(liveRegion: true, child: AdminCaption(_notice!)),
        ],
      ),
    );
  }
}
