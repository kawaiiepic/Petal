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

  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();

  Future<void> _submit() async {
    if (loading) return;
    final username = usernameController.text.trim();
    final email = emailController.text.trim();
    final password = passwordController.text;
    if (register && username.isEmpty) {
      setState(() => error = 'Enter a username.');
      return;
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+$').hasMatch(email)) {
      setState(() => error = 'Enter a valid email address.');
      _emailFocus.requestFocus();
      return;
    }
    if (password.isEmpty) {
      setState(() => error = 'Enter your password.');
      _passwordFocus.requestFocus();
      return;
    }
    setState(() {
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
        setState(
          () => error = 'Couldn’t verify your session. Please sign in again.',
        );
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
    if (!register) return 'Check your email and password and try again.';
    if (status == 409 || (data is Map && data['status'] == 'already-exist')) {
      return 'This account already exists. Try signing in.';
    }
    if (data is Map) {
      final errors = data['errors'];
      final first = errors is List && errors.isNotEmpty ? errors.first : null;
      final message = first is Map ? first['message'] : data['error'];
      if (message is String &&
          message.trim().isNotEmpty &&
          message.length <= 180)
        return message;
    }
    return 'Couldn’t create your account. Check your details and try again.';
  }

  @override
  void dispose() {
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
    return Scaffold(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(-.35, -.4),
            radius: .95,
            colors: [
              Color.alphaBlend(const Color(0x30ed537c), colors.background),
              Color.alphaBlend(
                colors.primary.withValues(alpha: .10),
                colors.background,
              ),
              colors.background,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 416),
                child: AutofillGroup(
                  onDisposeAction: AutofillContextAction.cancel,
                  child: PetalCard(
                    padding: EdgeInsets.all(
                      MediaQuery.sizeOf(context).width < 400 ? 16 : 28,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: SvgPicture.asset(
                            'assets/images/logo-clean.svg',
                            height: 56,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          register
                              ? 'Create a Petal account'
                              : 'Sign in to Petal',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 28),
                        if (register) ...[
                          PetalTextField(
                            key: const ValueKey('username'),
                            controller: usernameController,
                            autofillHints: const [AutofillHints.newUsername],
                            enabled: !loading,
                            placeholder: const Text('Username'),
                            textInputAction: TextInputAction.next,
                            onSubmitted: (_) => _emailFocus.requestFocus(),
                          ),
                          const SizedBox(height: 14),
                        ],
                        PetalTextField(
                          key: const ValueKey('email'),
                          controller: emailController,
                          autofillHints: [
                            register
                                ? AutofillHints.email
                                : AutofillHints.username,
                          ],
                          enabled: !loading,
                          focusNode: _emailFocus,
                          placeholder: const Text('Email address'),
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          onSubmitted: (_) => _passwordFocus.requestFocus(),
                        ),
                        const SizedBox(height: 14),
                        PetalTextField(
                          key: ValueKey('password-$register'),
                          controller: passwordController,
                          autofillHints: [
                            register
                                ? AutofillHints.newPassword
                                : AutofillHints.password,
                          ],
                          enabled: !loading,
                          focusNode: _passwordFocus,
                          obscureText: true,
                          placeholder: const Text('Password'),
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                        ),
                        if (error != null) ...[
                          const SizedBox(height: 14),
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              error!,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color:
                                    Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? const Color(0xffff969e)
                                    : const Color(0xffab1528),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 22),
                        PetalButton.primary(
                          onPressed: loading ? null : _submit,
                          child: loading
                              ? PetalActivityIndicator(
                                  strokeWidth: 2,
                                  color: colors.primaryForeground,
                                )
                              : Text(register ? 'Create account' : 'Sign in'),
                        ),
                        const SizedBox(height: 10),
                        PetalButton.text(
                          onPressed: loading
                              ? null
                              : () => setState(() {
                                  register = !register;
                                  error = null;
                                  passwordController.clear();
                                }),
                          child: Text(
                            register
                                ? 'Already a member? Sign in'
                                : 'Create an account',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
