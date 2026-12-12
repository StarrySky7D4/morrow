import 'package:file_selector/file_selector.dart';
import 'pending_ui_writes.dart';
import 'plugins/workbench_recovery.dart';
import 'plugins/legacy_library_location.dart';
import 'plugins/workbench_shutdown.dart';
import 'plugins/application_shutdown.dart';
import 'plugins/workbench_self_check.dart';
import 'plugins/canvas_self_check.dart';
import 'dart:io';
import 'dart:ui' show FrameTiming, FramePhase;
import 'plugins/startup_probe.dart';
import 'plugins/workbench_startup.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_i18n/morrow_i18n.dart';
import 'package:path_provider/path_provider.dart';
import 'main.dart' show MorrowApp;
import 'desktop_frame.dart';
import 'window_effects.dart';
import 'plugins/workbench_native.dart';
import 'plugins/workbench_channel_supervised.dart';
import 'plugins/studio_storage.dart';
import 'dart:async';
import 'plugins/session_coordinator.dart';
import 'plugins/workbench_owner_management.dart';
import 'package:window_manager/window_manager.dart';

final _sessions = SessionCoordinator();
WorkbenchOwnerManager? _ownerManager;
int? _ownerRecoveryGeneration;
List<String> _sessionArguments = const [];
Future<WorkbenchOwnerPreview> _previewOwner() async {
  final manager = _ownerManager!;
  final generation = _sessions.generation;
  final profile = await manager.profile;
  if (_ownerRecoveryGeneration != null &&
      _ownerRecoveryGeneration != generation) {
    throw const WorkbenchOwnerManagementUnconfirmed('stale_owner_preview');
  }
  final preview = await manager.preview();
  if (!identical(manager, _ownerManager)) {
    throw const WorkbenchOwnerManagementUnconfirmed('stale_owner_preview');
  }
  if (preview.confirmedRecovery case final proof?) {
    _sessions.acceptResourceRecovery(
      proof,
      expectedGeneration: generation,
      expectedProfile: profile,
    );
  }
  return preview;
}

Future<WorkbenchOwnerRecovery> _recoverOwner(
  WorkbenchOwnerPreview preview,
) async {
  final manager = _ownerManager!;
  final generation = _sessions.generation;
  final profile = await manager.profile;
  _sessions.requireRecoverySession(generation);
  _ownerRecoveryGeneration = generation;
  final result = await manager.recover(preview);
  if (!identical(manager, _ownerManager)) {
    throw const WorkbenchOwnerManagementUnconfirmed('stale_owner_preview');
  }
  _sessions.acceptResourceRecovery(
    result,
    expectedGeneration: generation,
    expectedProfile: profile,
  );
  return result;
}

Future<void>? _desktopInitialization;
final _applicationClose = _ApplicationClose();
final _closingViewRevision = ValueNotifier(0);
bool _retireWorkbench = false;
RustWorkbench? _draftWorkbench;

void _renderApplication(Widget child) => runApp(
  ValueListenableBuilder<int>(
    valueListenable: _closingViewRevision,
    child: child,
    builder: (_, _, child) => ListenableBuilder(
      listenable: _sessions,
      builder: (_, _) {
        // Keep the recovery screen at the same position when the close
        // deadline expires. A new parent would discard the user's preview
        // and any open confirmation dialog for this same session.
        Widget surface = child!;
        if (!_applicationClose.requested &&
            (_sessions.phase == SessionPhase.closingUnconfirmed ||
                _sessions.phase == SessionPhase.recoveryRequired) &&
            _sessions.closeError != null) {
          surface = WorkbenchRecovery(
            failure: _sessions.closeError,
            session: _sessions,
            locale: child is WorkbenchRecovery ? child.locale : null,
            onRetry: () =>
                _sessions.run(() => _startSession(_sessionArguments)),
            onPreviewOwner: _ownerManager == null ? null : _previewOwner,
            onRecoverOwner: _ownerManager == null ? null : _recoverOwner,
          );
        }
        return ApplicationCloseSurface(
          closing: _applicationClose.requested,
          retired: _retireWorkbench,
          closingView: WorkbenchShutdown(
            session: _sessions,
            locale: WidgetsBinding.instance.platformDispatcher.locale,
            onBackground: _applicationClose.shutdown.continueInBackground,
            windowError: _applicationClose.shutdown.windowError,
          ),
          child: surface,
        );
      },
    ),
  ),
);

