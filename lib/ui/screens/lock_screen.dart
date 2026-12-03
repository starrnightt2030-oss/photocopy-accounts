import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../services/auth_service.dart';
import '../../services/settings.dart';
import '../../services/sound_service.dart';

/// PIN pad + fingerprint. In [setup] mode it asks for a new PIN twice.
class LockScreen extends StatefulWidget {
  final bool setup;
  final VoidCallback onUnlocked;
  const LockScreen({super.key, this.setup = false, required this.onUnlocked});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> with SingleTickerProviderStateMixin {
  String _pin = '';
  String? _first; // setup: first entry
  String? _error;
  bool _bioAvailable = false;
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  AuthService get _auth => context.read<AuthService>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initBio());
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  Future<void> _initBio() async {
    if (widget.setup) return;
    final ok = context.read<AppSettings>().biometric && await _auth.biometricAvailable();
    if (!mounted) return;
    setState(() => _bioAvailable = ok);
    if (ok) _bio();
  }

  Future<void> _bio() async {
    if (_unlocked) return;
    if (await _auth.authenticateBiometric()) _unlock();
  }

  bool _unlocked = false;

  void _unlock() {
    if (!mounted || _unlocked) return;
    _unlocked = true;
    context.read<SoundService>().play(AppSound.unlock);
    widget.onUnlocked();
  }

  void _press(String d) {
    if (_pin.length >= 4) return;
    HapticFeedback.selectionClick();
    setState(() {
      _pin += d;
      _error = null;
    });
    if (_pin.length == 4) _submit();
  }

  void _back() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Future<void> _fail(String msg) async {
    HapticFeedback.heavyImpact();
    _shake.forward(from: 0);
    setState(() {
      _error = msg;
      _pin = '';
    });
  }

  Future<void> _submit() async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (widget.setup) {
      if (_first == null) {
        setState(() {
          _first = _pin;
          _pin = '';
        });
        return;
      }
      if (_first != _pin) {
        _first = null;
        await _fail('الرقمين مش زي بعض، ابدأ تاني');
        return;
      }
      await _auth.setPin(_pin);
      _unlock();
      return;
    }
    if (await _auth.checkPin(_pin)) {
      _unlock();
    } else {
      await _fail('الرقم السري غلط');
    }
  }

  String get _hint {
    if (_error != null) return _error!;
    if (widget.setup) return _first == null ? 'اختار رقم سري من 4 أرقام' : 'اكتب الرقم السري تاني للتأكيد';
    return _bioAvailable ? 'افتح بالبصمة أو الرقم السري' : 'اكتب الرقم السري';
  }

  @override
  Widget build(BuildContext context) {
    final keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9'];
    return Scaffold(
      backgroundColor: AppColors.navy,
      appBar: Navigator.canPop(context)
          ? AppBar(backgroundColor: AppColors.navy, foregroundColor: Colors.white, elevation: 0, scrolledUnderElevation: 0)
          : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(color: AppColors.teal, borderRadius: BorderRadius.circular(24)),
                child: const Icon(Icons.print_outlined, size: 38, color: AppColors.navyInk),
              ),
              const SizedBox(height: 14),
              const Text('حسابات التصوير', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text(_hint, style: TextStyle(color: _error != null ? const Color(0xFFFFB4B4) : AppColors.onNavyMuted, fontSize: 14)),
              const SizedBox(height: 26),
              AnimatedBuilder(
                animation: _shake,
                builder: (_, child) {
                  final t = _shake.value;
                  final dx = t == 0 ? 0.0 : 10 * (1 - t) * ((t * 10).floor().isEven ? 1 : -1);
                  return Transform.translate(offset: Offset(dx, 0), child: child);
                },
                child: Semantics(
                  label: 'تم كتابة ${_pin.length} من 4',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    textDirection: TextDirection.ltr,
                    children: [
                      for (var i = 0; i < 4; i++)
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 8),
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i < _pin.length ? AppColors.teal : Colors.transparent,
                            border: Border.all(color: AppColors.teal, width: 2),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 30),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Wrap(
                  spacing: 24,
                  runSpacing: 14,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final k in keys) _Key(label: k, onTap: () => _press(k)),
                    _bioAvailable
                        ? _Key(icon: Icons.fingerprint, filled: true, semantic: 'الدخول بالبصمة', onTap: _bio)
                        : const SizedBox(width: 72, height: 72),
                    _Key(label: '0', onTap: () => _press('0')),
                    _Key(icon: Icons.backspace_outlined, plain: true, semantic: 'مسح رقم', onTap: _back),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Key extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final bool filled;
  final bool plain;
  final String? semantic;
  final VoidCallback onTap;
  const _Key({this.label, this.icon, this.filled = false, this.plain = false, this.semantic, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semantic ?? label,
      child: Material(
        color: filled ? AppColors.teal : (plain ? Colors.transparent : Colors.white.withValues(alpha: 0.08)),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 72,
            height: 72,
            child: Center(
              child: label != null
                  ? Text(label!, style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w500))
                  : Icon(icon, size: 30, color: filled ? AppColors.navyInk : Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}
