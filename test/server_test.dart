import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:wailuku/wailuku.dart';

void main() {
  late WailukuServer server;
  late int port;

  setUp(() async {
    server = WailukuServer();
  });

  tearDown(() async {
    await server.close();
  });

  Future<void> start() async {
    await server.listen('127.0.0.1', 0);
    port = server.port!;
  }

  Future<HttpClientResponse> request(
    String method,
    String path, {
    Object? body,
    String? contentType,
  }) async {
    final client = HttpClient();
    final req = await client.openUrl(
      method,
      Uri.parse('http://127.0.0.1:$port$path'),
    );
    if (body != null) {
      final bytes = body is String
          ? utf8.encode(body)
          : utf8.encode(jsonEncode(body));
      req.headers.contentType = ContentType.parse(
        contentType ?? 'application/json',
      );
      req.contentLength = bytes.length;
      req.add(bytes);
    }
    final res = await req.close();
    client.close(force: true);
    return res;
  }

  Future<String> readBody(HttpClientResponse res) =>
      res.transform(utf8.decoder).join();

  group('routing', () {
    test('GET returns body', () async {
      server.get('/', (req, res) => res.send('ok'));
      await start();

      final res = await request('GET', '/');
      expect(res.statusCode, 200);
      expect(await readBody(res), 'ok');
    });

    test('route params', () async {
      server.get('/users/:id', (req, res) {
        res.json({'id': req.getParam('id')});
      });
      await start();

      final res = await request('GET', '/users/42');
      expect(res.statusCode, 200);
      expect(jsonDecode(await readBody(res)), {'id': '42'});
    });

    test('nested route params', () async {
      server.get('/users/:id/comments/:cid', (req, res) {
        res.json({
          'id': req.getParam('id'),
          'cid': req.getParam('cid'),
        });
      });
      await start();

      final res = await request('GET', '/users/1/comments/9');
      expect(jsonDecode(await readBody(res)), {'id': '1', 'cid': '9'});
    });

    test('query params', () async {
      server.get('/search', (req, res) {
        res.json({'q': req.getQuery('q')});
      });
      await start();

      final res = await request('GET', '/search?q=wailuku');
      expect(jsonDecode(await readBody(res)), {'q': 'wailuku'});
    });

    test('404 for unknown path', () async {
      server.get('/', (req, res) => res.send('ok'));
      await start();

      final res = await request('GET', '/missing');
      expect(res.statusCode, 404);
    });

    test('405 when method not allowed', () async {
      server.get('/only-get', (req, res) => res.send('ok'));
      await start();

      final res = await request('POST', '/only-get');
      expect(res.statusCode, 405);
      expect(res.headers.value('allow'), contains('GET'));
    });

    test('static routes prefer exact match over params', () async {
      server.get('/users/me', (req, res) => res.send('me'));
      server.get('/users/:id', (req, res) => res.send('id'));
      await start();

      expect(await readBody(await request('GET', '/users/me')), 'me');
      expect(await readBody(await request('GET', '/users/1')), 'id');
    });
  });

  group('body parsing', () {
    test('JSON body', () async {
      server.post('/echo', (req, res) {
        res.json({'got': req.body});
      });
      await start();

      final res = await request('POST', '/echo', body: {'a': 1});
      expect(jsonDecode(await readBody(res)), {
        'got': {'a': 1},
      });
    });

    test('form urlencoded body', () async {
      server.post('/form', (req, res) {
        res.json({'name': req.body['name']});
      });
      await start();

      final res = await request(
        'POST',
        '/form',
        body: 'name=amine',
        contentType: 'application/x-www-form-urlencoded',
      );
      expect(jsonDecode(await readBody(res)), {'name': 'amine'});
    });

    test('rejects oversized body', () async {
      await server.close();
      server = WailukuServer(maxBodyBytes: 16);
      server.post('/small', (req, res) => res.send('ok'));
      await start();

      final res = await request(
        'POST',
        '/small',
        body: {'data': 'x' * 64},
      );
      expect(res.statusCode, 413);
    });
  });

  group('middleware', () {
    test('global middleware runs and can short-circuit', () async {
      final log = <String>[];
      server.use((req, res, next) async {
        log.add('global');
        if (req.path == '/blocked') {
          res.status(403).send('no');
          return;
        }
        await next();
      });
      server.get('/ok', (req, res) {
        log.add('handler');
        res.send('yes');
      });
      server.get('/blocked', (req, res) {
        log.add('handler');
        res.send('yes');
      });
      await start();

      expect(await readBody(await request('GET', '/ok')), 'yes');
      expect(await readBody(await request('GET', '/blocked')), 'no');
      expect(log, ['global', 'handler', 'global']);
    });

    test('route middleware chain', () async {
      final log = <String>[];
      void mw1(Request req, Response res, Function next) {
        log.add('1');
        next();
      }

      void mw2(Request req, Response res, Function next) {
        log.add('2');
        next();
      }

      server.get('/chain', [mw1, mw2], (req, res) {
        log.add('h');
        res.send('done');
      });
      await start();

      expect(await readBody(await request('GET', '/chain')), 'done');
      expect(log, ['1', '2', 'h']);
    });

    test('usePath prefix applies to nested routes', () async {
      final log = <String>[];
      server.usePath('/api', (req, res, next) async {
        log.add('api');
        await next();
      });
      server.get('/api/users', (req, res) => res.send('u'));
      await start();

      await request('GET', '/api/users');
      expect(log, ['api']);
    });
  });

  group('response', () {
    test('status chaining and json', () async {
      server.get('/x', (req, res) {
        res.status(201).json({'created': true});
      });
      await start();

      final res = await request('GET', '/x');
      expect(res.statusCode, 201);
      expect(jsonDecode(await readBody(res)), {'created': true});
    });

    test('custom header', () async {
      server.get('/h', (req, res) {
        res.header('x-wailuku', '1').send('ok');
      });
      await start();

      final res = await request('GET', '/h');
      expect(res.headers.value('x-wailuku'), '1');
    });

    test('ResponseUtils helpers', () async {
      server.get('/ok', (req, res) => ResponseUtils.sendOk(res, 'fine'));
      server.get(
        '/err',
        (req, res) => ResponseUtils.sendError(res, 'boom', statusCode: 418),
      );
      await start();

      expect((await request('GET', '/ok')).statusCode, 200);
      expect((await request('GET', '/err')).statusCode, 418);
    });
  });

  group('security', () {
    test('sanitizeFilename strips path traversal', () {
      expect(FileUtils.sanitizeFilename('../../etc/passwd'), 'passwd');
      expect(FileUtils.sanitizeFilename(r'..\..\secret.txt'), 'secret.txt');
      expect(
        () => FileUtils.sanitizeFilename('../..'),
        throwsArgumentError,
      );
    });

    test('saveFile never writes outside the target directory', () async {
      final dir = await Directory.systemTemp.createTemp('wailuku_test_');
      addTearDown(() => dir.delete(recursive: true));

      final saved = await FileUtils.saveFile(
        {
          'filename': 'ok.txt',
          'bytes': utf8.encode('hi'),
        },
        dir.path,
        filename: '../escape.txt',
      );

      final resolvedDir = await dir.resolveSymbolicLinks();
      expect(File(saved).existsSync(), isTrue);
      expect(p.isWithin(resolvedDir, saved), isTrue);
      expect(p.basename(saved), 'escape.txt');
      expect(File(p.join(dir.parent.path, 'escape.txt')).existsSync(), isFalse);
    });
  });
}
