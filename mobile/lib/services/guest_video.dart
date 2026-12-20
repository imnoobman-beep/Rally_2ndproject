import 'dart:io';

File _copy(String boxPath, int id) =>
    File('${File(boxPath).parent.path}/guest_replays/$id.mp4');

Future<void> saveVideo(String boxPath, int id, String path) async {
  final source = path.startsWith('file:')
      ? File.fromUri(Uri.parse(path))
      : File(path);
  final target = _copy(boxPath, id);
  await target.parent.create(recursive: true);
  final temp = File('${target.path}.part');
  try {
    await source.copy(temp.path);
    if (await temp.length() == 0) {
      throw const FileSystemException('Empty video');
    }
    await temp.rename(target.path);
  } finally {
    if (await temp.exists()) await temp.delete();
  }
}

Future<String?> findVideo(String boxPath, int id) async {
  final file = _copy(boxPath, id);
  return await file.exists() ? file.path : null;
}

Future<void> deleteVideo(String boxPath, int id) async {
  final file = _copy(boxPath, id);
  if (await file.exists()) await file.delete();
}
