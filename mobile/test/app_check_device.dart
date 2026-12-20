import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:rally_mobile/main.dart' as rally;

// Debug bootstrap for registering this installation. No video or chat requests.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  rally.main();
  if (!kDebugMode) return;
  try {
    final app = await Firebase.initializeApp();
    if (app.options.projectId != 'rally-87ef4') {
      debugPrint('RALLY_CHECK wrong project');
      return;
    }
    await FirebaseAppCheck.instance.activate(
      providerAndroid: const AndroidDebugProvider(),
    );
    debugPrint('RALLY_CHECK initialized');
    final token = await FirebaseAppCheck.instance.getToken(true);
    debugPrint('RALLY_CHECK verified: ${token?.isNotEmpty == true}');
  } on FirebaseException catch (e) {
    debugPrint('RALLY_CHECK ${e.plugin} ${e.code}');
  } catch (e) {
    debugPrint('RALLY_CHECK ${e.runtimeType}');
  }
}
