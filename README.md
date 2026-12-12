# Wailuku

A minimalist Dart backend framework inspired by Express.js.

## Features

- Express-style routing with path params and query strings
- Global, path, and per-route middleware (`next()`-aware)
- JSON / form body parsing with configurable size limits
- Hot reload for local development
- Safe file upload helpers
- First-class tests

## Installation

```yaml
dependencies:
  wailuku: ^0.3.0
```

## Basic usage

```dart
import 'package:wailuku/wailuku.dart';

void main() async {
  final app = WailukuServer();

  app.get('/', (req, res) => res.send('Hello World!'));

  app.post('/users', (req, res) {
    res.json({
      'message': 'User created',
      'data': req.body,
    });
  });

  app.get('/users/:id', (req, res) {
    res.send('User ID: ${req.getParam('id')}');
  });

  // Development: restart process when Dart files change
  await app.listen(
    'localhost',
    3000,
    hotReload: true,
    entryPoint: 'bin/server.dart', // optional; defaults to Platform.script
  );
}
```

## Middleware

```dart
app.use((req, res, next) async {
  print('${req.method} ${req.path}');
  await next();
});

app.usePath('/api', (req, res, next) async {
  // runs for /api and /api/*
  await next();
});

app.get('/secure', authMiddleware, (req, res) => res.send('ok'));
```

## Security defaults

| Control | Default |
| --- | --- |
| Max JSON/form body | 1 MiB (`WailukuServer(maxBodyBytes: ...)`) |
| Max upload file | 10 MiB (`FileUtils.extractFile`) |
| Upload filenames | basename-only; `../` rejected |
| Hot reload | off unless `hotReload: true` |

## API sketch

- **Request** — `body`, `query`, `params`, `path`, `headers`, `parseBody()`
- **Response** — `status()`, `header()`, `send()`, `json()`, `close()`
- **Server** — `get/post/put/patch/delete`, `use`, `usePath`, `listen`, `close`

## Example

See [example/main.dart](example/main.dart).

## License

BSD 3-Clause — see [LICENSE](LICENSE).
