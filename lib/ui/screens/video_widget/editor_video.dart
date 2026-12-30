import 'dart:io';

import 'package:dio/dio.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mmb_app/ui/industry/widgets/animation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

/// Every on-screen video registers here; the exporter (template_edit.dart)
/// calls each one per frame with the timeline time in ms.
final Set<Future<void> Function(double ms)> kExportVideoSeekers = {};

/// Length (ms) of every loaded video. MP4 / GIF export of a design that has a
/// video is exactly as long as its longest video.
final Map<int, int> kExportVideoLengthsMs = {};

// ---------------- PRELOAD (before the editor is shown) ----------------
// The editor downloads + initialises every video of the open page BEFORE the
// canvas appears, so a video never pops in with a spinner. The initialised
// controller is handed to the widget (see _startVideo).
const Map<String, String> _kVideoHeaders = {
  // Browser-like headers to avoid 403 Forbidden.
  'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
  'Accept': 'video/webm,video/ogg,video/mp4;q=0.9,*/*;q=0.8',
};

// Android texture view shows a green strip (decoder padding) for some video
// sizes. The platform view crops it correctly.
final VideoViewType _kVideoViewType =
defaultTargetPlatform == TargetPlatform.android
    ? VideoViewType.platformView
    : VideoViewType.textureView;

final Map<String, VideoPlayerController> _preloadedVideos = {};
final Map<String, Future<void>> _preloadingVideos = {};

/// Initialises [url] (first frame ready, paused). Never throws.
Future<void> preloadEditorVideo(
    String url, {
      Duration timeout = const Duration(seconds: 30),
    }) {
  final key = url.trim();
  if (key.isEmpty || !(key.startsWith('http://') || key.startsWith('https://'))) {
    return Future<void>.value();
  }
  if (_preloadedVideos.containsKey(key)) return Future<void>.value();
  return _preloadingVideos.putIfAbsent(key, () async {
    VideoPlayerController? c;
    try {
      c = VideoPlayerController.networkUrl(
        Uri.parse(key),
        httpHeaders: _kVideoHeaders,
        viewType: _kVideoViewType,
      );
      await c.initialize().timeout(timeout);
      await c.setLooping(true);
      _preloadedVideos[key] = c;
      c = null; // ownership moved to the map
    } catch (e) {
      debugPrint('Editor video preload error: $e');
    } finally {
      // Failed / timed out: do not leave a half-initialised player behind.
      c?.dispose();
      _preloadingVideos.remove(key);
    }
  });
}

/// Hands the preloaded controller to the caller (it must dispose it).
VideoPlayerController? takePreloadedEditorVideo(String url) =>
    _preloadedVideos.remove(url.trim());

/// Editor closed: dispose every preloaded video that was never used.
void disposePreloadedEditorVideos() {
  for (final c in _preloadedVideos.values) {
    c.dispose();
  }
  _preloadedVideos.clear();
}

class EditorVideoWidget extends StatefulWidget {
  final String videoUrl;
  const EditorVideoWidget({super.key, required this.videoUrl});

  @override
  State<EditorVideoWidget> createState() => _EditorVideoWidgetState();
}

