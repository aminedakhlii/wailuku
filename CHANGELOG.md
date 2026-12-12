# Changelog

All notable changes to the Wailuku project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.3.0]

### Added
- Working hot reload (process restart) via `watcher`, using `Platform.resolvedExecutable`
- Request body size limits (`WailukuServer.maxBodyBytes`, default 1 MiB) with HTTP 413
- `PATCH` method support
- `Response.header`, idempotent `close`, and synced `statusCode`
- `FileUtils.sanitizeFilename` and path-traversal-safe `saveFile`
- Upload size limits in `FileUtils.extractFile`
- Proper `Allow` header on HTTP 405 responses
- Static-route O(1) lookup before parameterized matching
- Middleware chain that respects `next()` (including global middleware short-circuit)
- Comprehensive test suite
- `analysis_options.yaml` with recommended lints

### Changed
- `hotReload` now defaults to `false` (opt-in for development)
- `entryPoint` auto-falls back to `Platform.script` when hot reload is enabled
- Path middleware (`usePath`) matches route prefixes
- Multipart body parsing skips file parts (use `FileUtils` for binary uploads)
- `Request.body` is nullable and safe before/without parsing
- Replaced custom multipart parser with `package:mime`

### Fixed
- Hardcoded Flutter `dart` path in hot reload
- Global middleware previously received a no-op `next`
- `Response.status()` not updating the public `statusCode` getter
- Double-`close` in `ResponseUtils`
- Circular import via `router.dart` importing the library barrel
- Silent swallowed errors in the router

### Security
- Path traversal protection for uploaded filenames
- Bounded request/upload body reads to mitigate memory exhaustion

## [0.2.1]
### Added
- updated dart sdk support
- support for dartdoc

## [0.2.0]

### Added
- Initial release of Wailuku framework
- Basic routing system with parameter support
- Middleware support (global and path-specific)
- Request body parsing for JSON and form data
- Query parameter handling
- Route parameter extraction
- Response utilities
- Documentation and examples

## [0.1.0] - 2024-03-20

### Added
- Server implementation
- HTTP method routing (GET, POST, PUT, DELETE)
- Request and Response classes
- Middleware support
- Initial documentation

[0.3.0]: https://github.com/aminedakhlii/wailuku/releases/tag/v0.3.0
[0.2.0]: https://github.com/aminedakhlii/wailuku/releases/tag/v0.2.0
[0.1.0]: https://github.com/aminedakhlii/wailuku/releases/tag/v0.1.0
