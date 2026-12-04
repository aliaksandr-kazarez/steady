import 'package:steady_features/steady_features.dart';
import 'package:test/test.dart';

void main() {
  final home = Uri.parse('https://steady-hq.github.io/steady/');

  SiteLink go(String url) => siteLink(Uri.parse(url), home);

  test('pages of the site stay in the sheet', () {
    expect(go('https://steady-hq.github.io/steady/privacy/'), SiteLink.stay);
    expect(
      go('https://steady-hq.github.io/steady/support/#faq'),
      SiteLink.stay,
    );
    expect(go('https://steady-hq.github.io/steady'), SiteLink.stay);
    expect(go('https://steady-hq.github.io/steady/style.css'), SiteLink.stay);
  });

  test('anything else leaves for the phone', () {
    for (final url in [
      'https://github.com/steady-hq/steady/issues/new',
      'https://steady-hq.github.io/other/',
      'https://steady-hq.github.io/steadyx/',
      'http://steady-hq.github.io/steady/privacy/',
      'https://steady-hq.github.io.evil.example/steady/',
      'https://user'
          '@steady-hq.github.io/steady/',
      'https://steady-hq.github.io:8443/steady/',
      'mailto:support@nandefined.org',
      'tel:123',
    ]) {
      expect(go(url), SiteLink.outside, reason: url);
    }
  });

  test('links no app should open are dropped', () {
    for (final url in [
      'javascript:alert(1)',
      'data:text/html,hi',
      'file:///etc/hosts',
    ]) {
      expect(go(url), SiteLink.ignore, reason: url);
    }
  });

  test('the sheet copy holds no forbidden word', () {
    for (final text in [
      SitePageCopy.close,
      SitePageCopy.failed,
      SitePageCopy.retry,
    ]) {
      expect(findForbiddenWording(text), isEmpty, reason: text);
    }
  });
}
