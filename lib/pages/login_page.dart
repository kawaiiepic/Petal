import 'package:petal/router/petal_links.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:dio/dio.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final usernameController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final registrationTokenController = TextEditingController();

  bool loading = false;
  bool register = false;
  String? error;

  Future<void> handleLogin() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final email = emailController.text;
      final password = passwordController.text;
      BackendApi.authDebug('Starting login');
      final response = await BackendApi.dio.post(
        "${Api.ServerUrl}/users/login",
        data: {"email": email, "password": password},
      );

      await BackendApi.debugAuthCookies('after login');
      if (response.data["success"] != true) {
        if (mounted) setState(() => error = 'Invalid email or password.');
        return;
      }
      final verified = await BackendApi.verifySession();
      if (!mounted) return;
      if (verified) {
        context.go(PetalLinks.takePending() ?? '/');
      } else {
        setState(() => error =
            'Session verification failed. See [Petal auth] debug messages.');
      }
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        final d = e.response?.data;
        error = d is Map
            ? (d['errors']?[0]?['message'] ?? d['error'] ?? d['message'])
                  ?.toString()
            : e.message;
      });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> handleRegister() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final username = usernameController.text;
      final email = emailController.text;
      final password = passwordController.text;
      final token = registrationTokenController.text.trim();
      final response = await BackendApi.dio.post(
        "${Api.ServerUrl}/users/register",
        data: {
          "username": username,
          "email": email,
          "full_name": username,
          "password": password,
          "token": token,
        },
      );

      await BackendApi.debugAuthCookies('after registration');

      if (response.data["status"] == "already-exist")
        throw Exception("Account already exist");
      if (response.data["success"] != true) {
        throw Exception(response.data["error"] ?? "Registration failed");
      }
      final verified = await BackendApi.verifySession();
      if (!mounted) return;
      if (verified) {
        context.go(PetalLinks.takePending() ?? '/');
      } else {
        setState(() => error =
            'Session verification failed. See [Petal auth] debug messages.');
      }
    } on DioException catch (e) {
      if (!mounted) return;
      final data = e.response?.data;
      setState(() => error = data is Map && data['error'] is String
          ? data['error'] as String : 'Registration failed. Check your details and token.');
    } catch (_) {
      if (!mounted) return;
      setState(() => error = 'Registration failed. Check your details and token.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    usernameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    registrationTokenController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  register ? "Register" : "Login",
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 24),
                if (register) ...[
                  PetalTextField(
                    controller: usernameController,
                    placeholder: Text('Username'),
                    onSubmitted: (value) => loading
                        ? null
                        : (register ? handleRegister() : handleLogin()),
                    // decoration: const InputDecoration(labelText: "Username", border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 16),
                ],
                PetalTextField(
                  controller: emailController,
                  placeholder: Text('Email'),
                  keyboardType: TextInputType.emailAddress,
                  onSubmitted: (value) => loading
                      ? null
                      : (register ? handleRegister() : handleLogin()),
                  // decoration: const InputDecoration(labelText: "Email", border: OutlineInputBorder()),
                ),
                const SizedBox(height: 16),
                PetalTextField(
                  controller: passwordController,
                  obscureText: true,
                  placeholder: Text('Password'),
                  onSubmitted: (value) => loading
                      ? null
                      : (register ? handleRegister() : handleLogin()),
                  // decoration: const InputDecoration(labelText: "Password", border: OutlineInputBorder()),
                ),
                if (register) ...[
                  const SizedBox(height: 16),
                  PetalTextField(
                    controller: registrationTokenController,
                    placeholder: Text('Registration Token'),
                    obscureText: true,
                    onSubmitted: (value) => loading
                        ? null
                        : (register ? handleRegister() : handleLogin()),
                    // decoration: const InputDecoration(labelText: "Registration Token", border: OutlineInputBorder()),
                  ),
                ],
                const SizedBox(height: 16),
                if (error != null)
                  Text(error!, style: const TextStyle(color: Colors.red)),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: PetalButton.primary(
                    onPressed: loading
                        ? null
                        : (register ? handleRegister : handleLogin),
                    child: loading
                        ? const Center(
                            child: PetalActivityIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(register ? "Register" : "Login"),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: PetalButton.text(
                    onPressed: loading
                        ? null
                        : () {
                            setState(() {
                              register = !register;
                              error = null;
                              registrationTokenController.clear();
                            });
                          },
                    child: Text(
                      register
                          ? "Already have an account? Login"
                          : "No account? Register",
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
