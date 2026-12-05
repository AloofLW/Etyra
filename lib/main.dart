import 'package:flutter/cupertino.dart';

import 'app/etyra_app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const EtyraApp(autoImportBundledSeed: true));
}
