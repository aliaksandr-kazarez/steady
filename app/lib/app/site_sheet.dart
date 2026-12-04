import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:steady_features/steady_features.dart';
import 'package:steady_ui/steady_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'content.dart';
import 'links.dart';

/// Shows one of the app's own site pages (privacy policy, questions and
/// answers). Tests pass a recorder.
typedef PageOpener = Future<void> Function(BuildContext context, Uri url);

/// The real [PageOpener]: the page in a sheet over the app, with no browser
/// bar and nothing around it but a grabber; pulling the grabber down closes
/// it. The site's own colors are the app's, light or dark with the phone. Links to other pages of the site stay in
/// the sheet ([siteLink]); every other link (another site, an email
/// address) goes to the phone's own app for it through [outside].
PageOpener sitePageOpener(UrlOpener outside) =>
    (context, url) => showCupertinoSheet<void>(
      context: context,
      hasPlatformViews: true,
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
    unawaited(_web.setBackgroundColor(c.background));
    return ColoredBox(
      color: c.background,
      child: Stack(
        children: [
          Positioned.fill(
            child: WebViewWidget(
              controller: _web,
              // The page takes every touch on it, so it scrolls; the sheet
              // would otherwise read each vertical drag as a pull down.
              gestureRecognizers: {
                Factory<OneSequenceGestureRecognizer>(
                  EagerGestureRecognizer.new,
                ),
              },
            ),
          ),
          if (_loading) const Center(child: CupertinoActivityIndicator()),
          if (_failed)
            Positioned.fill(
              child: ColoredBox(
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
                          style: t.type.body.copyWith(color: c.labelSecondary),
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
            ),
          // The grabber, over the page's own top margin: the sheet is
          // pulled down from here (the page keeps every other drag).
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 28,
            child: Semantics(
              button: true,
              label: SitePageCopy.close,
              child: GestureDetector(
                key: const Key('site.grabber'),
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).maybePop(),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Container(
                      width: 36,
                      height: 5,
                      decoration: BoxDecoration(
                        color: c.labelTertiary,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
