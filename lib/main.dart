import 'package:flutter/material.dart';

import 'app.dart';
import 'core/app_state.dart';
import 'core/store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await Store.open();
  runApp(YoviaApp(state: AppState(store)));
}
