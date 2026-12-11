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
    _recentlyDeletedIds..clear()..addAll(prefs.getStringList('recentlyDeleted') ?? const []);
    _privateIds..clear()..addAll(prefs.getStringList('private') ?? const []);
    _favoriteIds..clear()..addAll(prefs.getStringList('favorites') ?? const []);

    final order = prefs.getString('albumOrder');
    if (order != null) {
      final map = jsonDecode(order) as Map;
      _albumOrder.clear();
      map.forEach((k, v) => _albumOrder[k] = v as int);
    }
    _sortAlbums();
    notifyListeners();
  }

  void _sortAlbums() {
    albums.sort((a, b) =>
        (_albumOrder[a.id] ?? 999999).compareTo(_albumOrder[b.id] ?? 999999));
  }

  Future<void> reorderAlbums(List<AssetPathEntity> newOrder) async {
    albums = newOrder;
    for (int i = 0; i < newOrder.length; i++) {
      _albumOrder[newOrder[i].id] = i;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('albumOrder', jsonEncode(_albumOrder));
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('recentlyDeleted', _recentlyDeletedIds);
    await prefs.setStringList('private', _privateIds.toList());
    await prefs.setStringList('favorites', _favoriteIds.toList());
  }

  Future<void> moveToTrash(AssetEntity a) async {
    if (!_recentlyDeletedIds.contains(a.id)) _recentlyDeletedIds.add(a.id);
    notifyListeners();
    await _save();
  }

  Future<void> restore(AssetEntity a) async {
    _recentlyDeletedIds.remove(a.id);
    notifyListeners();
    await _save();
  }

  Future<void> deleteForever(AssetEntity a) async {
    try {
      await PhotoManager.editor.deleteWithIds([a.id]);
    } catch (_) {}
    _recentlyDeletedIds.remove(a.id);
    await _save();
    await refresh();
  }

  Future<void> togglePrivate(AssetEntity a) async {
    if (!_privateIds.remove(a.id)) _privateIds.add(a.id);
    notifyListeners();
    await _save();
  }

  Future<void> toggleFavorite(AssetEntity a) async {
    if (!_favoriteIds.remove(a.id)) _favoriteIds.add(a.id);
    notifyListeners();
    await _save();
  }

  bool isPrivate(AssetEntity a) => _privateIds.contains(a.id);
  bool isTrashed(AssetEntity a) => _recentlyDeletedIds.contains(a.id);
  bool isFavorite(AssetEntity a) => _favoriteIds.contains(a.id);

  List<AssetEntity> visiblePhotos() => photos.where((a) => !isPrivate(a) && !isTrashed(a)).toList();
  List<AssetEntity> visibleVideos() => videos.where((a) => !isPrivate(a) && !isTrashed(a)).toList();
}

// ──────────────────────────────────────────────────────────────
//  HOME SHELL (tabs + pill dock)
// ──────────────────────────────────────────────────────────────

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  late final PageController _pc = PageController();

  @override
  void initState() {
    super.initState();
    MediaStore.instance.addListener(_onStore);
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    MediaStore.instance.removeListener(_onStore);
    _pc.dispose();
    super.dispose();
  }

  void _jump(int i) {
    setState(() => _index = i);
    _pc.animateToPage(i, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: Stack(
        children: [
          const AnimatedAurora(),
          SafeArea(
            bottom: false,
            child: PageView(
              controller: _pc,
              onPageChanged: (i) => setState(() => _index = i),
              physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
              children: const [PhotosTab(), VideosTab(), FilesTab()],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 18 + MediaQuery.of(context).padding.bottom * .4,
            child: PillDock(
              index: _index,
              onTap: _jump,
              onAddAlbum: _openAddAlbum,
              onTrash: () => Navigator.of(context).push(_fadeRoute(const TrashScreen())),
            ),
          ),
        ],
      ),
    );
  }

  void _openAddAlbum() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => const _AddAlbumSheet(),
    );
  }
}

// ──────────────────────────────────────────────────────────────
//  PILL DOCK (Photos / Videos / Files + orbit circles)
// ──────────────────────────────────────────────────────────────

class PillDock extends StatelessWidget {
  const PillDock({super.key, required this.index, required this.onTap, required this.onAddAlbum, required this.onTrash});
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onAddAlbum;
  final VoidCallback onTrash;

  static const items = [
    (Icons.photo_outlined, Icons.photo_rounded, 'Photos'),
    (Icons.movie_outlined, Icons.movie_rounded, 'Videos'),
    (Icons.folder_outlined, Icons.folder_rounded, 'Files'),
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Row(
        children: [
          OrbitCircle(icon: Icons.add_rounded, tooltip: 'New album', onTap: onAddAlbum),
          const SizedBox(width: 12),
          Expanded(child: _PillBar(index: index, onTap: onTap)),
          const SizedBox(width: 12),
          OrbitCircle(icon: Icons.delete_outline_rounded, tooltip: 'Recently deleted', onTap: onTrash),
        ],
      ),
    );
  }
}

class _PillBar extends StatefulWidget {
  const _PillBar({required this.index, required this.onTap});
  final int index;
  final ValueChanged<int> onTap;
  @override
  State<_PillBar> createState() => _PillBarState();
}

class _PillBarState extends State<_PillBar> with SingleTickerProviderStateMixin {
  late final AnimationController _ac =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 520), value: 1);
  int _prev = 0;

  @override
  void didUpdateWidget(covariant _PillBar old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _prev = old.index;
      _ac.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ac.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = themeController.reducedMotion;
    return LiquidGlass(
      radius: 34,
      height: 68,
      child: AnimatedBuilder(
        animation: _ac,
        builder: (context, _) {
          return LayoutBuilder(builder: (context, c) {
            final itemW = c.maxWidth / PillDock.items.length;
            final t = Curves.easeOutCubic.transform(_ac.value);
            final from = _prev * itemW;
            final to = widget.index * itemW;
            final pos = lerpDouble(from, to, t)!;
            final stretch = reduced ? 0.0 : math.sin(t * math.pi) * 36;
            final left = (pos - stretch / 2).clamp(6.0, c.maxWidth - itemW - 6);
            final width = (itemW + stretch).clamp(itemW, c.maxWidth - 12);

            return Stack(
              children: [
                Positioned(
                  left: left,
                  top: 8,
                  bottom: 8,
                  width: width,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(26),
                      gradient: LinearGradient(colors: [
                        themeController.accent.withOpacity(.95),
                        HSLColor.fromColor(themeController.accent).withLightness(.65).toColor(),
                      ]),
                      boxShadow: [BoxShadow(color: themeController.accent.withOpacity(.4), blurRadius: 24, offset: const Offset(0, 6))],
                    ),
                  ),
                ),
                Row(
                  children: List.generate(PillDock.items.length, (i) {
                    final it = PillDock.items[i];
                    final selected = i == widget.index;
                    return Expanded(
                      child: _PillItem(
                        icon: selected ? it.$2 : it.$1,
                        label: it.$3,
                        selected: selected,
                        onTap: () => widget.onTap(i),
                      ),
                    );
                  }),
                ),
              ],
            );
          });
        },
      ),
    );
  }
}

