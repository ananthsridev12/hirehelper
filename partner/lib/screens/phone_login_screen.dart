import 'package:flutter/material.dart';
import '../api_client.dart';
import '../firebase_phone_auth.dart';
import '../widgets.dart';
import 'provider/provider_jobs_screen.dart';

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _cityController = TextEditingController();
  final _referralController = TextEditingController();
  final _otpController = TextEditingController();

  bool _codeSent = false;
  bool _loading = false;
  List<Map<String, dynamic>> _categories = [];
  final Set<int> _selectedCategoryIds = {};
  final _flow = PhoneAuthFlow();

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    try {
      final result = await ApiClient().get('/categories');
      setState(() => _categories = List<Map<String, dynamic>>.from(result['categories'] as List));
    } catch (_) {
      // Non-fatal: the category checklist just won't have options yet.
    }
  }

  Future<void> _sendCode() async {
    final phone = _phoneController.text.trim();
    if (phone.isEmpty) {
      showError(context, 'Please enter your phone number, including country code (e.g. +91XXXXXXXXXX).');
      return;
    }
    if (_cityController.text.trim().isEmpty || _selectedCategoryIds.isEmpty) {
      showError(context, 'Please enter your city and select at least one service category.');
      return;
    }
    setState(() => _loading = true);
    try {
      await _flow.sendCode(phone);
      if (mounted) setState(() => _codeSent = true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verifyCode() async {
    if (_otpController.text.trim().isEmpty) {
      showError(context, 'Please enter the code we sent you.');
      return;
    }
    setState(() => _loading = true);
    final api = ApiClient();
    try {
      final idToken = await _flow.verifyCode(_otpController.text.trim());
      final result = await api.post('/phone-verify', {
        'id_token': idToken,
        'name': _nameController.text.trim(),
        'role': 'provider',
        'city': _cityController.text.trim(),
        'categories': _selectedCategoryIds.toList(),
        'referral_code': _referralController.text.trim(),
        'device_label': 'flutter-partner-app',
      });
      final user = result['user'] as Map<String, dynamic>;
      if (user['role'] != 'provider') {
        try {
          await api.post('/logout');
        } catch (_) {
          // Best-effort -- we're discarding this session either way.
        }
        await api.clearSession();
        if (mounted) {
          showError(context, 'This app is for registered service professionals. Customers should use the HireHelper app instead.');
        }
        return;
      }
      await api.saveSession(user, result['token'] as String);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const ProviderJobsScreen()), (route) => false);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!firebaseReady) {
      return Scaffold(
        appBar: AppBar(title: const Text('Phone login')),
        body: const Padding(
          padding: EdgeInsets.all(24),
          child: Center(
            child: Text(
              "Phone login isn't set up for this app yet. Please log in with email and password instead.",
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(_codeSent ? 'Enter the code' : 'Continue with phone')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _codeSent ? _buildOtpStep() : _buildPhoneStep(),
        ),
      ),
    );
  }

  List<Widget> _buildPhoneStep() {
    return [
      TextField(controller: _nameController, decoration: const InputDecoration(labelText: 'Full name', border: OutlineInputBorder())),
      const SizedBox(height: 16),
      TextField(
        controller: _phoneController,
        keyboardType: TextInputType.phone,
        decoration: const InputDecoration(labelText: 'Phone', hintText: '+91XXXXXXXXXX', border: OutlineInputBorder()),
      ),
      const SizedBox(height: 16),
      TextField(controller: _cityController, decoration: const InputDecoration(labelText: 'City you serve', border: OutlineInputBorder())),
      const SizedBox(height: 16),
      TextField(
        controller: _referralController,
        textCapitalization: TextCapitalization.characters,
        decoration: const InputDecoration(
          labelText: 'Referral code (optional)',
          helperText: "Got a code from a friend? You'll both get a wallet bonus.",
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 16),
      const Align(alignment: Alignment.centerLeft, child: Text('Service categories', style: TextStyle(fontWeight: FontWeight.w600))),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: _categories.map((c) {
          final id = c['id'] as int;
          final selected = _selectedCategoryIds.contains(id);
          return FilterChip(
            label: Text(c['name'] as String),
            selected: selected,
            onSelected: (v) => setState(() => v ? _selectedCategoryIds.add(id) : _selectedCategoryIds.remove(id)),
          );
        }).toList(),
      ),
      const SizedBox(height: 24),
      FilledButton(
        onPressed: _loading ? null : _sendCode,
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
        child: _loading
            ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Text('Send code'),
      ),
      const SizedBox(height: 8),
      const Text(
        'An existing account with this phone number just logs in -- the details above are only used to create a new one.',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.grey, fontSize: 12),
      ),
    ];
  }

  List<Widget> _buildOtpStep() {
    return [
      Text('Enter the code sent to ${_phoneController.text.trim()}', textAlign: TextAlign.center),
      const SizedBox(height: 20),
      TextField(
        controller: _otpController,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 22, letterSpacing: 4),
        decoration: const InputDecoration(labelText: 'Verification code', border: OutlineInputBorder()),
      ),
      const SizedBox(height: 24),
      FilledButton(
        onPressed: _loading ? null : _verifyCode,
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
        child: _loading
            ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Text('Verify & continue'),
      ),
      const SizedBox(height: 16),
      TextButton(
        onPressed: _loading ? null : () => setState(() => _codeSent = false),
        child: const Text('Change phone number'),
      ),
    ];
  }
}
