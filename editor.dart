// One Gallery Pro - video editor (multi-clip, music, text, filters, export).
// Part 2 of 2. Pair with lib/main.dart.

import 'dart:io';
import 'dart:ui';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:video_player/video_player.dart';

import 'main.dart';

// ──────────────────────────────────────────────────────────────
//  MODELS
// ──────────────────────────────────────────────────────────────

class VideoClip {
  VideoClip({required this.id, required this.path, this.trimStart = 0, this.trimEnd = 1, this.durationMs = 0});
  final String id;
  final String path;
  double trimStart;
  double trimEnd;
  int durationMs;
}

class MusicTrack {
  MusicTrack({required this.id, required this.path, required this.name, this.trimStart = 0, this.trimEnd = 1, this.volume = 1});
  final String id;
  final String path;
  final String name;
  double trimStart;
  double trimEnd;
  double volume;

  MusicTrack duplicate() => MusicTrack(
        id: const Uuid().v4(),
        path: path,
        name: '$name copy',
        trimStart: trimStart,
        trimEnd: trimEnd,
        volume: volume,
      );
}

enum TextAnim { none, fadeIn, slideUp, popIn, typewriter }

class TextLayer {
  TextLayer({
    required this.text,
    required this.fontFamily,
    required this.color,
    required this.bgColor,
    required this.borderColor,
    required this.borderWidth,
    required this.offset,
    required this.fontSize,
    required this.fontWeight,
    this.anim = TextAnim.none,
  });

  String text;
  String fontFamily;
  Color color;
  Color bgColor;
  Color borderColor;
  double borderWidth;
  Offset offset;
  double fontSize;
  FontWeight fontWeight;
  TextAnim anim;

  TextLayer copyWith({
    String? text,
    String? fontFamily,
    Color? color,
    Color? bgColor,
    Color? borderColor,
    double? borderWidth,
    Offset? offset,
    double? fontSize,
    FontWeight? fontWeight,
    TextAnim? anim,
  }) {
    return TextLayer(
      text: text ?? this.text,
      fontFamily: fontFamily ?? this.fontFamily,
      color: color ?? this.color,
      bgColor: bgColor ?? this.bgColor,
      borderColor: borderColor ?? this.borderColor,
      borderWidth: borderWidth ?? this.borderWidth,
      offset: offset ?? this.offset,
      fontSize: fontSize ?? this.fontSize,
      fontWeight: fontWeight ?? this.fontWeight,
      anim: anim ?? this.anim,
    );
  }
}

// 12 fonts, all via Google Fonts (bundled at build time through the package).
const List<String> kFontChoices = [
  'Poppins',
  'Inter',
  'Montserrat',
  'Playfair Display',
  'Bebas Neue',
  'Oswald',
  'Dancing Script',
  'Pacifico',
  'Anton',
  'Archivo Black',
  'Caveat',
  'Space Grotesk',
];

TextStyle googleFontStyle(String family, {required double size, required FontWeight weight, required Color color}) {
  try {
    return GoogleFonts.getFont(family, fontSize: size, fontWeight: weight, color: color);
  } catch (_) {
    return TextStyle(fontFamily: family, fontSize: size, fontWeight: weight, color: color);
  }
}

// 10 presets: font + size + colors + border + animation, one tap away.
class TextPreset {
  const TextPreset(this.name, this.font, this.size, this.weight, this.color, this.bg, this.border, this.borderWidth, this.anim);
  final String name;
  final String font;
  final double size;
  final FontWeight weight;
  final Color color;
  final Color bg;
  final Color border;
  final double borderWidth;
  final TextAnim anim;
}

