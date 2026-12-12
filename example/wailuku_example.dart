import 'package:wailuku/wailuku.dart';

/// Basic usage demo for the Wailuku framework.
void main() async {
  final app = WailukuServer();

  app.use((req, res, next) {
    print('Request received: ${req.method} ${req.path}');
    next();
  });

  app.usePath('/users/:id', (req, res, next) {
    print('User route middleware');
    next();
  });

  app.get('/', (req, res) {
    res.send('Welcome to Wailuku!');
  });

  app.get('/users/:id', (req, res) {
    res.json({
      'message': 'User details',
      'userId': req.getParam('id'),
    });
  });

  app.post('/users', (req, res) {
    res.json({
      'message': 'User created',
      'data': req.body,
    });
  });

  app.put('/users/:id', (req, res) {
    res.json({
      'message': 'User updated',
      'userId': req.getParam('id'),
      'data': req.body,
    });
  });

  app.delete('/users/:id', (req, res) {
    res.json({
      'message': 'User deleted',
      'userId': req.getParam('id'),
    });
  });

  app.get('/error', (req, res) {
    ResponseUtils.sendError(res, 'Something went wrong', statusCode: 500);
  });

  await app.listen('localhost', 3000);
  print('Server running at http://localhost:3000');
}
