import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class ExportService {
  static Future<File> _captureToTempPng(
    GlobalKey boundaryKey,
    String prefix,
  ) async {
    // Wait for any pending frame to finish painting
    await WidgetsBinding.instance.endOfFrame;

    final renderObject = boundaryKey.currentContext?.findRenderObject();
    if (renderObject is! RenderRepaintBoundary) {
      throw Exception('تعذر تجهيز صورة الكارت للحفظ.');
    }

    // RepaintBoundary wraps a fixed 1080x1350 SizedBox, so pixelRatio: 1.0
    // exports an exact 1080x1350 full-resolution PNG on every device.
    final ui.Image image = await renderObject.toImage(pixelRatio: 1.0);
    final ByteData? byteData =
        await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();

    if (byteData == null) {
      throw Exception('فشل تحويل الكارت إلى صورة PNG.');
    }

    final Uint8List pngBytes = byteData.buffer.asUint8List();
    final tempDir = await getTemporaryDirectory();
    final safePrefix = prefix
        .replaceAll(RegExp(r'[^a-zA-Z0-9_\u0600-\u06FF]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .trim();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final name = '${safePrefix.isEmpty ? "ahlawy_news" : safePrefix}_$stamp.png';
    final file = File('${tempDir.path}/$name');
    await file.writeAsBytes(pngBytes, flush: true);
    return file;
  }

  static Future<String> saveCardToGallery(
    GlobalKey boundaryKey,
    String prefix,
  ) async {
    final hasAccess = await Gal.hasAccess(toAlbum: true);
    if (!hasAccess) {
      final granted = await Gal.requestAccess(toAlbum: true);
      if (!granted) {
        throw Exception('يرجى السماح للتطبيق بصلاحية حفظ الصور في المعرض.');
      }
    }

    final tempFile = await _captureToTempPng(boundaryKey, prefix);
    await Gal.putImage(tempFile.path, album: 'Ahlawy');
    return tempFile.path;
  }

  static Future<void> shareCard(
    GlobalKey boundaryKey,
    String prefix, {
    String? caption,
  }) async {
    final tempFile = await _captureToTempPng(boundaryKey, prefix);
    await Share.shareXFiles(
      <XFile>[XFile(tempFile.path)],
      text: (caption != null && caption.trim().isNotEmpty) ? caption.trim() : null,
    );
  }
}