class _PillItem extends StatefulWidget {
  const _PillItem({required this.icon, required this.label, required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  State<_PillItem> createState() => _PillItemState();
}

class _PillItemState extends State<_PillItem> {
  double _s = 1;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _s = .9),
      onTapCancel: () => setState(() => _s = 1),
      onTapUp: (_) => setState(() => _s = 1),
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedScale(
        scale: _s,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutBack,
        child: Center(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            transitionBuilder: (c, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: a, child: c)),
            child: widget.selected
                ? Row(
                    key: const ValueKey('sel'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(widget.icon, color: Colors.white, size: 22),
                      const SizedBox(width: 8),
                      Text(widget.label, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
                    ],
                  )
                : Icon(widget.icon, key: const ValueKey('unsel'), size: 24, color: Theme.of(context).textTheme.bodyLarge!.color!.withOpacity(.75)),
          ),
        ),
      ),
    );
  }
}

class OrbitCircle extends StatefulWidget {
  const OrbitCircle({super.key, required this.icon, required this.onTap, this.tooltip});
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  @override
  State<OrbitCircle> createState() => _OrbitCircleState();
}

class _OrbitCircleState extends State<OrbitCircle> {
  double _s = 1;
  @override
  Widget build(BuildContext context) {
    final btn = GestureDetector(
      onTapDown: (_) => setState(() => _s = .88),
      onTapCancel: () => setState(() => _s = 1),
      onTapUp: (_) => setState(() => _s = 1),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _s,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutBack,
        child: LiquidGlass(
          radius: 34,
          width: 56,
          height: 56,
          child: Center(child: Icon(widget.icon, color: Theme.of(context).textTheme.bodyLarge!.color)),
        ),
      ),
    );
    return widget.tooltip != null ? Tooltip(message: widget.tooltip!, child: btn) : btn;
  }
}

// ──────────────────────────────────────────────────────────────
//  LIQUID GLASS
// ──────────────────────────────────────────────────────────────

class LiquidGlass extends StatelessWidget {
  const LiquidGlass({super.key, required this.child, this.radius = 24, this.width, this.height, this.padding, this.blur = 28, this.tintOverride});
  final Widget child;
  final double radius;
  final double? width;
  final double? height;
  final EdgeInsets? padding;
  final double blur;
  final Color? tintOverride;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tint = tintOverride ?? Colors.white.withOpacity((themeController.glassOpacity * (dark ? .16 : .55)).clamp(0.0, 1.0));
    final stroke = dark ? Colors.white.withOpacity(.14) : Colors.white.withOpacity(.85);

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          width: width,
          height: height,
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [
              tint.withOpacity((tint.opacity * 1.1).clamp(0.0, 1.0)),
              tint.withOpacity(tint.opacity * .6),
            ]),
            border: Border.all(color: stroke, width: 1),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(dark ? .35 : .08), blurRadius: 24, offset: const Offset(0, 10))],
          ),
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              if (themeController.highGloss)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 24,
                  child: IgnorePointer(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
                        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
                          Colors.white.withOpacity(dark ? .18 : .6),
                          Colors.white.withOpacity(0),
                        ]),
                      ),
                    ),
                  ),
                ),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class LiquidButton extends StatefulWidget {
  const LiquidButton({super.key, required this.label, required this.onTap, this.icon, this.primary = false});
  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool primary;
  @override
  State<LiquidButton> createState() => _LiquidButtonState();
}

class _LiquidButtonState extends State<LiquidButton> {
  double _s = 1;
  @override
  Widget build(BuildContext context) {
    final child = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (widget.icon != null) ...[Icon(widget.icon, color: widget.primary ? Colors.white : null, size: 18), const SizedBox(width: 8)],
        Text(widget.label, style: TextStyle(color: widget.primary ? Colors.white : null, fontWeight: FontWeight.w600)),
      ]),
    );
    return GestureDetector(
      onTapDown: (_) => setState(() => _s = .94),
      onTapCancel: () => setState(() => _s = 1),
      onTapUp: (_) => setState(() => _s = 1),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _s,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutBack,
        child: widget.primary
            ? ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [themeController.accent, HSLColor.fromColor(themeController.accent).withLightness(.65).toColor()]),
                    boxShadow: [BoxShadow(color: themeController.accent.withOpacity(.4), blurRadius: 20, offset: const Offset(0, 8))],
                  ),
                  child: child,
                ),
              )
            : LiquidGlass(radius: 28, child: child),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────
//  ANIMATED AURORA BACKGROUND
// ──────────────────────────────────────────────────────────────

class AnimatedAurora extends StatefulWidget {
  const AnimatedAurora({super.key});
  @override
  State<AnimatedAurora> createState() => _AnimatedAuroraState();
}

class _AnimatedAuroraState extends State<AnimatedAurora> with SingleTickerProviderStateMixin {
  late final AnimationController _ac = AnimationController(vsync: this, duration: const Duration(seconds: 18))..repeat();
  @override
  void dispose() {
    _ac.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: _ac,
      builder: (context, _) {
        final t = _ac.value * 2 * math.pi;
        final accent = themeController.accent;
        final hsl = HSLColor.fromColor(accent);
        return Stack(fit: StackFit.expand, children: [
          Container(color: Theme.of(context).scaffoldBackgroundColor),
          _blob(Offset(0.2 + math.sin(t) * .1, 0.2 + math.cos(t) * .1), accent, dark ? .35 : .55),
          _blob(Offset(0.8 + math.cos(t * 1.3) * .08, 0.3 + math.sin(t * 0.7) * .1), hsl.withHue((hsl.hue + 90) % 360).toColor(), dark ? .3 : .45),
          _blob(Offset(0.5 + math.sin(t * 0.9) * .12, 0.85 + math.cos(t * 1.1) * .06), hsl.withHue((hsl.hue + 180) % 360).toColor(), dark ? .28 : .4),
        ]);
      },
    );
  }

  Widget _blob(Offset o, Color c, double opacity) =>
      Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _BlobPainter(o, c, opacity))));
}

