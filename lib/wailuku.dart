/// A minimalist Dart backend framework inspired by Express.js.
///
/// Example:
/// ```dart
/// import 'package:wailuku/wailuku.dart';
///
/// void main() async {
///   final app = WailukuServer();
///   app.get('/', (req, res) => res.send('Hello World!'));
///   await app.listen('localhost', 3000);
/// }
/// ```
library wailuku;

export 'src/core/server.dart';
export 'src/core/router.dart' show Router, RoutePattern, Middleware, Handler;
export 'src/http/request.dart';
export 'src/http/response.dart';
export 'src/utils/response_utils.dart';
export 'src/utils/file_utils.dart';
export 'src/utils/hot_reload.dart';
