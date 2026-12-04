import 'dart:typed_data';

import 'package:flutter_email_sender/flutter_email_sender.dart';
import 'package:share_plus/share_plus.dart';
import 'package:steady_features/steady_features.dart';

/// The phone's own email composer (flutter_email_sender): Apple's Mail
/// sheet on iPhone, a mail app chosen by the person on Android. When none
/// can take an attachment (no account in Apple Mail), the person shares
/// the report through the share sheet (share_plus) instead.
///
/// Nothing is sent from here: the email leaves only when the person
/// presses Send in their mail app.
final class SystemSupportMailer implements SupportMailer {
  const SystemSupportMailer();

  @override
  Future<MailOutcome> compose(SupportEmail email) async {
    try {
      final can = await FlutterEmailSender.getCapabilities();
      if (!can.canSend ||
          (email.attachment != null && !can.supportsAttachments)) {
        return MailOutcome.unavailable;
      }
      final result = await FlutterEmailSender.send(
        Email(
          recipients: [email.to],
          subject: email.subject,
          body: email.body,
          attachments: [
            if (email.attachment case final bytes?)
              EmailAttachment.data(
                Uint8List.fromList(bytes),
                fileName: email.attachmentName ?? 'steady-report.zip',
                mimeType: 'application/zip',
              ),
          ],
        ),
      );
      return switch (result) {
        EmailSendResult.sent => MailOutcome.sent,
        EmailSendResult.saved => MailOutcome.saved,
        EmailSendResult.cancelled => MailOutcome.cancelled,
        EmailSendResult.unknown => MailOutcome.opened,
      };
    } on FlutterEmailSenderNotAvailableException {
      return MailOutcome.unavailable;
    } on FlutterEmailSenderUnsupportedFeatureException {
      return MailOutcome.unavailable;
    }
  }

  @override
  Future<void> share(SupportEmail email) async {
    final bytes = email.attachment;
    final name = email.attachmentName ?? 'steady-report.zip';
    await SharePlus.instance.share(
      ShareParams(
        text: email.body,
        subject: email.subject,
        title: email.subject,
        files: bytes == null
            ? null
            : [
                XFile.fromData(
                  Uint8List.fromList(bytes),
                  mimeType: 'application/zip',
                  name: name,
                ),
              ],
        fileNameOverrides: bytes == null ? null : [name],
      ),
    );
  }
}
