import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../network/api_client.dart';
import '../widgets/common_widgets.dart';

Future<void> downloadAndOpenFile({
  required BuildContext context,
  required ApiClient api,
  required String path,
  Map<String, dynamic>? query,
  bool shareInstead = false,
}) async {
  try {
    showAppSnack(context, 'Preparing file...');
    final fileData = await api.downloadBytes(path, query: query);
    if (kIsWeb) {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              fileData.bytes,
              name: fileData.filename,
              mimeType: fileData.contentType,
            ),
          ],
          text: fileData.filename,
        ),
      );
      return;
    }

    final dir = await getTemporaryDirectory();
    final target = File('${dir.path}${Platform.pathSeparator}${fileData.filename}');
    await target.writeAsBytes(fileData.bytes, flush: true);

    if (shareInstead) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(target.path, mimeType: fileData.contentType)],
          subject: fileData.filename,
        ),
      );
    } else {
      await OpenFilex.open(target.path);
    }
  } catch (e) {
    if (context.mounted) showAppSnack(context, e.toString(), isError: true);
  }
}
