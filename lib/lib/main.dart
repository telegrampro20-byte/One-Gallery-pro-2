// One Gallery Pro - liquid glass photo, video & file manager (core).
// Part 1 of 2. Pair with lib/editor.dart.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'editor.dart';

// ──────────────────────────────────────────────────────────────
//  ENTRY
// ──────────────────────────────────────────────────────────────

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runZonedGuarded(() {
    runApp(const OneGalleryApp());
  }, (error, stack) {
    debugPrint('Uncaught: $error');
  });
}

// ──────────────────────────────────────────────────────────────
//  THEME CONTROLLER (Light / Dark / System + accent + glass + motion)
// ──────────────────────────────────────────────────────────────

class ThemeController extends ChangeNotifier {
  ThemeMode _mode = ThemeMode.system;
  Color _accent = const Color(0xFF3D7CFF);
  bool _reducedMotion = false;
  double _glassOpacity = 0.55;
  bool _highGloss = true;

  ThemeMode get mode => _mode;
  Color get accent => _accent;
  bool get reducedMotion => _reducedMotion;
  double get glassOpacity => _glassOpacity;
  bool get highGloss => _highGloss;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _mode = ThemeMode.values[p.getInt('themeMode') ?? 0];
    _accent = Color(p.getInt('accent') ?? 0xFF3D7CFF);
    _reducedMotion = p.getBool('reducedMotion') ?? false;
    _glassOpacity = p.getDouble('glassOpacity') ?? 0.55;
    _highGloss = p.getBool('highGloss') ?? true;
    notifyListeners();
  }

  Future<void> setMode(ThemeMode m) async {
    _mode = m;
    notifyListeners();
    (await SharedPreferences.getInstance()).setInt('themeMode', m.index);
  }

  Future<void> setAccent(Color c) async {
    _accent = c;
    notifyListeners();
    (await SharedPreferences.getInstance()).setInt('accent', c.value);
  }

  Future<void> setReducedMotion(bool v) async {
    _reducedMotion = v;
    notifyListeners();
    (await SharedPreferences.getInstance()).setBool('reducedMotion', v);
  }

  Future<void> setGlassOpacity(double v) async {
    _glassOpacity = v;
    notifyListeners();
    (await SharedPreferences.getInstance()).setDouble('glassOpacity', v);
  }

  Future<void> setHighGloss(bool v) async {
    _highGloss = v;
    notifyListeners();
    (await SharedPreferences.getInstance()).setBool('highGloss', v);
  }
}

final themeController = ThemeController();

// ──────────────────────────────────────────────────────────────
//  APP ROOT
// ──────────────────────────────────────────────────────────────

class OneGalleryApp extends StatefulWidget {
  const OneGalleryApp({super.key});
  @override
  State<OneGalleryApp> createState() => _OneGalleryAppState();
}

class _OneGalleryAppState extends State<OneGalleryApp> {
  @override
  void initState() {
    super.initState();
    themeController.load();
    themeController.addListener(_rebuild);
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    themeController.removeListener(_rebuild);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = themeController.accent;
    const bgLight = Color(0xFFF2F1F6);
    const bgDark = Color(0xFF07070B);

    ThemeData base(Brightness b) {
      final isDark = b == Brightness.dark;
      TextTheme textTheme;
      try {
        textTheme = GoogleFonts.interTextTheme(
          isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme,
        );
      } catch (_) {
        textTheme = isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme;
      }
      return ThemeData(
        useMaterial3: true,
        brightness: b,
        scaffoldBackgroundColor: isDark ? bgDark : bgLight,
        colorScheme: ColorScheme.fromSeed(
          seedColor: accent,
          brightness: b,
          surface: isDark ? const Color(0xFF111118) : Colors.white,
        ),
        textTheme: textTheme.apply(
          bodyColor: isDark ? Colors.white : const Color(0xFF0B0B10),
          displayColor: isDark ? Colors.white : const Color(0xFF0B0B10),
        ),
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
      );
    }

    return MaterialApp(
      title: 'One Gallery',
      debugShowCheckedModeBanner: false,
      themeMode: themeController.mode,
      theme: base(Brightness.light),
      darkTheme: base(Brightness.dark),
      home: const _Boot(),
    );
  }
}