class _BlobPainter extends CustomPainter {
  _BlobPainter(this.o, this.color, this.opacity);
  final Offset o;
  final Color color;
  final double opacity;
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(o.dx * size.width, o.dy * size.height);
    final paint = Paint()
      ..shader = RadialGradient(colors: [color.withOpacity(opacity), color.withOpacity(0)])
          .createShader(Rect.fromCircle(center: center, radius: size.width * .6))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 60);
    canvas.drawCircle(center, size.width * .6, paint);
  }

  @override
  bool shouldRepaint(_) => true;
}

// ──────────────────────────────────────────────────────────────
//  STRETCHY HEADER
// ──────────────────────────────────────────────────────────────

class StretchyHeader extends StatelessWidget {
  const StretchyHeader({super.key, required this.title, required this.subtitle, this.trailing, this.onSettings});
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      pinned: true,
      stretch: true,
      expandedHeight: 170,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      automaticallyImplyLeading: false,
      flexibleSpace: LayoutBuilder(builder: (context, c) {
        final t = ((c.maxHeight - 60) / 110).clamp(0.0, 1.0);
        return FlexibleSpaceBar(
          stretchModes: const [StretchMode.zoomBackground, StretchMode.blurBackground],
          titlePadding: EdgeInsets.only(left: 22, bottom: 14 + t * 16, right: 22),
          title: Row(children: [
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Theme.of(context).textTheme.bodyLarge!.color, fontSize: 22 + t * 18, fontWeight: FontWeight.w700, letterSpacing: -0.6)),
                if (t > .3) Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodyMedium),
              ]),
            ),
            if (trailing != null) trailing!,
            if (onSettings != null) IconButton(onPressed: onSettings, icon: const Icon(Icons.tune_rounded)),
          ]),
        );
      }),
    );
  }
}

// ──────────────────────────────────────────────────────────────
//  PHOTOS TAB
// ──────────────────────────────────────────────────────────────

class PhotosTab extends StatelessWidget {
  const PhotosTab({super.key});
  @override
  Widget build(BuildContext context) {
    final items = MediaStore.instance.visiblePhotos();
    return CustomScrollView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      slivers: [
        StretchyHeader(
          title: 'Photos',
          subtitle: '${items.length} memories',
          onSettings: () => Navigator.of(context).push(_fadeRoute(const SettingsScreen())),
          trailing: IconButton(onPressed: () => Navigator.of(context).push(_fadeRoute(const AlbumsScreen())), icon: const Icon(Icons.collections_bookmark_outlined)),
        ),
        if (items.isEmpty)
          const SliverFillRemaining(hasScrollBody: false, child: Center(child: Text('No photos found')))
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 140),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 6, crossAxisSpacing: 6),
              delegate: SliverChildBuilderDelegate((c, i) => _AssetTile(asset: items[i], heroPrefix: 'photo'), childCount: items.length),
            ),
          ),
      ],
    );
  }
}

// ──────────────────────────────────────────────────────────────
//  VIDEOS TAB
// ──────────────────────────────────────────────────────────────

class VideosTab extends StatelessWidget {
  const VideosTab({super.key});
  @override
  Widget build(BuildContext context) {
    final items = MediaStore.instance.visibleVideos();
    return CustomScrollView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      slivers: [
        StretchyHeader(
          title: 'Videos',
          subtitle: '${items.length} clips',
          trailing: IconButton(
            onPressed: () => Navigator.of(context).push(_fadeRoute(const VideoEditorScreen())),
            icon: const Icon(Icons.add_rounded),
          ),
        ),
        if (items.isEmpty)
          const SliverFillRemaining(hasScrollBody: false, child: Center(child: Text('No videos found. Tap + to start editing.')))
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 140),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 0.85),
              delegate: SliverChildBuilderDelegate((c, i) => _VideoTile(asset: items[i]), childCount: items.length),
            ),
          ),
      ],
    );
  }
}

// ──────────────────────────────────────────────────────────────
//  FILES TAB
// ──────────────────────────────────────────────────────────────

class FilesTab extends StatefulWidget {
  const FilesTab({super.key});
  @override
  State<FilesTab> createState() => _FilesTabState();
}

class _FilesTabState extends State<FilesTab> {
  List<FileSystemEntity> _entries = const [];
  Directory? _dir;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final d = await getApplicationDocumentsDirectory();
    _dir = d;
    _entries = d.listSync();
    if (mounted) setState(() {});
  }

  Future<void> _import() async {
    final res = await FilePicker.platform.pickFiles(allowMultiple: true);
    if (res == null || _dir == null) return;
    for (final f in res.files) {
      if (f.path != null) {
        try {
          await File(f.path!).copy('${_dir!.path}/${f.name}');
        } catch (_) {}
      }
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      slivers: [
        StretchyHeader(title: 'Files', subtitle: '${_entries.length} items', trailing: IconButton(onPressed: _import, icon: const Icon(Icons.file_upload_outlined))),
        if (_entries.isEmpty)
          const SliverFillRemaining(hasScrollBody: false, child: Center(child: Text('No files yet. Tap upload to import.')))
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 140),
            sliver: SliverList.separated(
              itemCount: _entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (c, i) {
                final e = _entries[i];
                final name = e.path.split(Platform.pathSeparator).last;
                final isDir = e is Directory;
                return LiquidGlass(
                  radius: 20,
                  child: ListTile(
                    leading: Icon(isDir ? Icons.folder_rounded : Icons.insert_drive_file_rounded, color: themeController.accent),
                    title: Text(name),
                    subtitle: FutureBuilder<FileStat>(
                      future: e.stat(),
                      builder: (c, s) => Text(s.hasData ? '${(s.data!.size / 1024).toStringAsFixed(1)} KB' : '…', style: Theme.of(context).textTheme.labelSmall),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

// ──────────────────────────────────────────────────────────────
//  ASSET TILES
// ──────────────────────────────────────────────────────────────

class _AssetTile extends StatelessWidget {
  const _AssetTile({required this.asset, required this.heroPrefix});
  final AssetEntity asset;
  final String heroPrefix;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(_fadeRoute(AssetViewer(asset: asset, heroTag: '$heroPrefix-${asset.id}'))),
      child: Hero(
        tag: '$heroPrefix-${asset.id}',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: MediaThumb(asset, isOriginal: false, thumbnailSize: const ThumbnailSize.square(400), fit: BoxFit.cover),
        ),
      ),
    );
  }
}

class _VideoTile extends StatelessWidget {
  const _VideoTile({required this.asset});
  final AssetEntity asset;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () async {
        final f = await asset.file;
        if (f != null && context.mounted) {
          Navigator.of(context).push(_fadeRoute(VideoEditorScreen(initialClips: [f.path])));
        }
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(fit: StackFit.expand, children: [
          MediaThumb(asset, isOriginal: false, thumbnailSize: const ThumbnailSize.square(600), fit: BoxFit.cover),
          const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black54])))),
          Positioned(
            left: 10,
            bottom: 10,
            right: 10,
            child: Row(children: [
              const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 22),
              const SizedBox(width: 6),
              Text(_fmtDur(asset.videoDuration), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              const Spacer(),
              const Icon(Icons.cut_rounded, color: Colors.white, size: 18),
            ]),
          ),
        ]),
      ),
    );
  }

  String _fmtDur(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

class MediaThumb extends StatelessWidget {
  const MediaThumb(this.asset, {super.key, this.isOriginal = true, this.thumbnailSize, this.fit});
  final AssetEntity asset;
  final bool isOriginal;
  final ThumbnailSize? thumbnailSize;
  final BoxFit? fit;
  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: isOriginal ? asset.originBytes : asset.thumbnailDataWithSize(thumbnailSize ?? const ThumbnailSize.square(300)),
      builder: (c, s) {
        if (!s.hasData || s.data == null) return Container(color: Colors.black.withOpacity(.06));
        return Image.memory(s.data!, fit: fit, gaplessPlayback: true);
      },
    );
  }
}

