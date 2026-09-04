import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'services/auth_service.dart';

// ── Light Theme Constants ────────────────────────────────────────────────
const _kBg = Color(0xFFF8F3EC);
const _kAccent = Color(0xFFE0862D);
const _kBorder = Color(0x33E0862D);
const _kTextPrimary = Color(0xFF2D2416);
const _kTextSecondary = Color(0xFF7A6A56);
const _kFieldFill = Color(0xFFFDF8F3);

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});
  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage>
    with SingleTickerProviderStateMixin {
  final _nameCtrl    = TextEditingController();
  final _emailCtrl   = TextEditingController();
  final _phoneCtrl   = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _passCtrl    = TextEditingController();
  final _confCtrl    = TextEditingController();
  final _formKey     = GlobalKey<FormState>();
  final _auth        = AuthService();

  bool _obscurePass  = true;
  bool _obscureConf  = true;
  bool _loading      = false;

  late final AnimationController _fadeCtrl;
  late final Animation<double>    _fadeAnim;
  late final Animation<Offset>    _slideAnim;

  @override
  void initState() {
    super.initState();
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ));
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 700));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.12), end: Offset.zero)
        .animate(CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOutCubic));
    _fadeCtrl.forward();
  }

  @override
  void dispose() {
    _nameCtrl.dispose(); _emailCtrl.dispose(); _phoneCtrl.dispose();
    _addressCtrl.dispose(); _passCtrl.dispose(); _confCtrl.dispose();
    _fadeCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _loading = true);
    try {
      await _auth.signUp(
        email:    _emailCtrl.text.trim(),
        password: _passCtrl.text,
        username: _nameCtrl.text.trim(),
        phone:    _phoneCtrl.text.trim(),
        address:  _addressCtrl.text.trim(),
      );
      if (!mounted) return;
      _snack('Welcome aboard! Please sign in.', isError: false);
      await Future.delayed(const Duration(seconds: 1));
      if (mounted) Navigator.of(context).pushReplacementNamed('/login');
    } on FirebaseAuthException catch (e) {
      if (mounted) _snack(_auth.getErrorMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String msg, {bool isError = true}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              24, 16, 24, MediaQuery.of(context).viewInsets.bottom + 32),
          child: FadeTransition(
            opacity: _fadeAnim,
            child: SlideTransition(
              position: _slideAnim,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Lottie ─────────────────────────────────────────────
                  Center(
                    child: SizedBox(
                      height: 140,
                      width: 140,
                      child: Lottie.asset('assets/animations/register.json'),
                    ),
                  ),
                  const SizedBox(height: 4),

                  // ── Title ──────────────────────────────────────────────
                  const Text('Create Account',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _kTextPrimary,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3)),
                  const SizedBox(height: 6),
                  Text('Join your neighbourhood community',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: _kTextSecondary, fontSize: 13)),

                  const SizedBox(height: 28),

                  // ── Form ───────────────────────────────────────────────
                  Form(
                    key: _formKey,
                    child: Column(children: [
                      _RegField(
                        ctrl: _nameCtrl,
                        label: 'Full Name',
                        icon: Icons.person_outline_rounded,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Enter your name';
                          if (v.trim().length < 3) return 'At least 3 characters';
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      _RegField(
                        ctrl: _emailCtrl,
                        label: 'University Email (@pondiuni.ac.in)',
                        icon: Icons.email_outlined,
                        keyboardType: TextInputType.emailAddress,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Enter your email';
                          if (!RegExp(r'^[^@]+@[^@]+\.[^@]+$').hasMatch(v.trim())) return 'Invalid email format';
                          if (!_auth.isValidPondiuniEmail(v.trim())) return 'Must be a @pondiuni.ac.in email';
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      _RegField(
                        ctrl: _phoneCtrl,
                        label: 'Phone Number',
                        icon: Icons.phone_outlined,
                        keyboardType: TextInputType.phone,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Enter your phone number';
                          if (v.length < 10) return 'Enter at least 10 digits';
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      _RegField(
                        ctrl: _addressCtrl,
                        label: 'Address',
                        icon: Icons.location_on_outlined,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Enter your address';
                          if (v.trim().length < 5) return 'Address too short';
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      _RegField(
                        ctrl: _passCtrl,
                        label: 'Password',
                        icon: Icons.lock_outline_rounded,
                        obscure: _obscurePass,
                        suffix: IconButton(
                          icon: Icon(
                            _obscurePass ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                            color: _kTextSecondary, size: 20),
                          onPressed: () => setState(() => _obscurePass = !_obscurePass),
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Enter a password';
                          if (v.length < 6) return 'At least 6 characters';
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      _RegField(
                        ctrl: _confCtrl,
                        label: 'Confirm Password',
                        icon: Icons.lock_outline_rounded,
                        obscure: _obscureConf,
                        suffix: IconButton(
                          icon: Icon(
                            _obscureConf ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                            color: _kTextSecondary, size: 20),
                          onPressed: () => setState(() => _obscureConf = !_obscureConf),
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Confirm your password';
                          if (v != _passCtrl.text) return 'Passwords do not match';
                          return null;
                        },
                      ),
                    ]),
                  ),

                  const SizedBox(height: 28),

                  // ── Register button ────────────────────────────────────
                  SizedBox(
                    height: 54,
                    child: ElevatedButton(
                      onPressed: _loading ? null : _handleRegister,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kAccent,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: _kAccent.withOpacity(0.5),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        elevation: 0,
                      ),
                      child: _loading
                          ? const SizedBox(width: 22, height: 22,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2.5))
                          : const Text('Create Account',
                              style: TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 16)),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ── Login link ─────────────────────────────────────────
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('Already have an account? ',
                      style: const TextStyle(color: _kTextSecondary, fontSize: 14)),
                    GestureDetector(
                      onTap: () => Navigator.of(context)
                          .pushReplacementNamed('/login'),
                      child: const Text('Sign In',
                          style: TextStyle(
                              color: _kAccent,
                              fontSize: 14,
                              fontWeight: FontWeight.w700)),
                    ),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Light input field ──────────────────────────────────────────────────────
class _RegField extends StatelessWidget {
  final TextEditingController ctrl;
  final String label;
  final IconData icon;
  final bool obscure;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String?)? validator;

  const _RegField({
    required this.ctrl,
    required this.label,
    required this.icon,
    this.obscure = false,
    this.suffix,
    this.keyboardType,
    this.inputFormatters,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: ctrl,
      obscureText: obscure,
      keyboardType: keyboardType,
      validator: validator,
      inputFormatters: inputFormatters,
      style: const TextStyle(color: _kTextPrimary, fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: _kTextSecondary, fontSize: 14),
        prefixIcon: Icon(icon, color: _kAccent.withOpacity(0.85), size: 20),
        suffixIcon: suffix,
        filled: true,
        fillColor: _kFieldFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _kBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _kAccent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.red.shade400),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.red.shade400, width: 1.5),
        ),
        errorStyle: TextStyle(color: Colors.red.shade500, fontSize: 12),
      ),
    );
  }
}
