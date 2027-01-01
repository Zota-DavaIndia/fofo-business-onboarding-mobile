import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // No automatic retries: a failed load shows its error at once with a way to try again, and `LiveRefresh`
  // reloads everything when the network is back.
  runApp(ProviderScope(retry: (_, _) => null, child: const FieldApp()));
}
