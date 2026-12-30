import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pocketr/image_compression.dart';

Uint8List _photoLikePng(int width, int height, int seed) {
  final random = math.Random(seed);
  final source = img.Image(width: width, height: height);
  for (var y = 0; y < source.height; y++) {
    for (var x = 0; x < source.width; x++) {
      source.setPixelRgb(
        x,
        y,
        (x * 3 + random.nextInt(96)) % 256,
        (y * 5 + random.nextInt(96)) % 256,
        ((x + y) + random.nextInt(96)) % 256,
      );
    }
  }
  return Uint8List.fromList(img.encodePng(source));
}

void main() {
  test('resizes and compresses large opaque image bytes', () {
    final pngBytes = _photoLikePng(1200, 900, 42);

    final result = compressImageBytes(
      pngBytes,
      mime: 'image/png',
      maxDimension: 640,
      jpegQuality: 80,
      skipBelowBytes: 1024,
    );

    expect(result.mime, 'image/jpeg');
    expect(result.bytes.length, lessThan(pngBytes.length));
    final decoded = img.decodeImage(result.bytes);
    expect(decoded, isNotNull);
    expect(decoded!.width, 640);
    expect(decoded.height, 480);
  });

  test('keeps small image bytes untouched', () {
    final tiny = Uint8List.fromList([1, 2, 3, 4, 5]);
    final result = compressImageBytes(tiny, mime: 'image/png');
    expect(identical(result.bytes, tiny), isTrue);
    expect(result.mime, 'image/png');
  });

  test('compressImageDataUri shrinks oversized data URIs safely', () {
    final raw = _photoLikePng(1000, 1000, 99);
    final uri = 'data:image/png;base64,${base64Encode(raw)}';

    final compressed = compressImageDataUri(uri, skipBelowBytes: 1024);
    expect(compressed.startsWith('data:image/jpeg;base64,'), isTrue);
    expect(compressed.length, lessThan(uri.length));
    expect(compressImageDataUri(''), '');
    expect(compressImageDataUri('not-a-uri'), 'not-a-uri');
  });

  test('preserves PNG mime when image has transparent pixels', () {
    final source = img.Image(width: 900, height: 900, numChannels: 4);
    for (var y = 0; y < source.height; y++) {
      for (var x = 0; x < source.width; x++) {
        source.setPixelRgba(x, y, x % 256, y % 256, 128, (x + y) % 2 == 0 ? 255 : 0);
      }
    }
    final raw = Uint8List.fromList(img.encodePng(source));

    final result = compressImageBytes(
      raw,
      mime: 'image/png',
      maxDimension: 640,
      skipBelowBytes: 1024,
    );

    expect(result.mime, 'image/png');
    expect(result.bytes.length, lessThanOrEqualTo(raw.length));
    final decoded = img.decodeImage(result.bytes);
    expect(decoded, isNotNull);
    expect(decoded!.width, lessThanOrEqualTo(900));
  });
}
