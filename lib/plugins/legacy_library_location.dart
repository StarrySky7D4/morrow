import 'dart:io';

enum LibraryFolderProblem { original, legacy, incomplete, unrelated }

Future<bool> hasLegacySupervisor(Directory root) async =>
    await FileSystemEntity.type(
      '${root.path}/.morrow-supervision-v1',
      followLinks: false,
    ) !=
    FileSystemEntityType.notFound;

/// This check only selects a folder. The regular managed host still verifies
/// its ownership, audit identity and database before opening it.
Future<LibraryFolderProblem?> checkLibraryFolder(
  Directory original,
  Directory chosen,
) async {
  Future<String> canonical(Directory folder) async {
    final path = (await folder.resolveSymbolicLinks()).replaceAll('\\', '/');
    return Platform.isWindows ? path.toLowerCase() : path;
  }

  final source = await canonical(original);
  final target = await canonical(chosen);
  bool contains(String parent, String child) =>
      child == parent ||
      child.startsWith(parent.endsWith('/') ? parent : '$parent/');
  if (contains(source, target) || contains(target, source)) {
    return LibraryFolderProblem.original;
  }
  if (await hasLegacySupervisor(chosen)) return LibraryFolderProblem.legacy;
  if (await File('${chosen.path}/MIGRATION_INCOMPLETE.txt').exists()) {
    return LibraryFolderProblem.incomplete;
  }
  if (await chosen.list(followLinks: false).isEmpty) return null;
  final database = File('${chosen.path}/workbench.db');
  if (await database.exists() &&
      await File('${database.path}.audit-key').exists()) {
    return null;
  }
  final selection = File('${chosen.path}/active-library.pb.lz4');
  if (await selection.exists() &&
      await File('${chosen.path}/.morrow-supervision-v2').exists()) {
    return null;
  }
  return LibraryFolderProblem.unrelated;
}
