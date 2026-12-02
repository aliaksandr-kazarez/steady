import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';
import 'package:steady_features/steady_features.dart';

/// Shares a file through the platform share sheet (share_plus).
final class SystemReportSharer implements ReportSharer {
  const SystemReportSharer();

  @override
  Future<void> share(
    List<int> bytes, {
    required String fileName,
    required String subject,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            Uint8List.fromList(bytes),
            mimeType: 'application/pdf',
            name: fileName,
          ),
        ],
        fileNameOverrides: [fileName],
        subject: subject,
        title: subject,
      ),
    );
  }
}