// ──────────────────────────────────────────────────────────────
//  ASSET VIEWER (photo detail, editor entry, filters, color grading)
// ──────────────────────────────────────────────────────────────

class AssetViewer extends StatefulWidget {
  const AssetViewer({super.key, required this.asset, required this.heroTag});
  final AssetEntity asset;
  final String heroTag;
  @override
  State<AssetViewer> createState() => _AssetViewerState();
}

class _AssetViewerState extends State<AssetViewer> {
  @override
  void initState() {
    super.initState();
    MediaStore.instance.addListener(_onStore);
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    MediaStore.instance.removeListener(_onStore);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = MediaStore.instance;
    final asset = widget.asset;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Center(child: Hero(tag: widget.heroTag, child: InteractiveViewer(child: MediaThumb(asset)))),
          Positioned(
            top: MediaQuery.of(context).padding.top + 10,
            left: 16,
            right: 16,
            child: Row(children: [
              OrbitCircle(icon: Icons.arrow_back_rounded, onTap: () => Navigator.pop(context)),
              const Spacer(),
              OrbitCircle(icon: Icons.tune_rounded, tooltip: 'Edit photo', onTap: () => Navigator.of(context).push(_fadeRoute(PhotoEditorScreen(asset: asset)))),
              const SizedBox(width: 10),
              OrbitCircle(icon: store.isFavorite(asset) ? Icons.favorite_rounded : Icons.favorite_outline_rounded, onTap: () => store.toggleFavorite(asset)),
              const SizedBox(width: 10),
              OrbitCircle(icon: store.isPrivate(asset) ? Icons.lock_rounded : Icons.lock_outline_rounded, onTap: () => store.togglePrivate(asset)),
              const SizedBox(width: 10),
              OrbitCircle(
                  icon: Icons.delete_outline_rounded,
                  onTap: () async {
                    await store.moveToTrash(asset);
                    if (context.mounted) Navigator.pop(context);
                  }),
            ]),
          ),
        ],
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────
//  PHOTO EDITOR (filters, color grading)
// ──────────────────────────────────────────────────────────────

class PhotoEditorScreen extends StatefulWidget {
  const PhotoEditorScreen({super.key, required this.asset});
  final AssetEntity asset;
  @override
  State<PhotoEditorScreen> createState() => _PhotoEditorScreenState();
}

class _PhotoEditorScreenState extends State<PhotoEditorScreen> {
  String _filter = 'none';
  double _brightness = 0, _contrast = 1, _saturation = 1, _warmth = 0;

  static const filters = ['none', 'vivid', 'mono', 'warm', 'cool', 'fade', 'noir', 'cinema'];

  ColorFilter _combinedFilter() {
    List<double> m = _presetMatrix(_filter);
    m = _applyAdjustments(m);
    return ColorFilter.matrix(m);
  }

  List<double> _presetMatrix(String f) {
    switch (f) {
      case 'mono':
        return [.33, .59, .11, 0, 0, .33, .59, .11, 0, 0, .33, .59, .11, 0, 0, 0, 0, 0, 1, 0];
      case 'vivid':
        return [1.3, 0, 0, 0, 0, 0, 1.3, 0, 0, 0, 0, 0, 1.3, 0, 0, 0, 0, 0, 1, 0];
      case 'warm':
        return [1.1, 0, 0, 0, 10, 0, 1.0, 0, 0, 0, 0, 0, .9, 0, -10, 0, 0, 0, 1, 0];
      case 'cool':
        return [.9, 0, 0, 0, -10, 0, 1.0, 0, 0, 0, 0, 0, 1.1, 0, 10, 0, 0, 0, 1, 0];
      case 'fade':
        return [.9, .05, .05, 0, 20, .05, .9, .05, 0, 20, .05, .05, .9, 0, 20, 0, 0, 0, 1, 0];
      case 'noir':
        return [.4, .4, .2, 0, -10, .3, .5, .2, 0, -10, .3, .3, .4, 0, -10, 0, 0, 0, 1, 0];
      case 'cinema':
        return [1.05, 0, 0, 0, -8, 0, 1.0, .05, 0, 0, .05, 0, 1.1, 0, 8, 0, 0, 0, 1, 0];
    }
    return [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0];
  }