class _ApplicationClose with WindowListener {
  late final ApplicationShutdown shutdown = ApplicationShutdown(
    session: _sessions,
    hideOnRequest: true,
    prepareClose: () async {
      // Freeze interaction without disposing live editors mid-commit. Retire
      // their scopes only after admitted writes have completed.
      await pendingUiWrites.drain();
      final draftWorkbench = _draftWorkbench;
      final preparation = await draftWorkbench?.prepareEditorDraftClose();
      if (!identical(draftWorkbench, _draftWorkbench)) {
        throw StateError('Draft workbench changed during application close');
      }
      _retireWorkbench = true;
      _closingViewRevision.value++;
      await WidgetsBinding.instance.endOfFrame.timeout(
        const Duration(milliseconds: 100),
        onTimeout: () {},
      );
      if (preparation != null) {
        await draftWorkbench!.finishEditorDraftClose(preparation);
      }
    },
    showClosing: () => _closingViewRevision.value++,
    hideWindow: windowManager.hide,
    showWindow: () async {
      await windowManager.show();
      await windowManager.focus();
    },
    destroyWindow: windowManager.destroy,
  );

  bool get requested => shutdown.requested;
  void observe() => shutdown.observe();

  @override
  void onWindowClose() => shutdown.request();
}

Future<void> _initializeApplicationWindow() async {
  await initializeDesktopFrame();
  if (isWindowsDesktop) {
    await windowManager.setPreventClose(true);
    windowManager.addListener(_applicationClose);
    _sessions.addListener(_applicationClose.observe);
  }
}

// Passive QA observation only. No self-check, business request, timer-based
// readiness, file output or automatic exit. Default startup creates no observer.
_NormalStartReady1825? _normalStartReady1825;
class _NormalStartReady1825 {
  static const ready = 'C28_NORMAL_START_READY1825_V1';
  static const failed = 'C28_NORMAL_START_READY1825_FAILED';
  int? _generation, _targetFrame, _rasterFrame;
  bool _begun = false, _armed = false, _reserved = false, _failed = false;
  _NormalStartReady1825() {
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      fail();
      previous?.call(details);
    };
  }
  void begin(int generation) {
    if (_begun) { fail(); return; }
    _begun = true;
    _generation = generation;
  }
  bool get _current => !_failed && _begun &&
      _sessions.generation == _generation &&
      _sessions.phase == SessionPhase.active && !_applicationClose.requested;
  void arm() {
    if (!_current || _armed || _reserved) { fail(); return; }
    _armed = true;
    WidgetsBinding.instance.addTimingsCallback(_frames);
  }
  void firstFrame() {
    if (!_current || !_armed || _targetFrame != null) { fail(); return; }
    _targetFrame = WidgetsBinding.instance.platformDispatcher.frameData.frameNumber;
    _tryEmit();
  }
  void _frames(List<FrameTiming> frames) {
    if (!_current) { fail(); return; }
    for (final frame in frames) {
      if (frame.timestampInMicroseconds(FramePhase.rasterFinish) > 0 &&
          (_rasterFrame == null || frame.frameNumber > _rasterFrame!)) {
        _rasterFrame = frame.frameNumber;
      }
    }
    _tryEmit();
  }
  void _tryEmit() {
    if (!_current || !_armed || _reserved || _targetFrame == null ||
        _rasterFrame == null || _rasterFrame! < _targetFrame!) return;
    _reserved = true; // One emission attempt, including on output failure.
    WidgetsBinding.instance.removeTimingsCallback(_frames);
    _armed = false;
    unawaited(_emit());
  }
  Future<void> _emit() async {
    try {
      if (!_current) { fail(); return; }
      stdout.write('$ready\n');
      await stdout.flush();
    } catch (_) { fail(); }
  }
  void fail() {
    if (_failed) return;
    _failed = true;
    if (_armed) WidgetsBinding.instance.removeTimingsCallback(_frames);
    _armed = false;
    try {
      stderr.write('$failed\n');
      unawaited(stderr.flush().catchError((Object _) {}));
    } catch (_) {} // Never invent readiness or retry broken output.
  }
}

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows &&
      arguments.where((v) => v == '--qa-normal-start-ready1825').length == 1 &&
      !arguments.any((v) => v == '--self-check' || v.startsWith('--self-check=') ||
          v == '--startup-check' || v.startsWith('--startup-check=') ||
          v == '--canvas-check' || v.startsWith('--canvas-check='))) {
    _normalStartReady1825 = _NormalStartReady1825();
  }
  _desktopInitialization ??= _initializeApplicationWindow();
  await _sessions.run(() => _startSession(arguments));
}