// ──────────────────────────────────────────────────────────────
//  BOOT
// ──────────────────────────────────────────────────────────────

class _Boot extends StatefulWidget {
  const _Boot();
  @override
  State<_Boot> createState() => _BootState();
}

class _BootState extends State<_Boot> {
  String _status = 'Starting One Gallery…';
  bool _ready = false;
  bool _denied = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    setState(() => _status = 'Requesting access…');
    try {
      final ps = await PhotoManager.requestPermissionExtend();
      if (!ps.hasAccess) {
        if (!mounted) return;
        setState(() {
          _denied = true;
          _status = 'Access required to show your gallery.';
        });
        return;
      }
      if (!mounted) return;
      setState(() => _status = 'Indexing library…');
      await MediaStore.instance.refresh();
    } catch (e) {
      if (mounted) setState(() => _status = 'Something went wrong. Pull to retry.');
      return;
    }
    if (mounted) setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return const AppLockGate(child: HomeShell());
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const AnimatedAurora(),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _AppMark(size: 84),
                const SizedBox(height: 24),
                Text(_status, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 16),
                if (_denied)
                  LiquidButton(label: 'Open settings', onTap: () => PhotoManager.openSetting())
                else
                  const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AppMark extends StatelessWidget {
  const _AppMark({this.size = 64});
  final double size;
  @override
  Widget build(BuildContext context) {
    final hsl = HSLColor.fromColor(themeController.accent);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * .28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [themeController.accent, hsl.withHue((hsl.hue + 60) % 360).toColor()],
        ),
        boxShadow: [
          BoxShadow(color: themeController.accent.withOpacity(.45), blurRadius: 30, spreadRadius: -4, offset: const Offset(0, 10)),
        ],
      ),
      child: const Icon(Icons.auto_awesome, color: Colors.white, size: 36),
    );
  }
}

// ──────────────────────────────────────────────────────────────
//  APP LOCK (biometric / pattern / PIN / password gate)
// ──────────────────────────────────────────────────────────────

class LockPrefs {
  static Future<String?> getMode() async =>
      (await SharedPreferences.getInstance()).getString('app_lock_mode');
  static Future<void> setMode(String? mode) async {
    final p = await SharedPreferences.getInstance();
    if (mode == null) {
      await p.remove('app_lock_mode');
    } else {
      await p.setString('app_lock_mode', mode);
    }
  }

  static Future<void> setSecret(String key, String raw) async {
    final hash = sha256.convert(utf8.encode(raw)).toString();
    (await SharedPreferences.getInstance()).setString(key, hash);
  }

  static Future<bool> checkSecret(String key, String raw) async {
    final p = await SharedPreferences.getInstance();
    final hash = p.getString(key);
    if (hash == null) return false;
    return hash == sha256.convert(utf8.encode(raw)).toString();
  }

  static Future<bool> hasSecret(String key) async =>
      (await SharedPreferences.getInstance()).containsKey(key);
}