  List<double> _applyAdjustments(List<double> m) {
    final b = _brightness * 50;
    final c = _contrast;
    final s = _saturation;
    final w = _warmth * 20;
    final adj = [
      c * s, 0, 0, 0, b + w,
      0, c * s, 0, 0, b,
      0, 0, c * s, 0, b - w,
      0, 0, 0, 1, 0,
    ];
    final out = List<double>.filled(20, 0);
    for (int r = 0; r < 4; r++) {
      for (int col = 0; col < 5; col++) {
        double sum = 0;
        for (int k = 0; k < 4; k++) {
          sum += adj[r * 5 + k] * m[k * 5 + col];
        }
        if (col == 4) sum += adj[r * 5 + 4];
        out[r * 5 + col] = sum;
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              OrbitCircle(icon: Icons.close_rounded, onTap: () => Navigator.pop(context)),
              const Spacer(),
              LiquidButton(
                label: 'Save',
                primary: true,
                icon: Icons.check_rounded,
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Preview applied. Export to file is in the next update.')),
                  );
                  Navigator.pop(context);
                },
              ),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: ColorFiltered(colorFilter: _combinedFilter(), child: MediaThumb(widget.asset, fit: BoxFit.contain)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: SizedBox(
              height: 70,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: filters.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (c, i) {
                  final f = filters[i];
                  final sel = f == _filter;
                  return GestureDetector(
                    onTap: () => setState(() => _filter = f),
                    child: Container(
                      width: 64,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: sel ? themeController.accent : Colors.white24, width: sel ? 2 : 1),
                      ),
                      child: Center(child: Text(f, style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: sel ? FontWeight.w700 : FontWeight.w400))),
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: LiquidGlass(
              radius: 20,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
              child: Column(children: [
                _grade('Brightness', _brightness, -1, 1, (v) => setState(() => _brightness = v)),
                _grade('Contrast', _contrast, 0.5, 1.8, (v) => setState(() => _contrast = v)),
                _grade('Saturation', _saturation, 0, 2, (v) => setState(() => _saturation = v)),
                _grade('Warmth', _warmth, -1, 1, (v) => setState(() => _warmth = v)),
              ]),
            ),
          ),
          const SizedBox(height: 14),
        ]),
      ),
    );
  }

  Widget _grade(String label, double v, double min, double max, ValueChanged<double> onChanged) {
    return Row(children: [
      SizedBox(width: 90, child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12))),
      Expanded(child: Slider(value: v, min: min, max: max, onChanged: onChanged)),
    ]);
  }
}

// ──────────────────────────────────────────────────────────────
//  ALBUMS (reorderable, create, open, private, favorites, trash)
// ──────────────────────────────────────────────────────────────

class AlbumsScreen extends StatelessWidget {
  const AlbumsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final albums = MediaStore.instance.albums;
    return Scaffold(
      extendBody: true,
      body: Stack(children: [
        const AnimatedAurora(),
        SafeArea(
          bottom: false,
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              StretchyHeader(title: 'Albums', subtitle: '${albums.length} collections', trailing: IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded))),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 140),
                sliver: SliverReorderableGrid(albums: albums),
              ),
            ],
          ),
        ),
        Positioned(left: 0, right: 0, bottom: 18 + MediaQuery.of(context).padding.bottom * .4, child: const _AlbumBottomBar()),
      ]),
    );
  }
}

class SliverReorderableGrid extends StatefulWidget {
  const SliverReorderableGrid({super.key, required this.albums});
  final List<AssetPathEntity> albums;
  @override
  State<SliverReorderableGrid> createState() => _SliverReorderableGridState();
}

class _SliverReorderableGridState extends State<SliverReorderableGrid> {
  late List<AssetPathEntity> _list = widget.albums;

  @override
  void didUpdateWidget(covariant SliverReorderableGrid old) {
    super.didUpdateWidget(old);
    _list = widget.albums;
  }

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.9),
        itemCount: _list.length,
        itemBuilder: (c, i) {
          return LongPressDraggable<int>(
            data: i,
            feedback: Opacity(opacity: .85, child: SizedBox(width: 160, height: 160, child: _AlbumCard(album: _list[i]))),
            childWhenDragging: Opacity(opacity: .3, child: _AlbumCard(album: _list[i])),
            child: DragTarget<int>(
              onAcceptWithDetails: (d) {
                setState(() {
                  final item = _list.removeAt(d.data);
                  _list.insert(i, item);
                });
                MediaStore.instance.reorderAlbums(_list);
              },
              builder: (c, cand, rej) => _AlbumCard(album: _list[i]),
            ),
          );
        },
      ),
    );
  }
}

class _AlbumCard extends StatelessWidget {
  const _AlbumCard({required this.album});
  final AssetPathEntity album;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(_fadeRoute(AlbumDetailScreen(album: album))),
      child: FutureBuilder<List<AssetEntity>>(
        future: album.getAssetListPaged(page: 0, size: 1),
        builder: (c, s) {
          return LiquidGlass(
            radius: 22,
            child: Stack(fit: StackFit.expand, children: [
              if (s.hasData && s.data!.isNotEmpty) MediaThumb(s.data!.first, isOriginal: false, thumbnailSize: const ThumbnailSize.square(600), fit: BoxFit.cover),
              const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black87]))),
              Positioned(
                left: 14,
                bottom: 12,
                right: 14,
                child: FutureBuilder<int>(
                  future: album.assetCountAsync,
                  builder: (c, cs) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(album.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
                    Text('${cs.data ?? '…'} items', style: TextStyle(color: Colors.white.withOpacity(.75), fontSize: 12, fontWeight: FontWeight.w500)),
                  ]),
                ),
              ),
            ]),
          );
        },
      ),
    );
  }
}

class AlbumDetailScreen extends StatefulWidget {
  const AlbumDetailScreen({super.key, required this.album});
  final AssetPathEntity album;
  @override
  State<AlbumDetailScreen> createState() => _AlbumDetailScreenState();
}

class _AlbumDetailScreenState extends State<AlbumDetailScreen> {
  List<AssetEntity> _items = const [];

  @override
  void initState() {
    super.initState();
    widget.album.getAssetListPaged(page: 0, size: 500).then((v) {
      if (mounted) setState(() => _items = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(children: [
        const AnimatedAurora(),
        SafeArea(
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              StretchyHeader(title: widget.album.name, subtitle: '${_items.length} items', trailing: IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded))),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 6, crossAxisSpacing: 6),
                  delegate: SliverChildBuilderDelegate((c, i) => _AssetTile(asset: _items[i], heroPrefix: 'album-${widget.album.id}'), childCount: _items.length),
                ),
              ),
            ],
          ),
        ),
      ]),
    );
  }
}

class _AlbumBottomBar extends StatelessWidget {
  const _AlbumBottomBar();
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: LiquidGlass(
        radius: 32,
        height: 64,
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          _BarButton(icon: Icons.favorite_outline_rounded, label: 'Favorites', onTap: () => Navigator.of(context).push(_fadeRoute(const FavoritesScreen()))),
          _BarButton(icon: Icons.delete_outline_rounded, label: 'Trash', onTap: () => Navigator.of(context).push(_fadeRoute(const TrashScreen()))),
          _BarButton(icon: Icons.lock_outline_rounded, label: 'Private', onTap: () => Navigator.of(context).push(_fadeRoute(const PrivateFolderScreen()))),
        ]),
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 22), const SizedBox(height: 2), Text(label, style: Theme.of(context).textTheme.labelSmall)]),
      ),
    );
  }
}

