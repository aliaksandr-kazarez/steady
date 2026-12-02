// Entry point of the Steady app.
import 'package:flutter/widgets.dart';

import 'app/app.dart';
import 'app/dependencies.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(SteadyApp(dependencies: await AppDependencies.fromEnvironment()));
}
