import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:teditox/src/core/services/content_uri_service.dart';
import 'package:teditox/src/core/services/encoding_service.dart';
import 'package:teditox/src/core/services/file_service.dart';
import 'package:teditox/src/core/utils/line_endings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late FileService service;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('teditox_file_test');
    // These tests exercise expected failures. A default Logger prints them
    // as error boxes even when the test asserts the throw.
    final logger = Logger(level: Level.off);
    service = FileService(
      encodingService: EncodingService(),
      contentUriService: ContentUriService(logger: logger),
      logger: logger,
    );
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('displayNameForPath', () {
    test('uses the last path segment for a filesystem path', () {
      expect(displayNameForPath('/tmp/notes.txt'), 'notes.txt');
      expect(displayNameForPath('/tmp/dir/'), 'dir');
      expect(displayNameForPath('/'), isNull);
    });

    test('does not invent a name from a content URI', () {
      expect(
        displayNameForPath(
          'content://documents/document/primary%3ADownload%2Fnotes.txt',
        ),
        isNull,
      );
    });
  });

  group('openByPath', () {
    test(
      'reports the file name so the editor title is not "New File"',
      () async {
        final file = File('${tempDir.path}/notes.txt');
        await file.writeAsString('hello world');

        final result = await service.openByPath(path: file.path);

        expect(result, isNotNull);
        expect(result!.displayName, 'notes.txt');
        expect(result.path, file.path);
        expect(result.content, 'hello world');
        expect(result.isContentUri, isFalse);
      },
    );

    test('handles names with dots and no extension', () async {
      final dotted = File('${tempDir.path}/archive.tar.log');
      await dotted.writeAsString('x');
      expect(
        (await service.openByPath(path: dotted.path))!.displayName,
        'archive.tar.log',
      );

      final bare = File('${tempDir.path}/README');
      await bare.writeAsString('x');
      expect(
        (await service.openByPath(path: bare.path))!.displayName,
        'README',
      );
    });

    test('detects line endings of the opened content', () async {
      final file = File('${tempDir.path}/crlf.txt');
      await file.writeAsString('a\r\nb\r\nc');

      final result = await service.openByPath(path: file.path);

      expect(result!.lineEndingStyle, LineEndingStyle.crlf);
    });

    test('throws when the file does not exist', () async {
      expect(
        () => service.openByPath(path: '${tempDir.path}/nope.txt'),
        throwsA(
          isA<FileOpenException>().having(
            (error) => error.failure,
            'failure',
            FileOpenFailure.notFound,
          ),
        ),
      );
    });

    test('rejects files over the max size threshold', () async {
      final file = File('${tempDir.path}/big.txt');
      await file.writeAsString('x' * 2048);

      expect(
        () => service.openByPath(path: file.path, maxBytes: 1024),
        throwsA(
          isA<FileOpenException>().having(
            (error) => error.failure,
            'failure',
            FileOpenFailure.tooLarge,
          ),
        ),
      );
    });

    test('saveToPath replaces the file and leaves no temp file', () async {
      final file = File('${tempDir.path}/notes.txt');
      await file.writeAsString('old');

      await service.saveToPath(
        path: file.path,
        content: 'new',
        encoding: 'utf-8',
        lineEndingStyle: LineEndingStyle.lf,
      );

      expect(await file.readAsString(), 'new');
      expect(File('${file.path}.teditox.tmp').existsSync(), isFalse);
    });
  });

  group('binary guard', () {
    test('looksLikeBinary spots NUL bytes and replacement-character soup', () {
      expect(looksLikeBinary('plain text\nwith lines'), isFalse);
      expect(looksLikeBinary(''), isFalse);
      // A correctly decoded text file never contains NUL, whatever the charset.
      expect(looksLikeBinary('MZ\u0000\u0000binary'), isTrue);
      expect(looksLikeBinary('\uFFFD\uFFFD\uFFFD\uFFFD'), isTrue);
      // A stray replacement character in otherwise real text is not binary.
      expect(looksLikeBinary('caf\uFFFD and more words here'), isFalse);
    });

    test(
      'a fallback decode ignores replacement characters but still sees NUL',
      () {
        // utf8.decode(allowMalformed: true) manufactures U+FFFD for bytes that
        // were never invalid text, so that heuristic must be switched off.
        expect(
          looksLikeBinary('\uFFFD\uFFFD\uFFFD\uFFFD', checkReplacements: false),
          isFalse,
        );
        // NUL survives any decode path, so it stays a valid signal.
        expect(
          looksLikeBinary('MZ\u0000\u0000bin', checkReplacements: false),
          isTrue,
        );
      },
    );

    test(
      'openByPath refuses a binary file instead of showing mojibake',
      () async {
        final file = File('${tempDir.path}/picture.png');
        await file.writeAsBytes([
          0x89,
          0x50,
          0x4E,
          0x47,
          0x00,
          0x00,
          0x1A,
          0x0A,
          ...List<int>.filled(64, 0xFF),
        ]);

        await expectLater(
          service.openByPath(path: file.path),
          throwsA(
            isA<FileOpenException>().having(
              (e) => e.failure,
              'failure',
              FileOpenFailure.binary,
            ),
          ),
        );
      },
    );

    test('openByPath still opens ordinary UTF-8 text', () async {
      final file = File('${tempDir.path}/notes.txt');
      await file.writeAsString('hello\nworld\n');

      final result = await service.openByPath(path: file.path);
      expect(result?.content, 'hello\nworld\n');
      expect(result?.encoding, 'utf-8');
    });
  });
}
