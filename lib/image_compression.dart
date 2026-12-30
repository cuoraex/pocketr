import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

class CompressedImageResult {
  const CompressedImageResult({required this.bytes, required this.mime});

  final Uint8List bytes;
  final String mime;
}

/// Resizes and compresses oversized images so local storage and `.pcktr`
/// backups stay compact while keeping UI thumbnails and previews crisp.
///
/// Images already under [skipBelowBytes] or unreadable inputs are returned
/// unchanged. Compressed bytes are only kept when smaller than the original.
CompressedImageResult compressImageBytes(
  Uint8List bytes, {
  required String mime,
  int maxDimension = 640,
  int jpegQuality = 80,
  int skipBelowBytes = 120 * 1024,
}) {
  if (bytes.isEmpty || bytes.length <= skipBelowBytes) {
    return CompressedImageResult(bytes: bytes, mime: mime);
  }
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    return CompressedImageResult(bytes: bytes, mime: mime);
  }

  img.Image processed = decoded;
  final longest = decoded.width >= decoded.height
      ? decoded.width
      : decoded.height;
  if (longest > maxDimension) {
    processed = decoded.width >= decoded.height
        ? img.copyResize(
            decoded,
            width: maxDimension,
            interpolation: img.Interpolation.average,
          )
        : img.copyResize(
            decoded,
            height: maxDimension,
            interpolation: img.Interpolation.average,
          );
  }

  final keepPng = mime.toLowerCase().contains('png') && processed.hasAlpha;
  final Uint8List encoded;
  final String outputMime;
  if (keepPng) {
    encoded = Uint8List.fromList(img.encodePng(processed, level: 4));
    outputMime = 'image/png';
  } else {
    encoded = Uint8List.fromList(img.encodeJpg(processed, quality: jpegQuality));
    outputMime = 'image/jpeg';
  }

  if (encoded.length >= bytes.length) {
    return CompressedImageResult(bytes: bytes, mime: mime);
  }
  return CompressedImageResult(bytes: encoded, mime: outputMime);
}

/// Compresses an oversized `data:<mime>;base64,...` image string if possible.
String compressImageDataUri(
  String source, {
  int maxDimension = 640,
  int jpegQuality = 80,
  int skipBelowBytes = 120 * 1024,
}) {
  if (source.isEmpty) return source;
  final comma = source.indexOf(',');
  if (comma < 0) return source;
  final header = source.substring(0, comma);
  final mimeMatch = RegExp(r'^data:([^;]+);base64$').firstMatch(header);
  if (mimeMatch == null) return source;

  final mime = mimeMatch.group(1)!;
  final Uint8List bytes;
  try {
    bytes = base64Decode(source.substring(comma + 1));
  } on FormatException {
    return source;
  }
  if (bytes.length <= skipBelowBytes) return source;

  final result = compressImageBytes(
    bytes,
    mime: mime,
    maxDimension: maxDimension,
    jpegQuality: jpegQuality,
    skipBelowBytes: skipBelowBytes,
  );
  if (identical(result.bytes, bytes)) return source;
  return 'data:${result.mime};base64,${base64Encode(result.bytes)}';
}
