import 'package:flutter/material.dart';
import 'api_client.dart';
import 'firebase_phone_auth.dart';
import 'widgets.dart';
import 'screens/login_screen.dart';
import 'screens/provider/provider_jobs_screen.dart';

void main() {
  runApp(const HireHelperPartnerApp());
}

class HireHelperPartnerApp extends StatelessWidget {
  const HireHelperPartnerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HireHelper Partner',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: primaryColor,
        appBarTheme: const AppBarTheme(backgroundColor: Colors.white, foregroundColor: Colors.black, elevation: 0.5),
      ),
      home: const SplashScreen(),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _decide();
  }

  Future<void> _decide() async {
    // Best-effort: without a real google-services.json this just leaves
    // firebaseReady false, and phone login quietly stays unavailable.
    await initFirebase();

    final api = ApiClient();
    await api.loadToken();

    if (!api.isLoggedIn) {
      _goTo(const LoginScreen());
      return;
    }

    try {
      final result = await api.get('/me');
      final role = result['user']['role'] as String;
      if (role == 'provider') {
        _goTo(const ProviderJobsScreen());
      } else {
        // A customer account somehow holds a session here (e.g. this app
        // was reinstalled over a customer login) -- this app is
        // professionals-only, so send them back to login rather than
        // showing a confusing, empty "My Jobs" screen.
        await api.clearSession();
        _goTo(const LoginScreen());
      }
    } catch (_) {
      // Token expired/revoked server-side -- back to login.
      await api.clearSession();
      _goTo(const LoginScreen());
    }
  }

  void _goTo(Widget screen) {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: primaryColor,
      body: Center(
        child: Text(
          'HireHelper Partner',
          style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
