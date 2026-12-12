// Windows editor qualification only. Never derive a successful business ACK
// from resource reclamation. The business assertions stay in the callers.
import 'dart:convert';
import 'dart:io';

import 'package:morrow_studio/plugins/workbench_channel_supervised.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

final _supervisor = Platform.environment['MORROW_DRAFT_REVIEW_SUPERVISOR'];

void _record(
  SupervisedWorkbenchChannel channel, {
  int? processExit,
  int? channelExit,
}) {
  final root = Platform.environment['MORROW_DRAFT_REVIEW_ROOT']!;
  final phase = Platform.environment['MORROW_DRAFT_REVIEW_PHASE']!;
  final state = channel.supervision.value;
  final closing = processExit != null;
  if (state == null ||
      state.record['supervisor_pid'] != channel.process.pid ||
      (closing
          ? !state.released || processExit != 0 || channelExit != 0
          : state.phase != 'Running')) {
    throw StateError('Missing original supervised editor state for $phase');
  }
  final event = {
    'event': closing ? 'released' : 'opened',
    'pid': pid,
    'phase': phase,
    'record': state.record,
    if (closing) 'process_exit': processExit,
    if (closing) 'channel_exit': channelExit,
  };
  File('$root/supervision-$phase.jsonl').writeAsStringSync(
    '${jsonEncode(event)}\n',
    mode: FileMode.append,
    flush: true,
  );
}

Future<RustWorkbench> openEditorWorkbench({
  required String executable,
  required String package,
  required Directory directory,
}) async {
  final supervisor = _supervisor;
  if (supervisor != null) {
    final phase = Platform.environment['MORROW_DRAFT_REVIEW_PHASE'];
    final root = Platform.environment['MORROW_DRAFT_REVIEW_ROOT'];
    if (!Platform.isWindows ||
        !File(supervisor).isAbsolute ||
        root == null ||
        !Directory(root).isAbsolute ||
        phase == null ||
        !RegExp(r'^[a-z0-9-]+$').hasMatch(phase)) {
      throw StateError('Invalid supervised editor fixture');
    }
  }
  final workbench = await RustWorkbench.open(
    executable: executable,
    package: package,
    directory: directory,
    // Match the Windows workbench default, on this synthetic profile only.
    managed: supervisor != null,
    supervisorExecutable: supervisor,
  );
  if (supervisor != null) {
    _record(workbench.channel as SupervisedWorkbenchChannel);
  }
  return workbench;
}

Future<void> closeEditorWorkbench(RustWorkbench workbench) async {
  // close waits for both pipe EOFs and the original process. A rejected
  // early close in the fault scenarios calls the backend directly instead.
  await workbench.close();
  await _released(workbench);
}

// Fault injection after both product close paths have been refused. A
// transport release is not confirmation of the outstanding business save.
Future<String> disconnectEditorTransport(RustWorkbench workbench) async {
  await workbench.channel.closeInput();
  if (await workbench.channel.exitCode != 0) {
    throw StateError('Original editor transport did not exit cleanly');
  }
  await _released(workbench);
  return workbench.channel is SupervisedWorkbenchChannel
      ? 'withheld_first_create_reply_then_ordered_supervisor_close'
      : 'withheld_first_create_reply_then_transport_eof';
}

Future<void> _released(RustWorkbench workbench) async {
  if (_supervisor != null) {
    final channel = workbench.channel as SupervisedWorkbenchChannel;
    _record(
      channel,
      processExit: await channel.process.exitCode,
      channelExit: await channel.exitCode,
    );
  }
}