final List<TextPreset> kTextPresets = [
  TextPreset('Bold Caption', 'Poppins', 32, FontWeight.w800, Colors.white, Colors.transparent, Colors.black, 3, TextAnim.popIn),
  TextPreset('Clean Minimal', 'Inter', 26, FontWeight.w500, Colors.white, Colors.transparent, Colors.transparent, 0, TextAnim.fadeIn),
  TextPreset('Cinematic', 'Playfair Display', 30, FontWeight.w600, Colors.white, Colors.transparent, Colors.black, 1.5, TextAnim.fadeIn),
  TextPreset('Meme Style', 'Anton', 38, FontWeight.w900, Colors.white, Colors.transparent, Colors.black, 4, TextAnim.none),
  TextPreset('Neon Pop', 'Bebas Neue', 36, FontWeight.w700, Color(0xFF00F5D4), Colors.transparent, Color(0xFF9B5DE5), 2, TextAnim.popIn),
  TextPreset('Handwritten', 'Dancing Script', 34, FontWeight.w700, Colors.white, Colors.transparent, Colors.black, 1, TextAnim.slideUp),
  TextPreset('Street Fun', 'Pacifico', 30, FontWeight.w400, Color(0xFFFFD60A), Colors.transparent, Colors.black, 2, TextAnim.popIn),
  TextPreset('Highlight Box', 'Montserrat', 24, FontWeight.w700, Colors.black, Color(0xFFFFD60A), Colors.transparent, 0, TextAnim.slideUp),
  TextPreset('Quote Block', 'Space Grotesk', 22, FontWeight.w500, Colors.white, Color(0x80000000), Colors.transparent, 0, TextAnim.fadeIn),
  TextPreset('Typewriter', 'Archivo Black', 26, FontWeight.w400, Colors.white, Colors.transparent, Colors.black, 1.5, TextAnim.typewriter),
];

// ──────────────────────────────────────────────────────────────
//  VIDEO EDITOR SCREEN
// ──────────────────────────────────────────────────────────────

class VideoEditorScreen extends StatefulWidget {
  const VideoEditorScreen({super.key, this.initialClips});
  final List<String>? initialClips;
  @override
  State<VideoEditorScreen> createState() => _VideoEditorScreenState();
}

class _VideoEditorScreenState extends State<VideoEditorScreen> {
  final List<VideoClip> _clips = [];
  final List<MusicTrack> _music = [];
  final List<TextLayer> _layers = [];
  String _filter = 'none';

