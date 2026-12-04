/// Where a link tapped inside an in-app site page goes.
enum SiteLink {
  /// Another page of the app's own site: it opens in the same sheet.
  stay,

  /// Anything else (another site, email, a phone number): handed to the
  /// phone's own app for it, such as Safari or Mail, never shown in the
  /// sheet.
  outside,

  /// A link no app should open (javascript:, data:, a file): dropped.
  ignore,
}

/// Words of the in-app page sheet.
abstract final class SitePageCopy {
  static const close = 'Close';
  static const failed =
      'This page could not load. Check your connection, then reload.';
  static const retry = 'Reload';
}

/// The app's own site pages (privacy policy, questions and answers) live
/// under [home]. Only https pages on the same host and under the same path
/// stay in the in-app sheet; everything else goes to the phone's browser
/// or app.
SiteLink siteLink(Uri link, Uri home) {
  if (link.scheme == 'about' && link.path == 'blank') return SiteLink.stay;
  if (!const {'https', 'http', 'mailto', 'tel'}.contains(link.scheme)) {
    return SiteLink.ignore;
  }
  if (link.scheme != 'https' || link.host != home.host) return SiteLink.outside;
  if (link.hasPort && link.port != 443) return SiteLink.outside;
  if (link.userInfo.isNotEmpty) return SiteLink.outside;
  final root = home.path.endsWith('/') ? home.path : '${home.path}/';
  final path = link.path.endsWith('/') ? link.path : '${link.path}/';
  return path.startsWith(root) ? SiteLink.stay : SiteLink.outside;
}
