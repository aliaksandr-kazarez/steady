/// Public pages about the app, served by GitHub Pages from `site/` (see
/// `.github/workflows/pages.yml`). The App Store listing links the same
/// pages.
abstract final class SteadyLinks {
  /// The site's root: its pages open in the app's sheet (site_sheet.dart).
  static final site = Uri.parse('https://steady-hq.github.io/steady/');
  static final privacy = Uri.parse(
    'https://steady-hq.github.io/steady/privacy/',
  );
  static final support = Uri.parse(
    'https://steady-hq.github.io/steady/support/',
  );
  static final source = Uri.parse('https://github.com/steady-hq/steady');
}
