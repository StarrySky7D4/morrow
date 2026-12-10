import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'attachments/attachment.dart';
import 'main.dart' show Idea;
import 'plugins/workbench_backend.dart';
import 'plugins/workbench_channel_android.dart';
import 'plugins/workbench_native.dart';
import 'storage.dart';

typedef _LegacyFile = ({IdeaAttachment attachment, File file, String digest});

class AndroidLegacyCardImport {
  AndroidLegacyCardImport(this.host, this.channel);

  final RustWorkbench host;
  final AndroidWorkbenchChannel channel;

  Future<int> copyStoredCards() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.reload();
    final source = LocalStorage(preferences).read();
    return source == null ? 0 : copySnapshot(source);
  }

  Future<int> copySnapshot(Map<String, dynamic> source) async {
    if (!host.writable) throw StateError('Android workbench is read only');
    if (source['version'] != 1) {
      throw const FormatException('Unsupported legacy card library version.');
    }
    final support = await getApplicationSupportDirectory();
    final textures = Directory(
      '${support.path}${Platform.pathSeparator}textures',
    );
    final pending =
        <({Idea idea, List<_LegacyFile> files, String operation})>[];
    final ids = <String>{};
    final rows = source['ideas'] as List<dynamic>;
    for (final row in rows) {
      final idea = Idea.fromJson(row as Map<String, dynamic>);
      if (!ids.add(idea.id)) {
        throw const FormatException('The old library has duplicate card IDs.');
      }
      final files = <_LegacyFile>[];
      final digests = <String>{};
      for (final attachment in idea.attachments) {
        final file = await _legacyFile(textures, attachment);
        if (!digests.add(file.digest)) {
          throw FormatException(
            'Card "${idea.title}" has identical attachments.',
          );
        }
        files.add(file);
      }
      final fingerprint = sha256.convert(
        utf8.encode(
          jsonEncode([
            idea.toJson(),
            files.map((file) => file.digest).toList(),
          ]),
        ),
      );
      final operation = 'android-legacy-v1-$fingerprint';
      switch (await channel.inspectLegacyCard(idea.id, operation)) {
        case 'imported':
          break;
        case 'missing':
          pending.add((idea: idea, files: files, operation: operation));
        case 'conflict':
          throw FormatException(
            'Card "${idea.title}" already has a different copy.',
          );
      }
    }

    for (final entry in pending) {
      final staged = <IdeaAttachment>[];
      try {
        var description = entry.idea.description;
        for (final original in entry.files) {
          final selected = await channel.copyLegacyAttachment(
            original.file.path,
            original.attachment,
          );
          staged.add(selected);
          if (await _digest(File(selected.source.location), selected.size) !=
              original.digest) {
            throw FormatException(
              'File "${selected.source.name}" changed during import.',
            );
          }
          final location = original.attachment.source.location;
          for (final alias in {location, Uri.encodeComponent(location)}) {
            description = description.replaceAll(
              RegExp('attachment:${RegExp.escape(alias)}(?=[\\s)>]|\u0024)'),
              'attachment:${Uri.encodeComponent(selected.source.location)}',
            );
          }
        }
        final original = entry.idea;
        final draft = Idea(
          original.title,
          description,
          original.category,
          original.icon,
          original.color,
          id: original.id,
          stage: original.stage,
          favorite: original.favorite,
          hypothesis: original.hypothesis,
          conclusion: original.conclusion,
          todos: original.todos,
          completed: original.completed,
          attachments: staged,
        );
        await host.apply(
          PluginAction.create,
          draft,
          operation: entry.operation,
        );
      } finally {
        for (final attachment in staged) {
          await channel.releaseSelectedAttachment(attachment);
        }
      }
    }
    return pending.length;
  }

  Future<_LegacyFile> _legacyFile(
    Directory textures,
    IdeaAttachment attachment,
  ) async {
    final source = attachment.source;
    final selected = File(source.location);
    if (!source.local ||
        source.name.trim().isEmpty ||
        attachment.pluginId != null ||
        attachment.size < 0 ||
        attachment.size > IdeaAttachment.maxSize ||
        !selected.isAbsolute) {
      throw FormatException('File "${source.name}" cannot be imported.');
    }
    try {
      final parent = await textures.parent.resolveSymbolicLinks();
      final root = await textures.resolveSymbolicLinks();
      final file = File(await selected.resolveSymbolicLinks());
      if (root != '$parent${Platform.pathSeparator}textures' ||
          file.parent.path != root ||
          await FileSystemEntity.type(file.path, followLinks: false) !=
              FileSystemEntityType.file) {
        throw const FormatException(
          'Legacy file is outside the textures directory.',
        );
      }
      final hash = await _digest(file, attachment.size);
      return (attachment: attachment, file: file, digest: hash);
    } on FileSystemException {
      throw FormatException(
        'File "${source.name}" is missing or inaccessible.',
      );
    }
  }

  Future<String> _digest(File file, int expectedSize) async {
    if (await file.length() != expectedSize) {
      throw const FormatException(
        'A legacy attachment has an unexpected size.',
      );
    }
    var length = 0;
    final digest = await sha256
        .bind(
          file.openRead(0, expectedSize + 1).map((part) {
            length += part.length;
            return part;
          }),
        )
        .first;
    if (length != expectedSize) {
      throw const FormatException('A legacy attachment changed during import.');
    }
    return digest.toString();
  }
}