Future<void> _startSession(List<String> arguments) async {
  final normalReady = _normalStartReady1825;
  normalReady?.begin(_sessions.generation);
  _sessionArguments = List.unmodifiable(arguments);
  _ownerManager = null;
  _ownerRecoveryGeneration = null;
  final startupCheck = arguments
      .where((v) => v.startsWith('--startup-check='))
      .firstOrNull
      ?.substring('--startup-check='.length);
  final startup = StartupProbe(startupCheck);
  WidgetsFlutterBinding.ensureInitialized();
  startup.attach();
  startup.mark('binding');
  final canvasCheck = arguments
      .where((v) => v.startsWith('--canvas-check='))
      .firstOrNull;
  if (canvasCheck != null) {
    await _desktopInitialization;
    await qualifyCanvas(canvasCheck.substring('--canvas-check='.length));
    return;
  }
  final managed =
      !arguments.any((v) => v.startsWith('--data-directory=')) ||
      arguments.contains('--managed-library');
  final requestedLocale = arguments
      .where((v) => v.startsWith('--locale='))
      .firstOrNull
      ?.substring('--locale='.length);
  final previewLocale = L10n.isSupportedCode(requestedLocale)
      ? Locale(requestedLocale!)
      : null;
  final startupLocale =
      previewLocale ?? WidgetsBinding.instance.platformDispatcher.locale;
  final startupMessages = L10n.forLocale(startupLocale);
  final workbenchReady = ValueNotifier(false);
  _renderApplication(
    WorkbenchStartup(ready: workbenchReady, locale: previewLocale),
  );
  Directory? recoveryDirectory;
  RustWorkbench? opened;
  final executable = File(Platform.resolvedExecutable).parent.path;
  try {
    final check = arguments
        .where((v) => v.startsWith('--self-check='))
        .firstOrNull;
    final errors = <String>[];
    if (check != null || startupCheck != null) {
      final original = FlutterError.onError;
      FlutterError.onError = (details) {
        errors.add(details.exceptionAsString());
        original?.call(details);
      };
    }
    final selected = arguments
        .where((v) => v.startsWith('--data-directory='))
        .firstOrNull;
    if (startupCheck != null && selected == null) {
      throw StateError(
        'Startup qualification requires an explicit data directory',
      );
    }
    final directory = Directory(
      selected == null
          ? '${(await getApplicationSupportDirectory()).path}/rust-workbench'
          : selected.substring('--data-directory='.length),
    );
    recoveryDirectory = directory;
    if (Platform.isWindows &&
        selected == null &&
        check == null &&
        startupCheck == null &&
        await hasLegacySupervisor(directory)) {
      // Recognize the legacy profile before creating a host or claiming an
      // owner. A different profile must be selected explicitly by the user.
      await _desktopInitialization;
      if (_applicationClose.requested) return;
      _renderApplication(
        WorkbenchRecovery(
          locale: previewLocale,
          onChooseLibrary: () async {
            final local = Platform.environment['LOCALAPPDATA'];
            final libraries = local == null
                ? null
                : Directory('$local/Morrow/preview-libraries');
            final path = await getDirectoryPath(
              initialDirectory: libraries != null && await libraries.exists()
                  ? libraries.path
                  : null,
              canCreateDirectories: true,
            );
            if (path == null || _applicationClose.requested) return null;
            final problem = await checkLibraryFolder(
              directory,
              Directory(path),
            );
            if (problem != null || _applicationClose.requested) return problem;
            await _sessions.run(
              () => _startSession([
                ...arguments,
                '--data-directory=$path',
                '--managed-library',
              ]),
            );
            return null;
          },
        ),
      );
      return;
    }
    if (Platform.isWindows) {
      _ownerManager = WorkbenchOwnerManager(
        supervisor: '$executable/morrow-workbench-supervisor.exe',
        host: '$executable/morrow-workbench-host.exe',
        package: '$executable/plugins/workbench.morrowplugin',
        directory: directory,
      );
    }
    if (_applicationClose.requested) return;
    if (await File('${directory.path}/MIGRATION_INCOMPLETE.txt').exists()) {
      throw StateError(startupMessages.recoveryMigrationIncomplete);
    }
    if (check != null &&
        (selected == null ||
            await File('${directory.path}/workbench.db').exists())) {
      throw StateError(
        'Qualification requires an explicit fresh data directory',
      );
    }
    // Both branches must finish before failure cleanup, so an open host never
    // escapes if desktop initialization fails. Neither branch needs the other.
    await Future.wait<void>([
      _desktopInitialization!.then((_) => startup.mark('desktop')),
      RustWorkbench.open(
        executable: '$executable/morrow-workbench-host.exe',
        supervisorExecutable: '$executable/morrow-workbench-supervisor.exe',
        package: '$executable/plugins/workbench.morrowplugin',
        directory: directory,
        managed: managed,
        onStarted: (backend) {
          opened = backend;
          _sessions.attach(
            process: backend.process,
            library: directory.absolute.path,
            exited: backend.channel.exitCode,
            close: backend.close,
            transportExited: backend.process.exitCode,
          );
          if (backend.channel case final SupervisedWorkbenchChannel channel) {
            final observedGeneration = _sessions.generation;
            void observe() {
              if (_sessions.generation == observedGeneration &&
                  identical(_sessions.owner, backend.process)) {
                _sessions.observeSupervision(channel.supervision.value);
              }
            }

            channel.supervision.addListener(observe);
            observe();
          }
        },
      ).then((backend) {
        opened = backend;
        startup.mark('host');
      }),
    ]);
    final backend = opened!;
    if (_applicationClose.requested) {
      _applicationClose.observe();
      return;
    }
    if (check != null) await seedQualification(backend, directory);
    if (_applicationClose.requested) {
      _applicationClose.observe();
      return;
    }
    final storage = await RustStudioStorage.open(backend);
    if (_applicationClose.requested) {
      _applicationClose.observe();
      return;
    }
    // Editors can first acquire draft owners when the workspace is presented.
    _draftWorkbench = backend;
    _sessions.active();
    // Reached only after desktop/close listener + original host RPC + storage.
    normalReady?.arm();
    startup.mark('storage');
    final boundary = GlobalKey();
    startup.mark('runApp');
    _renderApplication(
      WorkbenchStartup(
        ready: workbenchReady,
        locale: previewLocale,
        onRevealed: startup.revealed,
        child: RepaintBoundary(
          key: boundary,
          child: MorrowApp(
            libraryDirectory: directory.path,
            storage: storage,
            onFirstFrame: () {
              startup.workbenchPainted();
              workbenchReady.value = true;
              normalReady?.firstFrame();
            },
            initialLocale: previewLocale,
            workbench: backend,
            nativeBackground: DesktopBackground(),
            initialWarning:
                backend.maintenanceWarning ??
                (backend.writable ? null : '工作台插件不可用，已有内容仍可查看和导出。'),
          ),
        ),
      ),
    );
    if (startupCheck != null) {
      await startup.finish();
      if (errors.isNotEmpty) {
        throw StateError('Startup rendering failed: ${errors.join('\n')}');
      }
      await backend.close();
      exit(0);
    }
    if (check != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        finishQualification(
          boundary,
          backend,
          storage,
          check.substring('--self-check='.length),
          errors,
        );
      });
    }
  } catch (error, stack) {
    normalReady?.fail();
    // Render recovery immediately. Waiting for a worker is owned and observed
    // outside the ordinary RPC lane, and does not authorize another writer.
    unawaited(_sessions.close().catchError((Object _) {}));
    if (_applicationClose.requested) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          context: ErrorDescription('while closing the workspace'),
        ),
      );
      _applicationClose.observe();
      return;
    }
    final check = arguments
        .where((v) => v.startsWith('--self-check='))
        .firstOrNull;
    if (check != null) {
      await File(
        '${check.substring('--self-check='.length)}.md',
      ).writeAsString('Startup failed: $error\n$stack');
      exit(1);
    }
    if (startupCheck != null) {
      await startup.fail(error);
      exit(1);
    }
    final targetDirectory = recoveryDirectory;
    _renderApplication(
      WorkbenchRecovery(
        session: _sessions,
        failure: error,
        onPreviewOwner: _ownerManager == null ? null : _previewOwner,
        onRecoverOwner: _ownerManager == null ? null : _recoverOwner,
        locale: previewLocale,
        onRetry: () => _sessions.run(() => _startSession(arguments)),
        onRestoreSnapshot: !managed || targetDirectory == null
            ? null
            : () async {
                if (!_sessions.mayRecover) {
                  throw StateError('Previous library owner has not exited');
                }
                final selected = await openFile(
                  acceptedTypeGroups: [
                    XTypeGroup(
                      label: startupMessages.recoveryBackupFile,
                      extensions: ['morrowbackup'],
                    ),
                  ],
                );
                if (selected == null) return;
                final parent = Directory('${targetDirectory.path}/recovered');
                await parent.create(recursive: true);
                final destination = Directory(
                  '${parent.path}/library-${DateTime.now().microsecondsSinceEpoch}',
                );
                await RustWorkbench.restoreSnapshot(
                  executable: '$executable/morrow-workbench-host.exe',
                  archive: selected.path,
                  destination: destination,
                );
                try {
                  await RustWorkbench.activateLibrary(
                    executable: '$executable/morrow-workbench-host.exe',
                    root: targetDirectory,
                    selected: destination,
                  );
                } catch (_) {
                  throw RecoverySwitchUnconfirmed(destination.path);
                }
                await _sessions.run(() => _startSession(arguments));
              },
        onRestore: targetDirectory == null
            ? null
            : () async {
                if (!_sessions.mayRecover) {
                  throw StateError('Previous library owner has not exited');
                }
                final selected = await openFile(
                  acceptedTypeGroups: [
                    XTypeGroup(
                      label: startupMessages.recoveryKeyFile,
                      extensions: ['audit-key', 'backup'],
                    ),
                    XTypeGroup(label: startupMessages.recoveryAllFiles),
                  ],
                );
                if (selected == null) return;
                await RustWorkbench.restoreKey(
                  executable: '$executable/morrow-workbench-host.exe',
                  directory: targetDirectory,
                  selected: selected.path,
                  managed: managed,
                );
                await _sessions.run(() => _startSession(arguments));
              },
      ),
    );
  }
}
