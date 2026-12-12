import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:watcher/watcher.dart';

/// Watches project files and hot-restarts the process when Dart sources change.
///
/// True Dart VM hot reload is not available for standalone server apps, so this
/// performs a process-level restart: spawn a replacement process, then exit.
class HotReload {
  final List<String> _watchPaths;
  final String _entryPoint;
  final Duration _debounce;
  final List<StreamSubscription<WatchEvent>> _subscriptions = [];
  Timer? _debounceTimer;
  bool _restarting = false;
  bool _stopped = false;

  /// Creates a hot-reload supervisor.
  ///
  /// [entryPoint] Path to the Dart file that boots the app (usually `main.dart`).
  /// [watchPaths] Directories to watch. Defaults to `lib`, `bin`, and the
  /// entry-point directory.
  /// [debounce] Minimum delay between restarts to coalesce bursty file events.
  HotReload({
    required String entryPoint,
    List<String>? watchPaths,
    Duration debounce = const Duration(milliseconds: 400),
  })  : _entryPoint = p.normalize(entryPoint),
        _debounce = debounce,
        _watchPaths = watchPaths ?? _defaultWatchPaths(entryPoint);

  static List<String> _defaultWatchPaths(String entryPoint) {
    final entryDir = p.dirname(p.normalize(entryPoint));
    final paths = <String>{'lib', 'bin'};
    if (entryDir.isNotEmpty && entryDir != '.') {
      paths.add(entryDir);
    }
    return paths.toList();
  }

  /// Starts watching for Dart file changes.
  Future<void> start() async {
    for (final watchPath in _watchPaths) {
      final directory = Directory(watchPath);
      if (!await directory.exists()) continue;

      final watcher = DirectoryWatcher(directory.path);
      final subscription = watcher.events.listen(_onWatchEvent);
      _subscriptions.add(subscription);
    }
    print('Hot reload watching: ${_watchPaths.join(', ')}');
  }

  void _onWatchEvent(WatchEvent event) {
    if (_restarting || _stopped) return;
    if (p.extension(event.path) != '.dart') return;
    // Ignore generated / tooling noise.
    if (event.path.contains('${p.separator}.dart_tool${p.separator}')) return;

    _debounceTimer?.cancel();
    _debounceTimer = Timer(_debounce, () {
      unawaited(_restart());
    });
  }

  Future<void> _restart() async {
    if (_restarting || _stopped) return;
    _restarting = true;

    print('Change detected — restarting...');

    try {
      final dartExecutable = Platform.resolvedExecutable;
      final args = <String>[_entryPoint, ...Platform.executableArguments];

      final process = await Process.start(
        dartExecutable,
        args,
        workingDirectory: Directory.current.path,
        environment: Platform.environment,
        mode: ProcessStartMode.detached,
      );

      // Detached child is the new server; exit this process so the port frees.
      print('Spawned replacement process (pid ${process.pid})');
      await stop();
      exit(0);
    } catch (e, st) {
      print('Hot reload restart failed: $e');
      print(st);
      _restarting = false;
    }
  }

  /// Cancels watchers. Does not close the HTTP server (caller owns that).
  Future<void> stop() async {
    _stopped = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    for (final sub in _subscriptions) {
      await sub.cancel();
    }
    _subscriptions.clear();
  }
}