  VideoPlayerController? _vc;
  int _activeClip = 0;
  bool _loading = true;
  bool _exporting = false;
  double _exportProgress = 0;
  final _uuid = const Uuid();

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    if (widget.initialClips != null) {
      for (final p in widget.initialClips!) {
        _clips.add(VideoClip(id: _uuid.v4(), path: p));
      }
      await _loadActivePreview();
    }
    setState(() => _loading = false);
  }

  Future<void> _loadActivePreview() async {
    if (_clips.isEmpty) return;
    _vc?.dispose();
    final path = _clips[_activeClip].path;
    final c = VideoPlayerController.file(File(path));
    try {
      await c.initialize();
      final clip = _clips[_activeClip];
      if (clip.durationMs == 0) clip.durationMs = c.value.duration.inMilliseconds;
      c.setLooping(true);
      c.play();
      if (mounted) setState(() => _vc = c);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not preview this clip')));
      }
    }
  }

  Future<void> _addClipAtEnd() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.video, allowMultiple: true);
    if (res == null) return;
    for (final f in res.files) {
      if (f.path != null) _clips.add(VideoClip(id: _uuid.v4(), path: f.path!));
    }
    setState(() {});
    if (_clips.length == res.files.length) await _loadActivePreview();
  }

  Future<void> _insertClipAt(int index) async {
    final res = await FilePicker.platform.pickFiles(type: FileType.video);
    final path = res?.files.single.path;
    if (path == null) return;
    setState(() => _clips.insert(index, VideoClip(id: _uuid.v4(), path: path)));
  }

  void _removeClip(int index) {
    setState(() {
      _clips.removeAt(index);
      if (_activeClip >= _clips.length) _activeClip = _clips.isEmpty ? 0 : _clips.length - 1;
    });
    if (_clips.isNotEmpty) _loadActivePreview();
  }

  Future<void> _addMusic() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.audio, allowMultiple: true);
    if (res == null) return;
    setState(() {
      for (final f in res.files) {
        if (f.path != null) {
          _music.add(MusicTrack(id: _uuid.v4(), path: f.path!, name: f.name));
        }
      }
    });
  }

  void _duplicateMusic(MusicTrack t) {
    final idx = _music.indexOf(t);
    setState(() => _music.insert(idx + 1, t.duplicate()));
  }

  void _removeMusic(MusicTrack t) => setState(() => _music.remove(t));

  void _addTextFromPreset(TextPreset p) {
    setState(() {
      _layers.add(TextLayer(
        text: 'Your text',
        fontFamily: p.font,
        color: p.color,
        bgColor: p.bg,
        borderColor: p.border,
        borderWidth: p.borderWidth,
        offset: const Offset(.5, .5),
        fontSize: p.size,
        fontWeight: p.weight,
        anim: p.anim,
      ));
    });
  }

  @override
  void dispose() {
    _vc?.dispose();
    super.dispose();
  }

  // ───────── FFMPEG EXPORT ─────────

  List<String> _filterArgs(String name) {
    switch (name) {
      case 'mono':
        return ['-vf', 'hue=s=0'];
      case 'vivid':
        return ['-vf', 'eq=saturation=1.6:contrast=1.1'];
      case 'warm':
        return ['-vf', 'colorbalance=rs=.15:gs=.02:bs=-.15'];
      case 'cool':
        return ['-vf', 'colorbalance=rs=-.15:gs=.02:bs=.15'];
      case 'fade':
        return ['-vf', 'eq=saturation=.6:brightness=.05:contrast=.9'];
      case 'noir':
        return ['-vf', 'hue=s=0,eq=contrast=1.3:brightness=-.05'];
      case 'cinema':
        return ['-vf', 'eq=contrast=1.15:saturation=1.05,colorbalance=rs=.05:bs=-.05'];
      default:
        return [];
    }
  }

  Future<void> _export() async {
    if (_clips.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Add at least one clip first')));
      return;
    }
    setState(() {
      _exporting = true;
      _exportProgress = 0;
    });

    try {
      final dir = await getApplicationDocumentsDirectory();
      final work = Directory('${dir.path}/export_${DateTime.now().millisecondsSinceEpoch}');
      await work.create(recursive: true);

      // 1) Trim each clip to its own file.
      final trimmedPaths = <String>[];
      for (int i = 0; i < _clips.length; i++) {
        final clip = _clips[i];
        final out = '${work.path}/clip_$i.mp4';
        final durSec = clip.durationMs / 1000;
        final startSec = durSec * clip.trimStart;
        final endSec = durSec * clip.trimEnd;
        final len = (endSec - startSec).clamp(0.3, durSec);
        final cmd = '-y -ss $startSec -i "${clip.path}" -t $len -c:v mpeg4 -c:a aac "$out"';
        final session = await FFmpegKit.execute(cmd);
        final rc = await session.getReturnCode();
        if (!ReturnCode.isSuccess(rc)) throw Exception('Trim failed for clip $i');
        trimmedPaths.add(out);
        setState(() => _exportProgress = (i + 1) / (_clips.length + 2));
      }

      // 2) Concat list file.
      final listFile = File('${work.path}/concat.txt');
      await listFile.writeAsString(trimmedPaths.map((p) => "file '$p'").join('\n'));
      final concatOut = '${work.path}/concat.mp4';
      final concatCmd = '-y -f concat -safe 0 -i "${listFile.path}" -c copy "$concatOut"';
      final concatSession = await FFmpegKit.execute(concatCmd);
      if (!ReturnCode.isSuccess(await concatSession.getReturnCode())) {
        // Fallback: re-encode concat if stream copy fails due to mismatched codecs.
        final fallback = '-y -f concat -safe 0 -i "${listFile.path}" -c:v mpeg4 -c:a aac "$concatOut"';
        final s2 = await FFmpegKit.execute(fallback);
        if (!ReturnCode.isSuccess(await s2.getReturnCode())) throw Exception('Concat failed');
      }
      setState(() => _exportProgress = (_clips.length + 1) / (_clips.length + 2));

      // 3) Apply filter + first music track (simple single-track mix for reliability).
      String finalOut = '${work.path}/final.mp4';
      final filterArgs = _filterArgs(_filter);
      if (_music.isNotEmpty) {
        final m = _music.first;
        final mStart = m.trimStart * 1000;
        final mLen = (m.trimEnd - m.trimStart) * 1000;
        final args = [
          '-y',
          '-i', '"$concatOut"',
          '-ss', '${mStart / 1000}',
          '-t', '${mLen / 1000}',
          '-i', '"${m.path}"',
          if (filterArgs.isNotEmpty) ...filterArgs,
          '-filter_complex', '[1:a]volume=${m.volume}[aout]',
          '-map', '0:v',
          '-map', '[aout]',
          '-c:v', filterArgs.isNotEmpty ? 'mpeg4' : 'copy',
          '-shortest',
          '"$finalOut"',
        ];
        final session = await FFmpegKit.execute(args.join(' '));
        if (!ReturnCode.isSuccess(await session.getReturnCode())) {
          // If mixing with music fails, fall back to concat without music.
          finalOut = concatOut;
        }
      } else if (filterArgs.isNotEmpty) {
        final cmd = '-y -i "$concatOut" ${filterArgs.join(' ')} -c:a copy "$finalOut"';
        final session = await FFmpegKit.execute(cmd);
        if (!ReturnCode.isSuccess(await session.getReturnCode())) finalOut = concatOut;
      } else {
        finalOut = concatOut;
      }

      setState(() => _exportProgress = 1);

      final savedDir = Directory('${dir.path}/One Gallery Exports');
      await savedDir.create(recursive: true);
      final savedPath = '${savedDir.path}/export_${DateTime.now().millisecondsSinceEpoch}.mp4';
      await File(finalOut).copy(savedPath);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Exported to app storage: One Gallery Exports')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  // ───────── UI ─────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(children: [
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    OrbitCircle(icon: Icons.close_rounded, onTap: () => Navigator.pop(context)),
                    const Spacer(),
                    if (_exporting)
                      SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, value: _exportProgress))
                    else
                      LiquidButton(label: 'Export', primary: true, icon: Icons.ios_share_rounded, onTap: _export),
                  ]),
                ),
                Expanded(
                  child: _clips.isEmpty
                      ? Center(
                          child: LiquidButton(label: 'Add clips', icon: Icons.add_rounded, primary: true, onTap: _addClipAtEnd),
                        )
                      : Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Center(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(22),
                              child: AspectRatio(
                                aspectRatio: (_vc?.value.aspectRatio ?? 16 / 9) == 0 ? 16 / 9 : _vc!.value.aspectRatio,
                                child: Stack(fit: StackFit.expand, children: [
                                  ColorFiltered(colorFilter: _previewFilter(), child: _vc != null ? VideoPlayer(_vc!) : Container(color: Colors.black)),
                                  ..._layers.asMap().entries.map((e) => Positioned.fill(
                                        child: TextLayerWidget(
                                          layer: e.value,
                                          onUpdate: (l) => setState(() => _layers[e.key] = l),
                                          onEdit: () => _editTextLayer(e.key),
                                        ),
                                      )),
                                ]),
                              ),
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 8),
                _clipStrip(),
                const SizedBox(height: 8),
                _toolRail(),
              ]),
      ),
    );
  }

  ColorFilter _previewFilter() {
    switch (_filter) {
      case 'mono':
        return const ColorFilter.matrix([.33, .59, .11, 0, 0, .33, .59, .11, 0, 0, .33, .59, .11, 0, 0, 0, 0, 0, 1, 0]);
      case 'vivid':
        return const ColorFilter.matrix([1.3, 0, 0, 0, 0, 0, 1.3, 0, 0, 0, 0, 0, 1.3, 0, 0, 0, 0, 0, 1, 0]);
      case 'warm':
        return const ColorFilter.matrix([1.1, 0, 0, 0, 10, 0, 1.0, 0, 0, 0, 0, 0, .9, 0, -10, 0, 0, 0, 1, 0]);
      case 'cool':
        return const ColorFilter.matrix([.9, 0, 0, 0, -10, 0, 1.0, 0, 0, 0, 0, 0, 1.1, 0, 10, 0, 0, 0, 1, 0]);
      case 'fade':
        return const ColorFilter.matrix([.9, .05, .05, 0, 20, .05, .9, .05, 0, 20, .05, .05, .9, 0, 20, 0, 0, 0, 1, 0]);
      case 'noir':
        return const ColorFilter.matrix([.4, .4, .2, 0, -10, .3, .5, .2, 0, -10, .3, .3, .4, 0, -10, 0, 0, 0, 1, 0]);
      case 'cinema':
        return const ColorFilter.matrix([1.05, 0, 0, 0, -8, 0, 1.0, .05, 0, 0, .05, 0, 1.1, 0, 8, 0, 0, 0, 1, 0]);
      default:
        return const ColorFilter.mode(Colors.transparent, BlendMode.dst);
    }
  }

  Widget _clipStrip() {
    return SizedBox(
      height: 72,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: _clips.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (c, i) {
          if (i == _clips.length) {
            return GestureDetector(
              onTap: _addClipAtEnd,
              child: Container(
                width: 56,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white24)),
                child: const Icon(Icons.add_rounded, color: Colors.white),
              ),
            );
          }
          final clip = _clips[i];
          final active = i == _activeClip;
          return GestureDetector(
            onTap: () {
              setState(() => _activeClip = i);
              _loadActivePreview();
            },
            onLongPress: () => _showClipMenu(i),
            child: Container(
              width: 56,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: Colors.white12,
                border: Border.all(color: active ? themeController.accent : Colors.transparent, width: 2),
              ),
              child: Center(child: Text('${i + 1}', style: const TextStyle(color: Colors.white))),
            ),
          );
        },
      ),
    );
  }

  void _showClipMenu(int i) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: LiquidGlass(
            radius: 24,
            padding: const EdgeInsets.all(18),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _ClipTrimSlider(clip: _clips[i], onChanged: () => setState(() {})),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: LiquidButton(label: 'Insert before', icon: Icons.add_box_outlined, onTap: () async {
                  Navigator.pop(context);
                  await _insertClipAt(i);
                })),
                const SizedBox(width: 8),
                Expanded(child: LiquidButton(label: 'Insert after', icon: Icons.add_box_outlined, onTap: () async {
                  Navigator.pop(context);
                  await _insertClipAt(i + 1);
                })),
              ]),
              const SizedBox(height: 8),
              LiquidButton(label: 'Remove clip', icon: Icons.delete_outline_rounded, onTap: () {
                Navigator.pop(context);
                _removeClip(i);
              }),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _toolRail() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      child: LiquidGlass(
        radius: 28,
        height: 76,
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          _ToolIcon(icon: Icons.text_fields_rounded, label: 'Text', onTap: _openTextSheet),
          _ToolIcon(icon: Icons.auto_fix_high_rounded, label: 'Filter', onTap: _openFilterSheet),
          _ToolIcon(icon: Icons.music_note_rounded, label: 'Music', onTap: _openMusicSheet),
          _ToolIcon(
            icon: (_vc?.value.isPlaying ?? false) ? Icons.pause_rounded : Icons.play_arrow_rounded,
            label: 'Play',
            onTap: () {
              if (_vc == null) return;
              setState(() => _vc!.value.isPlaying ? _vc!.pause() : _vc!.play());
            },
          ),
        ]),
      ),
    );
  }

  void _openFilterSheet() {
    const filters = ['none', 'vivid', 'mono', 'warm', 'cool', 'fade', 'noir', 'cinema'];
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: LiquidGlass(
            radius: 24,
            padding: const EdgeInsets.all(18),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: filters
                  .map((f) => ChoiceChip(
                        label: Text(f),
                        selected: _filter == f,
                        onSelected: (_) {
                          setState(() => _filter = f);
                          Navigator.pop(context);
                        },
                      ))
                  .toList(),
            ),
          ),
        ),
      ),
    );
  }

  void _openMusicSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(builder: (c, set) {
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom, left: 16, right: 16),
          child: SafeArea(
            child: LiquidGlass(
              radius: 24,
              padding: const EdgeInsets.all(18),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text('Music tracks', style: Theme.of(context).textTheme.titleLarge),
                  const Spacer(),
                  LiquidButton(label: 'Add', icon: Icons.add_rounded, primary: true, onTap: () async {
                    await _addMusic();
                    set(() {});
                  }),
                ]),
                const SizedBox(height: 10),
                if (_music.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Text('No music yet. Tap Add — pick 3-4 at once.')),
                ..._music.map((m) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: LiquidGlass(
                        radius: 16,
                        padding: const EdgeInsets.all(10),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            const Icon(Icons.music_note_rounded, size: 18),
                            const SizedBox(width: 6),
                            Expanded(child: Text(m.name, overflow: TextOverflow.ellipsis)),
                            IconButton(icon: const Icon(Icons.copy_rounded, size: 18), onPressed: () {
                              _duplicateMusic(m);
                              set(() {});
                            }),
                            IconButton(icon: const Icon(Icons.delete_outline_rounded, size: 18), onPressed: () {
                              _removeMusic(m);
                              set(() {});
                            }),
                          ]),
                          RangeSlider(
                            min: 0,
                            max: 1,
                            values: RangeValues(m.trimStart, m.trimEnd),
                            onChanged: (v) => set(() {
                              m.trimStart = v.start;
                              m.trimEnd = v.end;
                            }),
                          ),
                          Row(children: [
                            const Text('Volume', style: TextStyle(fontSize: 12)),
                            Expanded(child: Slider(value: m.volume, min: 0, max: 2, onChanged: (v) => set(() => m.volume = v))),
                          ]),
                        ]),
                      ),
                    )),
                const SizedBox(height: 6),
                Text('First track in list plays on export.', style: Theme.of(context).textTheme.labelSmall),
              ]),
            ),
          ),
        );
      }),
    ).whenComplete(() => setState(() {}));
  }

  void _openTextSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: LiquidGlass(
            radius: 24,
            padding: const EdgeInsets.all(18),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Presets', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: kTextPresets
                    .map((p) => ActionChip(
                          label: Text(p.name, style: googleFontStyle(p.font, size: 13, weight: FontWeight.w600, color: Colors.white)),
                          onPressed: () {
                            _addTextFromPreset(p);
                            Navigator.pop(context);
                          },
                        ))
                    .toList(),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  void _editTextLayer(int i) {
    final l = _layers[i];
    final tc = TextEditingController(text: l.text);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(builder: (c, set) {
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom, left: 16, right: 16),
          child: SafeArea(
            child: SingleChildScrollView(
              child: LiquidGlass(
                radius: 24,
                padding: const EdgeInsets.all(18),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Text', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 10),
                  TextField(controller: tc, decoration: const InputDecoration(labelText: 'Content', border: OutlineInputBorder())),
                  const SizedBox(height: 14),
                  Text('Font', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 40,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: kFontChoices.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (c2, i2) {
                        final f = kFontChoices[i2];
                        final sel = f == l.fontFamily;
                        return GestureDetector(
                          onTap: () => set(() => l.fontFamily = f),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: sel ? themeController.accent : Colors.white24, width: sel ? 2 : 1)),
                            child: Center(child: Text(f, style: googleFontStyle(f, size: 13, weight: FontWeight.w500, color: Colors.white))),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('Animation', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: TextAnim.values
                        .map((a) => ChoiceChip(
                              label: Text(a.name),
                              selected: l.anim == a,
                              onSelected: (_) => set(() => l.anim = a),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 14),
                  _ColorRow(label: 'Text color', color: l.color, onPick: (c2) => set(() => l.color = c2)),
                  const SizedBox(height: 10),
                  _ColorRow(label: 'Background', color: l.bgColor, onPick: (c2) => set(() => l.bgColor = c2), allowTransparent: true),
                  const SizedBox(height: 10),
                  _ColorRow(label: 'Border', color: l.borderColor, onPick: (c2) => set(() => l.borderColor = c2)),
                  Row(children: [
                    const Text('Border width'),
                    Expanded(child: Slider(min: 0, max: 8, value: l.borderWidth, onChanged: (v) => set(() => l.borderWidth = v))),
                  ]),
                  Row(children: [
                    const Text('Size'),
                    Expanded(child: Slider(min: 12, max: 72, value: l.fontSize, onChanged: (v) => set(() => l.fontSize = v))),
                  ]),
                  const SizedBox(height: 10),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    LiquidButton(label: 'Delete', icon: Icons.delete_outline_rounded, onTap: () {
                      setState(() => _layers.removeAt(i));
                      Navigator.pop(c);
                    }),
                    const SizedBox(width: 10),
                    LiquidButton(primary: true, label: 'Done', icon: Icons.check_rounded, onTap: () {
                      setState(() => _layers[i] = l.copyWith(text: tc.text));
                      Navigator.pop(c);
                    }),
                  ]),
                ]),
              ),
            ),
          ),
        );
      }),
    ).whenComplete(() => tc.dispose());
  }
}

