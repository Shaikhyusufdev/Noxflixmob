import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../theme/app_theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _signupKey = GlobalKey<FormState>();
  final _loginKey = GlobalKey<FormState>();

  final _name = TextEditingController();
  final _signupEmail = TextEditingController();
  final _signupPass = TextEditingController();
  final _loginEmail = TextEditingController();
  final _loginPass = TextEditingController();

  bool _showLogin = false;
  bool _obscure = true;

  @override
  void dispose() {
    _name.dispose();
    _signupEmail.dispose();
    _signupPass.dispose();
    _loginEmail.dispose();
    _loginPass.dispose();
    super.dispose();
  }

  String? _validEmail(String? v) {
    final s = (v ?? '').trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s)) {
      return 'Valid email daalo';
    }
    return null;
  }

  String? _validPass(String? v) {
    if ((v ?? '').length < 6) return 'Password kam se kam 6 characters ka ho';
    return null;
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _createAccount() async {
    if (!_signupKey.currentState!.validate()) return;
    try {
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: _signupEmail.text.trim(),
        password: _signupPass.text,
      );
      await cred.user?.updateDisplayName(_name.text.trim());
      _snack('Account ban gaya');
      if (mounted) Navigator.of(context).pop();
    } on FirebaseAuthException catch (e) {
      _snack(_authMsg(e.code));
    } catch (e) {
      _snack('Kuch galat hua: $e');
    }
  }

  Future<void> _login() async {
    if (!_loginKey.currentState!.validate()) return;
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _loginEmail.text.trim(),
        password: _loginPass.text,
      );
      _snack('Login ho gaya');
      if (mounted) Navigator.of(context).pop();
    } on FirebaseAuthException catch (e) {
      _snack(_authMsg(e.code));
    } catch (e) {
      _snack('Kuch galat hua: $e');
    }
  }

  String _authMsg(String code) => switch (code) {
    'email-already-in-use' => 'Ye email pehle se registered hai',
    'invalid-email' => 'Email galat hai',
    'weak-password' => 'Password kam se kam 6 characters ka ho',
    'invalid-credential' || 'user-not-found' || 'wrong-password' =>
    'Email ya password galat hai',
    'network-request-failed' => 'Internet check karein',
    _ => 'Error: $code',
  };

  InputDecoration _dec(String label, IconData icon, {Widget? suffix}) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white60),
      prefixIcon: Icon(icon, color: Colors.white54),
      suffixIcon: suffix,
      filled: true,
      fillColor: AppTheme.surfaceDark,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppTheme.primaryNeon, width: 1.5),
      ),
    );
  }

  Widget _eyeIcon() {
    return IconButton(
      icon: Icon(
        _obscure ? Icons.visibility_off_rounded : Icons.visibility_rounded,
        color: Colors.white54,
      ),
      onPressed: () => setState(() => _obscure = !_obscure),
    );
  }

  Widget _primaryButton(String text, VoidCallback onTap) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.primaryNeon,
          foregroundColor: Colors.black,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onPressed: onTap,
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Account',
          style: TextStyle(fontWeight: FontWeight.w800, color: Colors.white),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ───────── Create account ─────────
              const Text(
                'Create account',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 20),
              Form(
                key: _signupKey,
                child: Column(
                  children: [
                    TextFormField(
                      controller: _name,
                      style: const TextStyle(color: Colors.white),
                      decoration: _dec('Name', Icons.person_outline_rounded),
                      validator: (v) => (v ?? '').trim().isEmpty ? 'Naam daalo' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _signupEmail,
                      keyboardType: TextInputType.emailAddress,
                      style: const TextStyle(color: Colors.white),
                      decoration: _dec('Email', Icons.mail_outline_rounded),
                      validator: _validEmail,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _signupPass,
                      obscureText: _obscure,
                      style: const TextStyle(color: Colors.white),
                      decoration: _dec('Password', Icons.lock_outline_rounded, suffix: _eyeIcon()),
                      validator: _validPass,
                    ),
                    const SizedBox(height: 20),
                    _primaryButton('Create account', _createAccount),
                  ],
                ),
              ),
              const SizedBox(height: 28),

              // ───────── Login ─────────
              const Divider(color: Colors.white12),
              const SizedBox(height: 16),
              SizedBox(
                height: 50,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.primaryNeon,
                    side: BorderSide(color: AppTheme.primaryNeon),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => setState(() => _showLogin = !_showLogin),
                  child: Text(
                    _showLogin ? 'Hide login' : 'Login',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ),
              ),

              if (_showLogin) ...[
                const SizedBox(height: 20),
                Form(
                  key: _loginKey,
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _loginEmail,
                        keyboardType: TextInputType.emailAddress,
                        style: const TextStyle(color: Colors.white),
                        decoration: _dec('Email', Icons.mail_outline_rounded),
                        validator: _validEmail,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _loginPass,
                        obscureText: _obscure,
                        style: const TextStyle(color: Colors.white),
                        decoration: _dec('Password', Icons.lock_outline_rounded, suffix: _eyeIcon()),
                        validator: _validPass,
                      ),
                      const SizedBox(height: 20),
                      _primaryButton('Login', _login),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}