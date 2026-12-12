import 'package:wailuku/wailuku.dart';

void main() async {
  final server = WailukuServer();

  server.get('/', (Request req, Response res) {
    res.send('Hello from GET!');
  });

  server.post('/', (Request req, Response res) {
    final name = req.body?['name'];
    final age = req.body?['age'];

    if (name != null && age != null) {
      res.json({
        'message': 'Data received successfully',
        'data': {'name': name, 'age': age},
      });
    } else {
      res.status(400).send('Missing name or age in the request body');
    }
  });

  server.get('/users', (Request req, Response res) {
    res.json({
      'page': req.getQuery('page'),
      'limit': req.getQuery('limit'),
      'users': <Map<String, dynamic>>[],
    });
  });

  server.put('/users/:id/comment/:commentId', (Request req, Response res) {
    final name = req.body?['name'];
    final age = req.body?['age'];

    if (name != null && age != null) {
      res.json({
        'message': 'User updated successfully',
        'userId': req.getParam('id'),
        'commentId': req.getParam('commentId'),
        'data': {'name': name, 'age': age},
      });
    } else {
      res.status(400).send('Missing name or age in the request body');
    }
  });

  server.delete('/users/:id', (Request req, Response res) {
    res.json({
      'message': 'User deleted successfully',
      'userId': req.getParam('id'),
    });
  });

  void simpleMiddleware(Request req, Response res, Function next) {
    print('simple middleware');
    next();
  }

  void simpleMiddleware2(Request req, Response res, Function next) {
    print('simple middleware 2');
    next();
  }

  server.get(
    '/single-middleware',
    simpleMiddleware,
    (req, res) => res.send('Hello'),
  );

  server.get(
    '/multiple-middlewares',
    [simpleMiddleware, simpleMiddleware2],
    (req, res) => res.send('Hello'),
  );

  server.get('/no-middleware', (req, res) => res.send('Hello'));

  server.use((req, res, next) {
    print('Global middleware');
    next();
  });

  server.usePath('/users', (req, res, next) {
    print('Route-specific middleware');
    next();
  });

  // hotReload: true watches lib/ + entrypoint and restarts on .dart changes
  await server.listen(
    'localhost',
    8080,
    hotReload: true,
    entryPoint: 'example/main.dart',
  );
}