class _EditorVideoWidgetState extends State<EditorVideoWidget> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;

  // Every init / release bumps this. An initialize() that finishes after the
  // widget was disposed (or the url changed) sees an old number and stops.
  int _generation = 0;

  // Export: the video texture can NOT be captured by RepaintBoundary.toImage
  // (black frames), so while exporting the exact frame is taken from the file
  // and drawn as a normal image instead of the VideoPlayer texture.
  ImageProvider? _exportFrame;
  String? _exportFilePath;
  Future<String?>? _exportFileFuture;

  // All frames of the clip (JPEG, extracted ONCE per export with ffmpeg).
  static const int _extractFps = 15;
  Future<List<String>>? _framesFuture;
  Directory? _framesDir;

  @override
  void initState() {
    super.initState();
    kExportVideoSeekers.add(_seekForExport);
    kExportClockMs.addListener(_onExportClockChanged);
    _startVideo();
  }

  @override
  void didUpdateWidget(covariant EditorVideoWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      _releaseController();
      _exportFilePath = null;
      _exportFileFuture = null;
      _clearExportFrames();
      _isInitialized = false;
      _startVideo();
    }
  }

  /// Uses the controller the editor already initialised (no spinner, first
  /// frame is there from the very first build); otherwise loads it here.
  void _startVideo() {
    final pre = takePreloadedEditorVideo(widget.videoUrl);
    if (pre == null) {
      _initVideo();
      return;
    }
    _generation++;
    _controller = pre;
    _isInitialized = true;
    kExportVideoLengthsMs[hashCode] = pre.value.duration.inMilliseconds;
    pre.setLooping(true);
    pre.play(); // auto-play like a background video
  }

  /// Export finished (clock back to null): show the live video again.
  void _onExportClockChanged() {
    if (kExportClockMs.value != null) return;
    if (_exportFrame != null && mounted) {
      setState(() => _exportFrame = null);
    }
    _clearExportFrames();
    final c = _controller;
    if (c != null && _isInitialized && !c.value.isPlaying) {
      c.seekTo(Duration.zero);
      c.play();
    }
  }

  /// Local file for frame extraction (network videos are downloaded once).
  Future<String?> _prepareExportFile() {
    return _exportFileFuture ??= () async {
      try {
        final url = widget.videoUrl.trim();
        if (!url.startsWith('http://') && !url.startsWith('https://')) {
          return url.startsWith('file://') ? Uri.parse(url).toFilePath() : url;
        }
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/mmb_vid_${url.hashCode}.mp4');
        if (!await file.exists() || await file.length() == 0) {
          await Dio().download(
            url,
            file.path,
            options: Options(
              headers: {'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'},
            ),
          );
        }
        return file.path;
      } catch (e) {
        debugPrint('Export video download error: $e');
        return null;
      }
    }();
  }

  void _clearExportFrames() {
    final dir = _framesDir;
    _framesFuture = null;
    _framesDir = null;
    if (dir != null) {
      dir.delete(recursive: true).catchError((_) => dir);
    }
  }

  /// Extracts every frame of the clip once (ffmpeg) and returns the paths.
  Future<List<String>> _extractFrames(String videoPath) async {
    try {
      final tmp = await getTemporaryDirectory();
      final dir = await Directory(
        '${tmp.path}/mmb_vframes_${DateTime.now().millisecondsSinceEpoch}',
      ).create(recursive: true);
      _framesDir = dir;
      final cmd =
          '-y -i "$videoPath" -vf "fps=$_extractFps,scale=1080:-2" -q:v 3 '
          '"${dir.path}/f_%05d.jpg"';
      final session = await FFmpegKit.execute(cmd);
      final rc = await session.getReturnCode();
      if (!ReturnCode.isSuccess(rc)) return const [];
      final files = dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.jpg'))
          .map((f) => f.path)
          .toList()
        ..sort();
      return files;
    } catch (e) {
      debugPrint('Export frame extract error: $e');
      return const [];
    }
  }

  /// Called by the exporter for every frame with the timeline time in ms.
  Future<void> _seekForExport(double ms) async {
    final c = _controller;
    if (c == null || !_isInitialized || !c.value.isInitialized) return;
    final total = c.value.duration.inMilliseconds;
    if (total <= 0) return;
    if (c.value.isPlaying) await c.pause();
    final pos = (ms * c.value.playbackSpeed).round() % total; // loops like editor

    _exportFilePath ??= await _prepareExportFile();
    final path = _exportFilePath;
    if (path != null) {
      final frames = await (_framesFuture ??= _extractFrames(path));
      if (frames.isNotEmpty && mounted) {
        final index = (pos * _extractFps / 1000).floor().clamp(
          0,
          frames.length - 1,
        );
        final image = FileImage(File(frames[index]));
        await precacheImage(image, context);
        if (!mounted) return;
        setState(() => _exportFrame = image);
        return;
      }
    }
    // Fallback: seek the texture (may be black on some devices).
    await c.seekTo(Duration(milliseconds: pos));
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }

  /// ALWAYS disposes the player, even while initialize() is still running.
  /// (Before, a player that was not initialised yet was never disposed: its
  /// ExoPlayer kept downloading the whole video into the Java heap until the
  /// app died with OutOfMemoryError.)
  void _releaseController() {
    _generation++;
    final c = _controller;
    _controller = null;
    _isInitialized = false;
    kExportVideoLengthsMs.remove(hashCode);
    c?.dispose();
  }

  Future<void> _initVideo() async {
    final url = widget.videoUrl.trim();
    if (url.isEmpty) return;

    final gen = ++_generation;
    // Send browser-like headers to avoid 403 Forbidden.
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(url),
      httpHeaders: _kVideoHeaders,
      viewType: _kVideoViewType,
    );
    _controller = controller;

    try {
      await controller.initialize();
      // Disposed / url changed while loading: _releaseController already
      // disposed this controller.
      if (!mounted || gen != _generation) return;
      await controller.setLooping(true);
      await controller.play(); // auto-play like a background video
      if (!mounted || gen != _generation) return;
      kExportVideoLengthsMs[hashCode] = controller.value.duration.inMilliseconds;
      setState(() => _isInitialized = true);
    } catch (e) {
      debugPrint('Editor Video Init Error: $e');
      if (gen == _generation) {
        _controller = null;
        _isInitialized = false;
        controller.dispose();
      }
    }
  }

  @override
  void dispose() {
    kExportVideoSeekers.remove(_seekForExport);
    kExportClockMs.removeListener(_onExportClockChanged);
    _clearExportFrames();
    _releaseController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (!_isInitialized || controller == null) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: CircularProgressIndicator(color: Colors.red, strokeWidth: 2),
        ),
      );
    }
    final frame = _exportFrame;
    if (frame != null) {
      return _fillBox(
        Image(image: frame, fit: BoxFit.cover, gaplessPlayback: true),
      );
    }
    final size = controller.value.size;
    return _fillBox(
      FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: size.width > 0 ? size.width : 1,
          height: size.height > 0 ? size.height : 1,
          child: VideoPlayer(controller),
        ),
      ),
    );
  }

  /// Fills the item box. The video is drawn slightly bigger and clipped, so a
  /// thin black line at the edge of the clip is pushed out of view.
  Widget _fillBox(Widget child) {
    return SizedBox.expand(
      child: ClipRect(child: Transform.scale(scale: 1.02, child: child)),
    );
  }
}