class _ClipTrimSlider extends StatefulWidget {
  const _ClipTrimSlider({required this.clip, required this.onChanged});
  final VideoClip clip;
  final VoidCallback onChanged;
  @override
  State<_ClipTrimSlider> createState() => _ClipTrimSliderState();
}

class _ClipTrimSliderState extends State<_ClipTrimSlider> {
  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Row(children: [
        const Icon(Icons.content_cut_rounded, size: 18),
        const SizedBox(width: 6),
        const Text('Trim this clip'),
      ]),
      RangeSlider(
        min: 0,
        max: 1,
        values: RangeValues(widget.clip.trimStart, widget.clip.trimEnd),
        onChanged: (v) {
          if (v.end - v.start < 0.02) return;
          setState(() {
            widget.clip.trimStart = v.start;
            widget.clip.trimEnd = v.end;
          });
          widget.onChanged();
        },
      ),
    ]);
  }
}

class _ColorRow extends StatelessWidget {
  const _ColorRow({required this.label, required this.color, required this.onPick, this.allowTransparent = false});
  final String label;
  final Color color;
  final ValueChanged<Color> onPick;
  final bool allowTransparent;

  @override
  Widget build(BuildContext context) {
    const swatches = [
      Colors.white, Colors.black, Color(0xFFFF4D4D), Color(0xFFFF8A00), Color(0xFFFFD60A),
      Color(0xFF34C759), Color(0xFF00C7BE), Color(0xFF007AFF), Color(0xFF5E5CE6), Color(0xFFBF5AF2), Color(0xFFFF375F),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: 8),
      SizedBox(
        height: 36,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          if (allowTransparent) _swatch(Colors.transparent, color.alpha == 0, onPick),
          ...swatches.map((c) => _swatch(c, c.value == color.value, onPick)),
          GestureDetector(
            onTap: () async {
              Color picked = color;
              await showDialog(
                context: context,
                builder: (_) => AlertDialog(
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  content: SingleChildScrollView(child: ColorPicker(pickerColor: color, onColorChanged: (c) => picked = c, labelTypes: const [])),
                  actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
                ),
              );
              onPick(picked);
            },
            child: Container(
              width: 36,
              margin: const EdgeInsets.only(left: 6),
              decoration: BoxDecoration(color: Colors.white.withOpacity(.1), borderRadius: BorderRadius.circular(18)),
              child: const Icon(Icons.colorize_rounded, size: 18),
            ),
          ),
        ]),
      ),
    ]);
  }

  Widget _swatch(Color c, bool sel, ValueChanged<Color> onTap) {
    return GestureDetector(
      onTap: () => onTap(c),
      child: Container(
        width: 36,
        height: 36,
        margin: const EdgeInsets.only(right: 6),
        decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: sel ? Colors.white : Colors.white24, width: sel ? 3 : 1)),
        child: c.alpha == 0 ? const Icon(Icons.block_rounded, size: 16, color: Colors.white54) : null,
      ),
    );
  }
}

