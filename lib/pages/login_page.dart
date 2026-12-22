import 'package:flutter/cupertino.dart' as ios;
import 'package:url_launcher/url_launcher.dart';
import 'package:petal/widgets/ios/petal_welcome.dart';
import 'package:flutter/services.dart' show TextInputAction, TextInput;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:petal/router/petal_links.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:dio/dio.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart' hide TextInput;

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final usernameController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  bool loading = false;
  bool register = false;
  String? error;
  static const _credentialsError =
      'Check your email and password and try again.';

  Future<void> _signInHelp() async {
    final open = await ios.showCupertinoDialog<bool>(
      context: context,
      builder: (dialog) => ios.CupertinoAlertDialog(
        title: const Text('Trouble signing in?'),
        content: const Text(
          'Use the email you registered with. Check your saved passwords for Petal. '
          'For more help, visit the Petal community on Discord. Never post your password or email address.',
        ),
        actions: [
          ios.CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Done'),
          ),
          ios.CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Open Discord'),
          ),
        ],
      ),
    );
    if (!mounted || open != true) return;
    try {
      if (await launchUrl(
        Uri.parse('https://discord.gg/D6a4p2G7Yn'),
        mode: LaunchMode.externalApplication,
      ))
        return;
    } catch (_) {
      // A browser may not be installed on this device.
    }
    if (mounted)
      setState(
        () => error =
            'Couldn’t open Discord. Try discord.gg/D6a4p2G7Yn in your browser.',
      );
  }

  final _usernameFocus = FocusNode();
  FocusNode? _invalidField;

  void _invalid(FocusNode field, String message) {
    setState(() {
      _invalidField = field;
      error = message;
    });
    field.requestFocus();
  }

  void _edited(FocusNode field) {
    if (error != null && (_invalidField == null || _invalidField == field)) {
      setState(() {
        error = null;
        _invalidField = null;
      });
    }
  }

  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();

  Future<void> _submit() async {
    if (loading) return;
    final username = usernameController.text.trim();
    final email = emailController.text.trim();
    final password = passwordController.text;
    if (register && username.isEmpty) {
      _invalid(_usernameFocus, 'Enter a username.');
      return;
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+$').hasMatch(email)) {
      _invalid(_emailFocus, 'Enter a valid email address.');
      return;
    }
    if (password.isEmpty) {
      _invalid(_passwordFocus, 'Enter your password.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _invalidField = null;
      loading = true;
      error = null;
    });
    final action = register ? 'register' : 'login';
    try {
      final response = await BackendApi.dio.post(
        '${Api.ServerUrl}/users/$action',
        data: {
          if (register) ...{'username': username, 'full_name': username},
          'email': email,
          'password': password,
        },
      );
      await BackendApi.debugAuthCookies('after $action');
      if (!mounted) return;
      final data = response.data;
      if (data is! Map || data['success'] != true) {
        setState(() => error = _failure(data, response.statusCode));
        return;
      }
      final verified = await BackendApi.verifySession();
      if (!mounted) return;
      if (verified) {
        TextInput.finishAutofillContext();
        context.go(PetalLinks.takePending() ?? '/');
      } else {
        setState(() {
          error = register
              ? 'Account created. Sign in to finish setting up Petal.'
              : 'Couldn’t load your account. Please try signing in again.';
          register = false;
        });
      }
    } on DioException catch (e) {
      if (!mounted) return;
      setState(
        () => error = _failure(e.response?.data, e.response?.statusCode),
      );
    } catch (_) {
      if (mounted)
        setState(
          () => error = 'Couldn’t complete your request. Please try again.',
        );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String _failure(dynamic data, int? status) {
    if (status == null)
      return 'Can’t reach Petal. Check your connection and try again.';
    if (status == 429) return 'Too many attempts. Wait a moment and try again.';
    if (status >= 500)
      return 'Petal is temporarily unavailable. Please try again later.';
    if (register &&
        (status == 403 ||
            (data is Map &&
                const {
                  'registration-disabled',
                  'registration-closed',
                }.contains(data['status'])))) {
      return 'New accounts are unavailable right now. If you already have an account, sign in.';
    }
    if (!register) return _credentialsError;
    if (status == 409 || (data is Map && data['status'] == 'already-exist')) {
      return 'This account already exists. Try signing in.';
    }
    if (data is Map) {
      final errors = data['errors'];
      final first = errors is List && errors.isNotEmpty ? errors.first : null;
      final field = first is Map ? first['field'] ?? first['path'] : null;
      if (field == 'username') return 'Choose a different username.';
      if (field == 'email') return 'Check your email address.';
      if (field == 'password')
        return 'Try a longer password with a mix of letters and numbers.';
    }
    return 'Couldn’t create your account. Check your details and try again.';
  }

  @override
  void dispose() {
    _usernameFocus.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    usernameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final compact = MediaQuery.sizeOf(context).width < 600;
    Widget feedback() => Padding(
      padding: const EdgeInsets.only(top: 8, left: 4, right: 4),
      child: Semantics(
        liveRegion: true,
        child: Text(
          error!,
          style: TextStyle(
            fontSize: 14,
            height: 1.3,
            color: Theme.of(context).brightness == Brightness.dark
                ? const Color(0xffffa6ae)
                : const Color(0xffa2152a),
          ),
        ),
      ),
    );
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!keyboard) ...[
          Center(
            child: SvgPicture.asset(
              'assets/images/logo-clean.svg',
              height: compact ? 84 : 68,
            ),
          ),
          const SizedBox(height: 20),
        ],
        Semantics(
          header: true,
          child: Text(
            register ? 'Create a Petal account' : 'Sign in to Petal',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: keyboard ? 22 : 28,
              letterSpacing: -.6,
              height: 1.15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        SizedBox(height: keyboard ? 16 : 32),
        if (register) ...[
          PetalTextField(
            key: const ValueKey('username'),
            controller: usernameController,
            prefixIcon: LucideIcons.user,
            onChanged: (_) => _edited(_usernameFocus),
            focusNode: _usernameFocus,
            autofillHints: const [AutofillHints.newUsername],
            enabled: !loading,
            placeholder: const Text('Username'),
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _emailFocus.requestFocus(),
          ),
          if (error != null && _invalidField == _usernameFocus) feedback(),
          const SizedBox(height: 14),
        ],
        PetalTextField(
          key: const ValueKey('email'),
          controller: emailController,
          prefixIcon: LucideIcons.mail,
          onChanged: (_) => _edited(_emailFocus),
          autofillHints: [
            register ? AutofillHints.email : AutofillHints.username,
          ],
          enabled: !loading,
          focusNode: _emailFocus,
          placeholder: const Text('Email address'),
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _passwordFocus.requestFocus(),
        ),
        if (error != null && _invalidField == _emailFocus) feedback(),
        const SizedBox(height: 14),
        PetalTextField(
          key: ValueKey('password-$register'),
          controller: passwordController,
          prefixIcon: LucideIcons.lock,
          onChanged: (_) => _edited(_passwordFocus),
          autofillHints: [
            register ? AutofillHints.newPassword : AutofillHints.password,
          ],
          enabled: !loading,
          focusNode: _passwordFocus,
          obscureText: true,
          placeholder: const Text('Password'),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
        if (error != null && _invalidField == _passwordFocus) feedback(),
        if (error != null && _invalidField == null) feedback(),
        if (!register && error == _credentialsError)
          PetalButton.text(
            onPressed: _signInHelp,
            child: const Text('Sign-in help'),
          ),
        const SizedBox(height: 22),
        PetalButton.primary(
          onPressed: loading ? null : _submit,
          child: loading
              ? PetalActivityIndicator(
                  strokeWidth: 2,
                  color: colors.primaryForeground,
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    register ? 'Create account' : 'Sign in',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 10),
        PetalButton.text(
          onPressed: loading
              ? null
              : () => setState(() {
                  FocusScope.of(context).unfocus();
                  _invalidField = null;
                  register = !register;
                  error = null;
                  passwordController.clear();
                }),
          child: Text(
            register ? 'Already a member? Sign in' : 'Create an account',
          ),
        ),
      ],
    );
    return PetalWelcome(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.symmetric(
            horizontal: 24,
            vertical: keyboard ? 8 : 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: AutofillGroup(
              onDisposeAction: AutofillContextAction.cancel,
              child: compact
                  ? content
                  : PetalCard(
                      padding: const EdgeInsets.all(32),
                      child: content,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