class _AddAlbumSheet extends StatefulWidget {
  const _AddAlbumSheet();
  @override
  State<_AddAlbumSheet> createState() => _AddAlbumSheetState();
}

class _AddAlbumSheetState extends State<_AddAlbumSheet> {
  final _c = TextEditingController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: LiquidGlass(
            radius: 28,
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('New album', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 16),
              TextField(
                controller: _c,
                decoration: InputDecoration(hintText: 'Album name', filled: true, fillColor: Colors.white.withOpacity(.08), border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
              ),
              const SizedBox(height: 18),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                LiquidButton(label: 'Cancel', onTap: () => Navigator.pop(context)),
                const SizedBox(width: 10),
                LiquidButton(
                  label: 'Create',
                  primary: true,
                  icon: Icons.check_rounded,
                  onTap: () async {
                    final name = _c.text.trim();
                    if (name.isEmpty) return;
                    final base = await getApplicationDocumentsDirectory();
                    await Directory('${base.path}/albums/$name').create(recursive: true);
                    if (context.mounted) Navigator.pop(context);
                  },
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────
//  FAVORITES / TRASH / PRIVATE FOLDER
// ──────────────────────────────────────────────────────────────

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});
  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  @override
  void initState() {
    super.initState();
    MediaStore.instance.addListener(_onStore);
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    MediaStore.instance.removeListener(_onStore);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = MediaStore.instance.favorites;
    return Scaffold(
      body: Stack(children: [
        const AnimatedAurora(),
        SafeArea(
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              StretchyHeader(title: 'Favorites', subtitle: '${items.length} loved', trailing: IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded))),
              if (items.isEmpty)
                const SliverFillRemaining(hasScrollBody: false, child: Center(child: Text('Tap the heart on any photo to add it.')))
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 6, crossAxisSpacing: 6),
                    delegate: SliverChildBuilderDelegate((c, i) => _AssetTile(asset: items[i], heroPrefix: 'fav'), childCount: items.length),
                  ),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

class TrashScreen extends StatefulWidget {
  const TrashScreen({super.key});
  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  @override
  void initState() {
    super.initState();
    MediaStore.instance.addListener(_onStore);
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    MediaStore.instance.removeListener(_onStore);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = MediaStore.instance.recentlyDeleted;
    return Scaffold(
      body: Stack(children: [
        const AnimatedAurora(),
        SafeArea(
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              StretchyHeader(title: 'Recently deleted', subtitle: '${items.length} items', trailing: IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded))),
              if (items.isEmpty)
                const SliverFillRemaining(hasScrollBody: false, child: Center(child: Text('Nothing here. Deleted items appear here.')))
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 6, crossAxisSpacing: 6),
                    delegate: SliverChildBuilderDelegate((c, i) => _TrashTile(asset: items[i]), childCount: items.length),
                  ),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

class _TrashTile extends StatelessWidget {
  const _TrashTile({required this.asset});
  final AssetEntity asset;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => showModalBottomSheet(context: context, backgroundColor: Colors.transparent, builder: (_) => _TrashActions(asset: asset)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(fit: StackFit.expand, children: [
          MediaThumb(asset, isOriginal: false, thumbnailSize: const ThumbnailSize.square(300), fit: BoxFit.cover),
          Container(color: Colors.black.withOpacity(.35)),
          const Center(child: Icon(Icons.schedule_rounded, color: Colors.white, size: 22)),
        ]),
      ),
    );
  }
}

class _TrashActions extends StatelessWidget {
  const _TrashActions({required this.asset});
  final AssetEntity asset;
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: LiquidGlass(
          radius: 26,
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            LiquidButton(label: 'Restore', icon: Icons.restore_rounded, primary: true, onTap: () {
              MediaStore.instance.restore(asset);
              Navigator.pop(context);
            }),
            const SizedBox(height: 10),
            LiquidButton(label: 'Delete forever', icon: Icons.delete_forever_rounded, onTap: () async {
              await MediaStore.instance.deleteForever(asset);
              if (context.mounted) Navigator.pop(context);
            }),
          ]),
        ),
      ),
    );
  }
}

class PrivateFolderScreen extends StatefulWidget {
  const PrivateFolderScreen({super.key});
  @override
  State<PrivateFolderScreen> createState() => _PrivateFolderScreenState();
}

class _PrivateFolderScreenState extends State<PrivateFolderScreen> {
  bool _unlocked = false;
  final _pwd = TextEditingController();

  @override
  void initState() {
    super.initState();
    MediaStore.instance.addListener(_onStore);
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    MediaStore.instance.removeListener(_onStore);
    _pwd.dispose();
    super.dispose();
  }

  Future<void> _tryUnlock() async {
    final mode = await LockPrefs.getMode();
    if (mode == 'biometric') {
      final auth = LocalAuthentication();
      try {
        final ok = await auth.authenticate(localizedReason: 'Unlock Private folder', options: const AuthenticationOptions(stickyAuth: true));
        if (ok && mounted) setState(() => _unlocked = true);
      } catch (_) {}
      return;
    }
    if (_pwd.text.isEmpty) return;
    final key = mode == 'password' ? 'private_password' : 'private_pin';
    final has = await LockPrefs.hasSecret(key);
    if (!has) {
      await LockPrefs.setSecret(key, _pwd.text);
      if (mounted) setState(() => _unlocked = true);
      return;
    }
    final ok = await LockPrefs.checkSecret(key, _pwd.text);
    if (ok) {
      setState(() => _unlocked = true);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Wrong code')));
    }
    _pwd.clear();
  }

