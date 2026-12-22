// Getting a file out of the app: the share sheet on Android (as ShareLink / fileExporter on iOS),
// a Save dialog on Windows.
import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Phones share files; desktops save them.
bool get sharesFiles => Platform.isAndroid || Platform.isIOS;

/// Shares or saves [text] as a file called [name]. Returns false if the user cancelled a save.
Future<bool> exportTextFile(String name, String text, {required String mimeType, required String extension}) =>
    exportBytes(name, utf8.encode(text), mimeType: mimeType, extension: extension);
Future<bool> exportBytes(String name, Uint8List bytes, {required String mimeType, required String extension}) async {
  if (sharesFiles) {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}$name');
    await file.writeAsBytes(bytes);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: mimeType)]));
    return true;
  }
  final loc = await getSaveLocation(
    suggestedName: name,
    acceptedTypeGroups: [
      XTypeGroup(label: extension.toUpperCase(), extensions: [extension]),
    ],
  );
  if (loc == null) return false;
  await XFile.fromData(bytes, mimeType: mimeType).saveTo(loc.path);
  return true;
}
