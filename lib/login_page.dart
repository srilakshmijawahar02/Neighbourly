import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';

import 'services/auth_service.dart';

const _kBg = Color(0xFFF8F3EC);
const _kCard = Colors.white;
const _kAccent = Color(0xFFE0862D);
const _kBorder = Color(0x33E0862D);
const _kTextPrimary = Color(0xFF2D2416);
const _kTextSecondary = Color(0xFF7A6A56);
const _kFieldFill = Color(0xFFFDF8F3);

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> with TickerProviderStateMixin {
  int _tab = 0;

  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _emailFormKey = GlobalKey<FormState>();
  bool _obscure = true;
  bool _emailLoading = false;

  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  bool _codeSent = false;
  String? _verificationId;
  bool _phoneLoading = false;

  final _auth = AuthService();

  late final AnimationController _fadeCtrl;
  late final Animation<double> _fadeAnim;
  late final AnimationController _slideCtrl;
  late final Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ));
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _slideCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.12), end: Offset.zero)
        .animate(CurvedAnimation(parent: _slideCtrl, curve: Curves.easeOutCubic));
    _fadeCtrl.forward();
    _slideCtrl.forward();
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    _fadeCtrl.dispose();
    _slideCtrl.dispose();
    super.dispose();
  }

  void _switchTab(int i) {
    setState(() {
      _tab = i;
      if (i == 1) {
        _codeSent = false;
      }
    });
  }

  Future<void> _handleLogin() async {
    if (!(_emailFormKey.currentState?.validate() ?? false)) return;
    setState(() => _emailLoading = true);
    try {
      await _auth.signIn(
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text,
      );
      if (mounted) Navigator.of(context).pushReplacementNamed('/dashboard');
    } on FirebaseAuthException catch (e) {
      if (mounted) _snack(_auth.getErrorMessage(e));
    } finally {
      if (mounted) setState(() => _emailLoading = false);
    }
  }

  Future<void> _sendOtp() async {
    final phone = _phoneCtrl.text.trim();
    if (phone.isEmpty || !phone.startsWith('+')) {
      _snack('Enter phone with country code (e.g. +91XXXXXXXXXX)');
      return;
    }
    setState(() => _phoneLoading = true);
    await _auth.verifyPhone(
      phoneNumber: phone,
      onCodeSent: (vId) {
        if (!mounted) return;
        setState(() {
          _verificationId = vId;
          _codeSent = true;
          _phoneLoading = false;
        });
        _snack('OTP sent!', isError: false);
      },
      onFailed: (e) {
        if (!mounted) return;
        setState(() => _phoneLoading = false);
        _snack('Failed: ${e.message}');
      },
      onAutoVerified: (credential) async {
        try {
          await FirebaseAuth.instance.signInWithCredential(credential);
          if (mounted) Navigator.of(context).pushReplacementNamed('/dashboard');
        } catch (_) {}
      },
    );
  }

  Future<void> _verifyOtp() async {
    final otp = _otpCtrl.text.trim();
    if (otp.length != 6) {
      _snack('Enter the 6-digit OTP');
      return;
    }
    if (_verificationId == null) return;

    setState(() => _phoneLoading = true);
    try {
      await _auth.signInWithOtp(
        verificationId: _verificationId!,
        smsCode: otp,
      );
      if (mounted) Navigator.of(context).pushReplacementNamed('/dashboard');
    } on FirebaseAuthException catch (e) {
      if (mounted) _snack(_auth.getErrorMessage(e));
    } finally {
      if (mounted) setState(() => _phoneLoading = false);
    }
  }

  void _snack(String msg, {bool isError = true}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Scaffold(
      backgroundColor: _kBg,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, 16, 24, bottom + 32),
          child: FadeTransition(
            opacity: _fadeAnim,
            child: SlideTransition(
              position: _slideAnim,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 400),
                      transitionBuilder: (child, anim) =>
                          FadeTransition(opacity: anim, child: child),
                      child: SizedBox(
                        key: ValueKey(_tab),
                        height: 160,
                        width: 160,
                        child: Lottie.asset(
                          _tab == 0
                              ? 'assets/animations/login.json'
                              : 'assets/animations/Verify Phone Number.json',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    transitionBuilder: (child, anim) =>
                        FadeTransition(opacity: anim, child: child),
                    child: Text(
                      _tab == 0 ? 'Welcome Back' : 'Phone Verification',
                      key: ValueKey('title$_tab'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _kTextPrimary,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    transitionBuilder: (child, anim) =>
                        FadeTransition(opacity: anim, child: child),
                    child: Text(
                      _tab == 0
                          ? 'Sign in to your neighbourhood'
                          : 'We\'ll send a code to verify your number',
                      key: ValueKey('sub$_tab'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _kTextSecondary,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Container(
                    decoration: BoxDecoration(
                      color: _kCard,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _kBorder),
                    ),
                    padding: const EdgeInsets.all(4),
                    child: Row(
                      children: [
                        _TabBtn(
                          label: 'Email',
                          icon: Icons.email_outlined,
                          selected: _tab == 0,
                          onTap: () => _switchTab(0),
                        ),
                        _TabBtn(
                          label: 'Phone OTP',
                          icon: Icons.phone_android_outlined,
                          selected: _tab == 1,
                          onTap: () => _switchTab(1),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    transitionBuilder: (child, anim) =>
                        FadeTransition(opacity: anim, child: child),
                    child: _tab == 0
                        ? _EmailForm(
                            key: const ValueKey('email'),
                            emailCtrl: _emailCtrl,
                            passwordCtrl: _passwordCtrl,
                            formKey: _emailFormKey,
                            obscure: _obscure,
                            loading: _emailLoading,
                            onObscureToggle: () =>
                                setState(() => _obscure = !_obscure),
                            onSubmit: _handleLogin,
                          )
                        : _PhoneForm(
                            key: const ValueKey('phone'),
                            phoneCtrl: _phoneCtrl,
                            otpCtrl: _otpCtrl,
                            codeSent: _codeSent,
                            loading: _phoneLoading,
                            onSend: _sendOtp,
                            onVerify: _verifyOtp,
                            onBack: () => setState(() => _codeSent = false),
                          ),
                  ),
                  const SizedBox(height: 28),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'Don\'t have an account? ',
                        style: TextStyle(color: _kTextSecondary, fontSize: 14),
                      ),
                      GestureDetector(
                        onTap: () =>
                            Navigator.of(context).pushReplacementNamed('/register'),
                        child: const Text(
                          'Sign Up',
                          style: TextStyle(
                            color: _kAccent,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _TabBtn({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: selected ? _kAccent : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: _kAccent.withOpacity(0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? Colors.white : _kTextSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : _kTextSecondary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  final TextEditingController ctrl;
  final String label;
  final IconData icon;
  final bool obscure;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;

  const _Field({
    required this.ctrl,
    required this.label,
    required this.icon,
    this.obscure = false,
    this.suffix,
    this.keyboardType,
    this.validator,
    this.inputFormatters,
    this.maxLength,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: ctrl,
      obscureText: obscure,
      keyboardType: keyboardType,
      validator: validator,
      inputFormatters: inputFormatters,
      maxLength: maxLength,
      style: const TextStyle(color: _kTextPrimary, fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: _kTextSecondary, fontSize: 14),
        prefixIcon: Icon(icon, color: _kAccent.withOpacity(0.85), size: 20),
        suffixIcon: suffix,
        counterText: '',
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

class _PrimaryBtn extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onTap;

  const _PrimaryBtn({
    required this.label,
    required this.loading,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton(
        onPressed: loading ? null : onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: _kAccent,
          foregroundColor: Colors.white,
          disabledBackgroundColor: _kAccent.withOpacity(0.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          elevation: 0,
        ),
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.5,
                ),
              )
            : Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
      ),
    );
  }
}

class _EmailForm extends StatelessWidget {
  final TextEditingController emailCtrl;
  final TextEditingController passwordCtrl;
  final GlobalKey<FormState> formKey;
  final bool obscure;
  final bool loading;
  final VoidCallback onObscureToggle;
  final VoidCallback onSubmit;

  const _EmailForm({
    super.key,
    required this.emailCtrl,
    required this.passwordCtrl,
    required this.formKey,
    required this.obscure,
    required this.loading,
    required this.onObscureToggle,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Field(
            ctrl: emailCtrl,
            label: 'Email',
            icon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            validator: (v) {
              if (v == null || v.trim().isEmpty) return 'Enter your email';
              if (!RegExp(r'^[\w\-.]+@([\w-]+\.)+[\w-]{2,}$').hasMatch(v.trim())) {
                return 'Enter a valid email address';
              }
              return null;
            },
          ),
          const SizedBox(height: 14),
          _Field(
            ctrl: passwordCtrl,
            label: 'Password',
            icon: Icons.lock_outline_rounded,
            obscure: obscure,
            suffix: IconButton(
              icon: Icon(
                obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                color: _kTextSecondary,
                size: 20,
              ),
              onPressed: onObscureToggle,
            ),
            validator: (v) {
              if (v == null || v.isEmpty) return 'Enter your password';
              if (v.length < 6) return 'Password must be at least 6 characters';
              return null;
            },
          ),
          const SizedBox(height: 24),
          _PrimaryBtn(label: 'Sign In', loading: loading, onTap: onSubmit),
        ],
      ),
    );
  }
}

class _PhoneForm extends StatelessWidget {
  final TextEditingController phoneCtrl;
  final TextEditingController otpCtrl;
  final bool codeSent;
  final bool loading;
  final VoidCallback onSend;
  final VoidCallback onVerify;
  final VoidCallback onBack;

  const _PhoneForm({
    super.key,
    required this.phoneCtrl,
    required this.otpCtrl,
    required this.codeSent,
    required this.loading,
    required this.onSend,
    required this.onVerify,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      transitionBuilder: (child, anim) =>
          FadeTransition(opacity: anim, child: child),
      child: codeSent
          ? _OtpStep(
              key: const ValueKey('otp'),
              otpCtrl: otpCtrl,
              loading: loading,
              onVerify: onVerify,
              onBack: onBack,
            )
          : _PhoneStep(
              key: const ValueKey('phone'),
              phoneCtrl: phoneCtrl,
              loading: loading,
              onSend: onSend,
            ),
    );
  }
}

class _PhoneStep extends StatelessWidget {
  final TextEditingController phoneCtrl;
  final bool loading;
  final VoidCallback onSend;

  const _PhoneStep({
    super.key,
    required this.phoneCtrl,
    required this.loading,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Field(
          ctrl: phoneCtrl,
          label: 'Phone number (e.g. +91XXXXXXXXXX)',
          icon: Icons.phone_outlined,
          keyboardType: TextInputType.phone,
        ),
        const SizedBox(height: 10),
        const Text(
          'Include your country code',
          style: TextStyle(color: _kTextSecondary, fontSize: 12),
        ),
        const SizedBox(height: 24),
        _PrimaryBtn(label: 'Send OTP', loading: loading, onTap: onSend),
      ],
    );
  }
}

class _OtpStep extends StatelessWidget {
  final TextEditingController otpCtrl;
  final bool loading;
  final VoidCallback onVerify;
  final VoidCallback onBack;

  const _OtpStep({
    super.key,
    required this.otpCtrl,
    required this.loading,
    required this.onVerify,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.green.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.green.withOpacity(0.25)),
          ),
          child: Row(
            children: [
              Icon(
                Icons.check_circle_outline_rounded,
                color: Colors.green.shade600,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                'OTP sent to your phone',
                style: TextStyle(
                  color: Colors.green.shade700,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _Field(
          ctrl: otpCtrl,
          label: '6-digit OTP',
          icon: Icons.pin_outlined,
          keyboardType: TextInputType.number,
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
        const SizedBox(height: 24),
        _PrimaryBtn(label: 'Verify & Sign In', loading: loading, onTap: onVerify),
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: loading ? null : onBack,
          icon: const Icon(Icons.arrow_back_rounded, size: 16),
          label: const Text('Change number'),
          style: TextButton.styleFrom(foregroundColor: _kTextSecondary),
        ),
      ],
    );
  }
}