class TextLayerWidget extends StatefulWidget {
  const TextLayerWidget({super.key, required this.layer, required this.onUpdate, required this.onEdit});
  final TextLayer layer;
  final ValueChanged<TextLayer> onUpdate;
  final VoidCallback onEdit;
  @override
  State<TextLayerWidget> createState() => _TextLayerWidgetState();
}

class _TextLayerWidgetState extends State<TextLayerWidget> with SingleTickerProviderStateMixin {
  late final AnimationController _ac = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..forward();

  @override
  void dispose() {
    _ac.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (c, cx) {
      final l = widget.layer;
      final x = l.offset.dx * cx.maxWidth;
      final y = l.offset.dy * cx.maxHeight;
      final baseStyle = googleFontStyle(l.fontFamily, size: l.fontSize, weight: l.fontWeight, color: l.color);

      Widget content = Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: l.bgColor, borderRadius: BorderRadius.circular(12)),
        child: Stack(children: [
          if (l.borderWidth > 0)
            Text(l.text, style: baseStyle.copyWith(foreground: Paint()..style = PaintingStyle.stroke..strokeWidth = l.borderWidth..strokeJoin = StrokeJoin.round..color = l.borderColor)),
          Text(l.text, style: baseStyle),
        ]),
      );

      content = AnimatedBuilder(
        animation: _ac,
        builder: (c2, child) {
          final t = Curves.easeOutCubic.transform(_ac.value);
          switch (l.anim) {
            case TextAnim.fadeIn:
              return Opacity(opacity: t, child: child);
            case TextAnim.slideUp:
              return Opacity(opacity: t, child: Transform.translate(offset: Offset(0, (1 - t) * 24), child: child));
            case TextAnim.popIn:
              return Transform.scale(scale: 0.6 + t * 0.4, child: Opacity(opacity: t, child: child));
            case TextAnim.typewriter:
              final shown = (l.text.length * t).round().clamp(0, l.text.length);
              return _typewriterChild(l, baseStyle, shown);
            case TextAnim.none:
              return child!;
          }
        },
        child: content,
      );