  @override
  Widget build(BuildContext context) {
    final items = MediaStore.instance.privateItems;
    return Scaffold(
      body: Stack(children: [
        const AnimatedAurora(),
        SafeArea(
          child: _unlocked
              ? CustomScrollView(
                  physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                  slivers: [
                    StretchyHeader(
                      title: 'Private',
                      subtitle: '${items.length} hidden items',
                      trailing: IconButton(onPressed: () => setState(() => _unlocked = false), icon: const Icon(Icons.lock_rounded)),
                    ),
                    if (items.isEmpty)
                      const SliverFillRemaining(hasScrollBody: false, child: Center(child: Text('Tap the lock on any photo to hide it here.')))
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                        sliver: SliverGrid(
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 6, crossAxisSpacing: 6),
                          delegate: SliverChildBuilderDelegate((c, i) => _AssetTile(asset: items[i], heroPrefix: 'priv'), childCount: items.length),
                        ),
                      ),
                  ],
                )
              : Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: LiquidGlass(
                      radius: 26,
                      padding: const EdgeInsets.all(26),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.lock_rounded, size: 40),
                        const SizedBox(height: 12),
                        Text('Private folder', style: Theme.of(context).textTheme.headlineMedium),
                        const SizedBox(height: 6),
                        Text('Uses the same lock method set in Settings.', textAlign: TextAlign.center, style: Theme.of(context).textTheme.labelSmall),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _pwd,
                          obscureText: true,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(hintText: 'Code', border: OutlineInputBorder()),
                        ),
                        const SizedBox(height: 16),
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          LiquidButton(label: 'Back', onTap: () => Navigator.pop(context)),
                          LiquidButton(label: 'Unlock', primary: true, icon: Icons.lock_open_rounded, onTap: _tryUnlock),
                        ]),
                      ]),
                    ),
                  ),
                ),
        ),
      ]),
    );
  }
}

// ──────────────────────────────────────────────────────────────
//  SETTINGS (theme, glass, motion, app lock setup, vault, library)
// ──────────────────────────────────────────────────────────────

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String? _lockMode;

  @override
  void initState() {
    super.initState();
    themeController.addListener(_onTheme);
    _loadLock();
  }

  Future<void> _loadLock() async {
    final m = await LockPrefs.getMode();
    if (mounted) setState(() => _lockMode = m);
  }

  void _onTheme() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    themeController.removeListener(_onTheme);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(children: [
        const AnimatedAurora(),
        SafeArea(
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              StretchyHeader(title: 'Settings', subtitle: 'Appearance, motion & vault', trailing: IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded))),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    _Section(title: 'Theme', children: [
                      _Tile(
                        title: 'Appearance',
                        subtitle: _modeLabel(themeController.mode),
                        trailing: DropdownButton<ThemeMode>(
                          value: themeController.mode,
                          underline: const SizedBox(),
                          items: const [
                            DropdownMenuItem(value: ThemeMode.system, child: Text('System')),
                            DropdownMenuItem(value: ThemeMode.light, child: Text('White')),
                            DropdownMenuItem(value: ThemeMode.dark, child: Text('Black')),
                          ],
                          onChanged: (m) {
                            if (m != null) themeController.setMode(m);
                          },
                        ),
                      ),
                      _Tile(
                        title: 'Accent color',
                        trailing: GestureDetector(
                          onTap: _pickAccent,
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: themeController.accent, boxShadow: [BoxShadow(color: themeController.accent.withOpacity(.6), blurRadius: 10)]),
                          ),
                        ),
                      ),
                    ]),
                    _Section(title: 'Liquid glass', children: [
                      _Tile(title: 'Glass opacity', trailing: SizedBox(width: 160, child: Slider(value: themeController.glassOpacity, onChanged: (v) => themeController.setGlassOpacity(v)))),
                      _Tile(title: 'High-gloss highlight', trailing: Switch(value: themeController.highGloss, onChanged: (v) => themeController.setHighGloss(v))),
                    ]),
                    _Section(title: 'Motion', children: [
                      _Tile(title: 'Reduce motion', subtitle: 'Smaller stretchy & spring effects', trailing: Switch(value: themeController.reducedMotion, onChanged: (v) => themeController.setReducedMotion(v))),
                    ]),
                    _Section(title: 'App lock', children: [
                      _Tile(
                        title: 'Lock method',
                        subtitle: _lockLabel(_lockMode),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).push(fadeRoute(const LockSetupScreen())).then(() => _loadLock()),
                      ),
                    ]),
                    _Section(title: 'Vault', children: [
                      _Tile(title: 'Private folder', subtitle: 'Hidden, lock protected', trailing: const Icon(Icons.chevron_right_rounded), onTap: () => Navigator.of(context).push(_fadeRoute(const PrivateFolderScreen()))),
                      _Tile(title: 'Favorites', trailing: const Icon(Icons.chevron_right_rounded), onTap: () => Navigator.of(context).push(_fadeRoute(const FavoritesScreen()))),
                      _Tile(title: 'Recently deleted', trailing: const Icon(Icons.chevron_right_rounded), onTap: () => Navigator.of(context).push(_fadeRoute(const TrashScreen()))),
                    ]),
                    _Section(title: 'Library', children: [
                      _Tile(title: 'Rescan library', subtitle: 'Reload photos and videos', trailing: const Icon(Icons.refresh_rounded), onTap: () => MediaStore.instance.refresh()),
                    ]),
                    const _Section(title: 'About', children: [
                      _Tile(title: 'One Gallery', subtitle: 'Version 1.0 · Local and private'),
                    ]),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ]),
    );
  }

  String _modeLabel(ThemeMode m) => m == ThemeMode.system ? 'System' : (m == ThemeMode.dark ? 'Black' : 'White');
  String _lockLabel(String? m) {
    switch (m) {
      case 'biometric':
        return 'Fingerprint / Face';
      case 'pattern':
        return 'Pattern';
      case 'pin':
        return 'PIN';
      case 'password':
        return 'Password';
      default:
        return 'Off';
    }
  }

  void _pickAccent() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: const Text('Pick accent'),
        content: SingleChildScrollView(child: ColorPicker(pickerColor: themeController.accent, onColorChanged: themeController.setAccent, enableAlpha: false, labelTypes: const [])),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 10),
          child: Text(title.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.3, color: Theme.of(context).textTheme.bodyLarge!.color!.withOpacity(.55))),
        ),
        LiquidGlass(radius: 22, child: Column(children: children)),
      ]),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.title, this.subtitle, this.trailing, this.onTap});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle!, style: Theme.of(context).textTheme.labelSmall)),
            ]),
          ),
          if (trailing != null) trailing!,
        ]),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────
//  LOCK SETUP (choose biometric / pattern / PIN / password)
// ──────────────────────────────────────────────────────────────

class LockSetupScreen extends StatefulWidget {
  const LockSetupScreen({super.key});
  @override
  State<LockSetupScreen> createState() => _LockSetupScreenState();
}

class _LockSetupScreenState extends State<LockSetupScreen> {
  String? _mode;

  @override
  void initState() {
    super.initState();
    LockPrefs.getMode().then((m) {
      if (mounted) setState(() => _mode = m);
    });
  }

