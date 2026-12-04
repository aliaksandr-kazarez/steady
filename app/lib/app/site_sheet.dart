import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:steady_features/steady_features.dart';
import 'package:steady_ui/steady_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'content.dart';
import 'links.dart';

/// Shows one of the app's own site pages (privacy policy, questions and
/// answers). Tests pass a recorder.
typedef PageOpener = Future<void> Function(BuildContext context, Uri url);

/// The real [PageOpener]: the page in a sheet over the app, with no browser
/// bar; swiping down closes it. Links to other pages of the site stay in
/// the sheet ([siteLink]); every other link (another site, an email
/// address) goes to the phone's own app for it through [outside].
PageOpener sitePageOpener(UrlOpener outside) =>
    (context, url) => showCupertinoSheet<void>(
      context: context,
      scrollableBuilder: (context, controller) =>
          _SiteSheet(url: url, outside: outside),
    );

class _SiteSheet extends StatefulWidget {
  const _SiteSheet({required this.url, required this.outside});

  final Uri url;
  final UrlOpener outside;

  @override
  State<_SiteSheet> createState() => _SiteSheetState();
}

class _SiteSheetState extends State<_SiteSheet> {
  late final WebViewController _web;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.disabled)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final link = Uri.tryParse(request.url);
            if (link == null) return NavigationDecision.prevent;
            switch (siteLink(link, SteadyLinks.site)) {
              case SiteLink.stay:
                return NavigationDecision.navigate;
              case SiteLink.outside:
                unawaited(widget.outside(link));
                return NavigationDecision.prevent;
              case SiteLink.ignore:
                return NavigationDecision.prevent;
            }
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            // Only the page itself failing matters, not an image on it.
            if (error.isForMainFrame == false || !mounted) return;
            setState(() {
              _loading = false;
              _failed = true;
            });
          },
        ),
      )
      ..loadRequest(widget.url);
  }

  void _reload() {
    setState(() {
      _failed = false;
      _loading = true;
    });
    unawaited(_web.reload());
  }

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final c = t.colors;
    return ColoredBox(
      color: c.background,
      child: Column(
        children: [
          // The web page takes every drag inside it, so the sheet is
          // pulled down from this bar, or closed with Done.
          SizedBox(
            height: 52,
            child: Stack(
              children: [
                Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Container(
                      key: const Key('site.grabber'),
                      width: 36,
                      height: 5,
                      decoration: BoxDecoration(
                        color: c.labelTertiary,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: EdgeInsets.only(right: t.space.l),
                    child: PlainButton(
                      key: const Key('site.done'),
                      label: SitePageCopy.done,
                      emphasized: true,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                WebViewWidget(controller: _web),
                if (_loading) const Center(child: CupertinoActivityIndicator()),
                if (_failed)
                  ColoredBox(
                    color: c.background,
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.all(t.space.xl),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              SitePageCopy.failed,
                              textAlign: TextAlign.center,
                              style: t.type.body.copyWith(
                                color: c.labelSecondary,
                              ),
                            ),
                            SizedBox(height: t.space.m),
                            PlainButton(
                              label: SitePageCopy.retry,
                              onPressed: _reload,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