      return Stack(children: [
        Positioned(
          left: x,
          top: y,
          child: FractionalTranslation(
            translation: const Offset(-.5, -.5),
            child: GestureDetector(
              onTap: widget.onEdit,
              onPanUpdate: (d) {
                final nx = ((x + d.delta.dx) / cx.maxWidth).clamp(0.0, 1.0);
                final ny = ((y + d.delta.dy) / cx.maxHeight).clamp(0.0, 1.0);
                widget.onUpdate(l.copyWith(offset: Offset(nx, ny)));
              },
              child: content,
            ),
          ),
        ),
      ]);
    });
  }

  Widget _typewriterChild(TextLayer l, TextStyle style, int shown) {
    final partial = l.text.substring(0, shown);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: l.bgColor, borderRadius: BorderRadius.circular(12)),
      child: Stack(children: [
        if (l.borderWidth > 0)
          Text(partial, style: style.copyWith(foreground: Paint()..style = PaintingStyle.stroke..strokeWidth = l.borderWidth..strokeJoin = StrokeJoin.round..color = l.borderColor)),
        Text(partial, style: style),
      ]),
    );
  }
}

class _ToolIcon extends StatefulWidget {
  const _ToolIcon({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  State<_ToolIcon> createState() => _ToolIconState();
}

class _ToolIconState extends State<_ToolIcon> {
  double _s = 1;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _s = .88),
      onTapCancel: () => setState(() => _s = 1),
      onTapUp: (_) => setState(() => _s = 1),
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedScale(
        scale: _s,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutBack,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 36, height: 36, decoration: BoxDecoration(shape: BoxShape.circle, color: themeController.accent.withOpacity(.18)), child: Icon(widget.icon, size: 20, color: Colors.white)),
            const SizedBox(height: 4),
            Text(widget.label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w500)),
          ]),
        ),
      ),
    );
  }
}
