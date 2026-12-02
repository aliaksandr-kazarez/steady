import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:steady_ui/gallery.dart';
import 'package:steady_ui/steady_ui.dart';

/// Gallery of every steady_ui component. Run with
/// `flutter run -d <device>` from this folder (add platforms first with
/// `flutter create --platforms=ios,android,macos .`).
void main() => runApp(const GalleryApp());

class GalleryApp extends StatefulWidget {
  const GalleryApp({super.key});

  @override
  State<GalleryApp> createState() => _GalleryAppState();
}

class _GalleryAppState extends State<GalleryApp> {
  bool _dark = true;

  @override
  Widget build(BuildContext context) {
    final theme = _dark ? SteadyThemeData.dark() : SteadyThemeData.light();
    return CupertinoApp(
      title: 'steady_ui gallery',
      debugShowCheckedModeBanner: false,
      theme: theme.cupertino,
      home: SteadyTheme(
        data: theme,
        child: Builder(
          builder: (context) => ColoredBox(
            color: theme.colors.background,
            child: SafeArea(
              bottom: false,
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  NavHeader(
                    title: 'Gallery',
                    actions: [
                      PlainButton(
                        label: _dark ? 'Light' : 'Dark',
                        onPressed: () => setState(() => _dark = !_dark),
                      ),
                    ],
                  ),
                  for (final e in steadyCatalog) ...[
                    SectionHeader(e.name.replaceAll('_', ' ')),
                    Builder(builder: e.builder),
                  ],
                  const SizedBox(height: 48),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