  Future<void> _choose(String mode) async {
    if (mode == 'biometric') {
      final auth = LocalAuthentication();
      final can = await auth.canCheckBiometrics || await auth.isDeviceSupported();
      if (!can) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No biometrics available on this device')));
        return;
      }
      await LockPrefs.setMode('biometric');
      if (mounted) setState(() => _mode = 'biometric');
      return;
    }
    if (mode == 'pattern') {
      final result = await Navigator.of(context).push<bool>(_fadeRoute(const _SetPatternScreen()));
      if (result == true) setState(() => _mode = 'pattern');
      return;
    }
    if (mode == 'pin' || mode == 'password') {
      final result = await Navigator.of(context).push<bool>(_fadeRoute(_SetCodeScreen(mode: mode)));
      if (result == true) setState(() => _mode = mode);
      return;
    }
  }

  Future<void> _turnOff() async {
    await LockPrefs.setMode(null);
    setState(() => _mode = null);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(children: [
        const AnimatedAurora(),
        SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                OrbitCircle(icon: Icons.arrow_back_rounded, onTap: () => Navigator.pop(context)),
                const SizedBox(width: 12),
                Text('Lock method', style: Theme.of(context).textTheme.headlineMedium),
              ]),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                children: [
                  _lockOption('biometric', Icons.fingerprint_rounded, 'Fingerprint / Face', 'Use your device biometrics'),
                  _lockOption('pattern', Icons.pattern_rounded, 'Pattern', 'Draw a connect-the-dots pattern'),
                  _lockOption('pin', Icons.pin_rounded, 'PIN', '4 to 8 digit numeric code'),
                  _lockOption('password', Icons.password_rounded, 'Password', 'Any text password'),
                  const SizedBox(height: 10),
                  if (_mode != null) LiquidButton(label: 'Turn off lock', icon: Icons.lock_open_rounded, onTap: _turnOff),
                ],
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _lockOption(String key, IconData icon, String title, String subtitle) {
    final selected = _mode == key;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: () => _choose(key),
        child: LiquidGlass(
          radius: 20,
          tintOverride: selected ? themeController.accent.withOpacity(.25) : null,
          child: ListTile(
            leading: Icon(icon, color: themeController.accent),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(subtitle),
            trailing: selected ? Icon(Icons.check_circle_rounded, color: themeController.accent) : const Icon(Icons.chevron_right_rounded),
          ),
        ),
      ),
    );
  }
}

class _SetPatternScreen extends StatefulWidget {
  const _SetPatternScreen();
  @override
  State<_SetPatternScreen> createState() => _SetPatternScreenState();
}

class _SetPatternScreenState extends State<_SetPatternScreen> {
  List<int> _first = [];
  List<int> _confirm = [];
  bool _confirming = false;
  String _msg = 'Draw a pattern to set';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(children: [
        const AnimatedAurora(),
        SafeArea(
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(_msg, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 24),
              PatternPad(
                selected: _confirming ? _confirm : _first,
                onChanged: (sel) => setState(() {
                  if (_confirming) {
                    _confirm = sel;
                  } else {
                    _first = sel;
                  }
                }),
                onComplete: () async {
                  if (!_confirming) {
                    if (_first.length < 4) {
                      setState(() => _msg = 'Use at least 4 dots');
                      return;
                    }
                    setState(() {
                      _confirming = true;
                      _msg = 'Draw it again to confirm';
                    });
                  } else {
                    if (_confirm.join('-') == _first.join('-')) {
                      await LockPrefs.setSecret('lock_pattern', _first.join('-'));
                      await LockPrefs.setMode('pattern');
                      if (mounted) Navigator.pop(context, true);
                    } else {
                      setState(() {
                        _confirming = false;
                        _first = [];
                        _confirm = [];
                        _msg = 'Did not match. Draw again';
                      });
                    }
                  }
                },
              ),
              const SizedBox(height: 20),
              LiquidButton(label: 'Cancel', onTap: () => Navigator.pop(context, false)),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _SetCodeScreen extends StatefulWidget {
  const _SetCodeScreen({required this.mode});
  final String mode;
  @override
  State<_SetCodeScreen> createState() => _SetCodeScreenState();
}

class _SetCodeScreenState extends State<_SetCodeScreen> {
  final _a = TextEditingController();
  final _b = TextEditingController();
  String _err = '';

  Future<void> _save() async {
    if (widget.mode == 'pin' && (_a.text.length < 4 || _a.text.length > 8)) {
      setState(() => _err = 'PIN must be 4 to 8 digits');
      return;
    }
    if (widget.mode == 'password' && _a.text.length < 4) {
      setState(() => _err = 'Password must be at least 4 characters');
      return;
    }
    if (_a.text != _b.text) {
      setState(() => _err = 'Codes do not match');
      return;
    }
    final key = widget.mode == 'pin' ? 'lock_pin' : 'lock_password';
    await LockPrefs.setSecret(key, _a.text);
    await LockPrefs.setMode(widget.mode);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final isPin = widget.mode == 'pin';
    return Scaffold(
      body: Stack(children: [
        const AnimatedAurora(),
        SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: LiquidGlass(
                radius: 26,
                padding: const EdgeInsets.all(26),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(isPin ? Icons.pin_rounded : Icons.password_rounded, size: 48),
                  const SizedBox(height: 12),
                  Text(isPin ? 'Set a PIN' : 'Set a password', style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _a,
                    obscureText: true,
                    keyboardType: isPin ? TextInputType.number : TextInputType.text,
                    decoration: const InputDecoration(labelText: 'New code', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _b,
                    obscureText: true,
                    keyboardType: isPin ? TextInputType.number : TextInputType.text,
                    decoration: InputDecoration(labelText: 'Confirm', border: const OutlineInputBorder(), errorText: _err.isEmpty ? null : _err),
                  ),
                  const SizedBox(height: 16),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    LiquidButton(label: 'Cancel', onTap: () => Navigator.pop(context, false)),
                    LiquidButton(label: 'Save', primary: true, icon: Icons.check_rounded, onTap: _save),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

// ──────────────────────────────────────────────────────────────
//  ROUTE TRANSITION
// ──────────────────────────────────────────────────────────────

Route<T> _fadeRoute<T>(Widget page) {
  final reduced = themeController.reducedMotion;
  return PageRouteBuilder<T>(
    transitionDuration: Duration(milliseconds: reduced ? 180 : 380),
    reverseTransitionDuration: Duration(milliseconds: reduced ? 140 : 280),
    pageBuilder: (, , ) => page,
    transitionsBuilder: (_, a, __, child) {
      final curved = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
      return FadeTransition(opacity: curved, child: ScaleTransition(scale: Tween<double>(begin: reduced ? 1.0 : .96, end: 1.0).animate(curved), child: child));
    },
  );
}