class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key, required this.child});
  final Widget child;
  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  bool _locked = false;
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _check() async {
    final mode = await LockPrefs.getMode();
    setState(() {
      _locked = mode != null;
      _checked = true;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  @override
  Widget build(BuildContext context) {
    if (!_checked) return const SizedBox.shrink();
    if (!_locked) return widget.child;
    return UnlockScreen(onUnlocked: () => setState(() => _locked = false));
  }
}

class UnlockScreen extends StatefulWidget {
  const UnlockScreen({super.key, required this.onUnlocked});
  final VoidCallback onUnlocked;
  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<UnlockScreen> {
  String? _mode;
  final _input = TextEditingController();
  final List<Offset> _patternPoints = [];
  String _error = '';

  @override
  void initState() {
    super.initState();
    _loadMode();
  }

  Future<void> _loadMode() async {
    final m = await LockPrefs.getMode();
    setState(() => _mode = m);
    if (m == 'biometric') _tryBiometric();
  }

  Future<void> _tryBiometric() async {
    final auth = LocalAuthentication();
    try {
      final can = await auth.canCheckBiometrics || await auth.isDeviceSupported();
      if (!can) return;
      final ok = await auth.authenticate(
        localizedReason: 'Unlock One Gallery',
        options: const AuthenticationOptions(biometricOnly: false, stickyAuth: true),
      );
      if (ok) widget.onUnlocked();
    } catch (_) {}
  }

  Future<void> _checkPin() async {
    final ok = await LockPrefs.checkSecret('lock_pin', _input.text);
    if (ok) {
      widget.onUnlocked();
    } else {
      setState(() => _error = 'Wrong PIN');
    }
  }

  Future<void> _checkPassword() async {
    final ok = await LockPrefs.checkSecret('lock_password', _input.text);
    if (ok) {
      widget.onUnlocked();
    } else {
      setState(() => _error = 'Wrong password');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Stack(
        children: [
          const AnimatedAurora(),
          SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: _buildByMode(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildByMode() {
    switch (_mode) {
      case 'biometric':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.fingerprint_rounded, size: 72),
            const SizedBox(height: 16),
            const Text('Verifying biometrics…'),
            const SizedBox(height: 16),
            LiquidButton(label: 'Try again', icon: Icons.refresh_rounded, onTap: _tryBiometric),
          ],
        );
      case 'pattern':
        return _PatternUnlock(onUnlocked: widget.onUnlocked);
      case 'pin':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.pin_rounded, size: 56),
            const SizedBox(height: 16),
            Text('Enter PIN', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 16),
            SizedBox(
              width: 220,
              child: TextField(
                controller: _input,
                obscureText: true,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                decoration: InputDecoration(errorText: _error.isEmpty ? null : _error, border: const OutlineInputBorder()),
                onSubmitted: (_) => _checkPin(),
              ),
            ),
            const SizedBox(height: 16),
            LiquidButton(label: 'Unlock', primary: true, icon: Icons.lock_open_rounded, onTap: _checkPin),
          ],
        );
      case 'password':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.password_rounded, size: 56),
            const SizedBox(height: 16),
            Text('Enter password', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 16),
            SizedBox(
              width: 260,
              child: TextField(
                controller: _input,
                obscureText: true,
                textAlign: TextAlign.center,
                decoration: InputDecoration(errorText: _error.isEmpty ? null : _error, border: const OutlineInputBorder()),
                onSubmitted: (_) => _checkPassword(),
              ),
            ),
            const SizedBox(height: 16),
            LiquidButton(label: 'Unlock', primary: true, icon: Icons.lock_open_rounded, onTap: _checkPassword),
          ],
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _PatternUnlock extends StatefulWidget {
  const _PatternUnlock({required this.onUnlocked});
  final VoidCallback onUnlocked;
  @override
  State<_PatternUnlock> createState() => _PatternUnlockState();
}

class _PatternUnlockState extends State<_PatternUnlock> {
  final List<int> _selected = [];
  String _error = '';

  Future<void> _submit() async {
    final raw = _selected.join('-');
    final ok = await LockPrefs.checkSecret('lock_pattern', raw);
    if (ok) {
      widget.onUnlocked();
    } else {
      setState(() {
        _error = 'Wrong pattern';
        _selected.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.pattern_rounded, size: 56),
        const SizedBox(height: 10),
        Text('Draw pattern', style: Theme.of(context).textTheme.headlineMedium),
        if (_error.isNotEmpty) Text(_error, style: const TextStyle(color: Colors.red)),
        const SizedBox(height: 20),
        PatternPad(
          selected: _selected,
          onChanged: (sel) => setState(() {
            _selected
              ..clear()
              ..addAll(sel);
          }),
          onComplete: _submit,
        ),
      ],
    );
  }
}

class PatternPad extends StatefulWidget {
  const PatternPad({super.key, required this.selected, required this.onChanged, required this.onComplete});
  final List<int> selected;
  final ValueChanged<List<int>> onChanged;
  final VoidCallback onComplete;
  @override
  State<PatternPad> createState() => _PatternPadState();
}

class _PatternPadState extends State<PatternPad> {
  final List<int> _active = [];

  int? _hitDot(Offset local, double cell) {
    for (int i = 0; i < 9; i++) {
      final r = i ~/ 3, c = i % 3;
      final center = Offset(c * cell + cell / 2, r * cell + cell / 2);
      if ((center - local).distance < cell * .32) return i;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    const size = 260.0;
    final cell = size / 3;
    return GestureDetector(
      onPanStart: (d) {
        final hit = _hitDot(d.localPosition, cell);
        if (hit != null) setState(() => _active..clear()..add(hit));
      },
      onPanUpdate: (d) {
        final hit = _hitDot(d.localPosition, cell);
        if (hit != null && !_active.contains(hit)) {
          setState(() => _active.add(hit));
          widget.onChanged(_active);
        }
      },
      onPanEnd: (_) {
        widget.onChanged(_active);
        if (_active.length >= 4) widget.onComplete();
      },
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _PatternPainter(_active, cell, themeController.accent),
        ),
      ),
    );
  }
}

class _PatternPainter extends CustomPainter {
  _PatternPainter(this.active, this.cell, this.accent);
  final List<int> active;
  final double cell;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final dotPaint = Paint()..color = Colors.white.withOpacity(.3);
    final linePaint = Paint()
      ..color = accent
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    final centers = List.generate(9, (i) {
      final r = i ~/ 3, c = i % 3;
      return Offset(c * cell + cell / 2, r * cell + cell / 2);
    });

    for (final c in centers) {
      canvas.drawCircle(c, 8, dotPaint);
    }
    for (int i = 0; i < active.length - 1; i++) {
      canvas.drawLine(centers[active[i]], centers[active[i + 1]], linePaint);
    }
    for (final idx in active) {
      canvas.drawCircle(centers[idx], 12, Paint()..color = accent);
    }
  }

  @override
  bool shouldRepaint(covariant _PatternPainter old) => old.active != active;
}

// ──────────────────────────────────────────────────────────────
//  MEDIA STORE
// ──────────────────────────────────────────────────────────────

class MediaStore extends ChangeNotifier {
  MediaStore._();
  static final instance = MediaStore._();

  List<AssetEntity> photos = [];
  List<AssetEntity> videos = [];
  List<AssetPathEntity> albums = [];
  final List<String> _recentlyDeletedIds = [];
  final Set<String> _privateIds = {};
  final Set<String> _favoriteIds = {};
  final Map<String, int> _albumOrder = {};

  List<AssetEntity> get recentlyDeleted =>
      (photos + videos).where((a) => _recentlyDeletedIds.contains(a.id)).toList();
  List<AssetEntity> get privateItems =>
      (photos + videos).where((a) => _privateIds.contains(a.id)).toList();
  List<AssetEntity> get favorites =>
      (photos + videos).where((a) => _favoriteIds.contains(a.id)).toList();

  Future<void> refresh() async {
    final p = await PhotoManager.getAssetPathList(type: RequestType.image);
    final v = await PhotoManager.getAssetPathList(type: RequestType.video);
    final all = await PhotoManager.getAssetPathList(type: RequestType.common);
    albums = all;

    if (p.isNotEmpty) photos = await p.first.getAssetListPaged(page: 0, size: 400);
    if (v.isNotEmpty) videos = await v.first.getAssetListPaged(page: 0, size: 400);

    final prefs = await SharedPreferences.getInstance();
    _recentlyDeletedIds..clear()..addAll(prefs.getStringList('recently
