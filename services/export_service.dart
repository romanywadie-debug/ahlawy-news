import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class ExportService {
  static const MethodChannel _videoChannel =
      MethodChannel('com.romanywadie.ahlawy/video_export');

  static Future<File> captureBoundaryToTempPng(
    GlobalKey boundaryKey,
    String prefix,
  ) async {
    await WidgetsBinding.instance.endOfFrame;

    final renderObject = boundaryKey.currentContext?.findRenderObject();
    if (renderObject is! RenderRepaintBoundary) {
      throw Exception('تعذر تجهيز صورة الكارت.');
    }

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
        .replaceAll(RegExp(r'[^a-zA-Z0-9_]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .trim();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final name =
        '${safePrefix.isEmpty ? "ahlawy_card" : safePrefix}_$stamp.png';
    final file = File('${tempDir.path}/$name');
    await file.writeAsBytes(pngBytes, flush: true);
    return file;
  }

  static Future<void> _ensureGalleryAccess() async {
    final hasAccess = await Gal.hasAccess(toAlbum: true);
    if (!hasAccess) {
      final granted = await Gal.requestAccess(toAlbum: true);
      if (!granted) {
        throw Exception('يرجى السماح للتطبيق بصلاحية الحفظ في المعرض.');
      }
    }
  }

  static Future<String> saveCardToGallery(
    GlobalKey boundaryKey,
    String prefix,
  ) async {
    await _ensureGalleryAccess();
    final tempFile = await captureBoundaryToTempPng(boundaryKey, prefix);
    await Gal.putImage(tempFile.path, album: 'Ahlawy');
    return tempFile.path;
  }

  static Future<void> shareCard(
    GlobalKey boundaryKey,
    String prefix, {
    String? caption,
  }) async {
    final tempFile = await captureBoundaryToTempPng(boundaryKey, prefix);
    await Share.shareXFiles(
      <XFile>[XFile(tempFile.path)],
      text: (caption != null && caption.trim().isNotEmpty)
          ? caption.trim()
          : null,
    );
  }

  static Future<File> _renderVideoToTempMp4({
    required String inputVideoPath,
    required GlobalKey overlayBoundaryKey,
    required double speed,
    required bool blackAndWhite,
    required bool muteAudio,
    required void Function(double progress) onProgress,
  }) async {
    if (inputVideoPath.isEmpty || !File(inputVideoPath).existsSync()) {
      throw Exception('يرجى اختيار فيديو أولاً.');
    }

    // 1. Capture transparent 1080x1350 frame overlay PNG
    onProgress(0.05);
    final overlayPng =
        await captureBoundaryToTempPng(overlayBoundaryKey, 'video_overlay');

    // 2. Prepare temp output MP4 path
    final tempDir = await getTemporaryDirectory();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final outPath = '${tempDir.path}/ahlawy_video_$stamp.mp4';

    // 3. Listen to native Media3 Transformer progress events
    _videoChannel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'onExportProgress') {
        final raw = call.arguments;
        if (raw is num) {
          onProgress((0.08 + raw.toDouble().clamp(0.0, 1.0) * 0.88));
        }
      }
    });

    try {
      final String? exportedPath =
          await _videoChannel.invokeMethod<String>('exportVideo', <String, dynamic>{
        'inputPath': inputVideoPath,
        'overlayPath': overlayPng.path,
        'outputPath': outPath,
        'speed': speed,
        'blackAndWhite': blackAndWhite,
        'muteAudio': muteAudio,
      });

      if (exportedPath == null || !File(exportedPath).existsSync()) {
        throw Exception('تعذر إنشاء ملف الفيديو.');
      }
      onProgress(1.0);
      return File(exportedPath);
    } on PlatformException catch (e) {
      throw Exception(e.message ?? 'حدث خطأ أثناء معالجة الفيديو.');
    } finally {
      _videoChannel.setMethodCallHandler(null);
      try {
        if (overlayPng.existsSync()) {
          overlayPng.deleteSync();
        }
      } catch (_) {}
    }
  }

  static Future<void> cancelVideoExport() async {
    try {
      await _videoChannel.invokeMethod('cancelExport');
    } catch (_) {}
  }

  static Future<String> saveVideoToGallery({
    required String inputVideoPath,
    required GlobalKey overlayBoundaryKey,
    required double speed,
    required bool blackAndWhite,
    required bool muteAudio,
    required void Function(double progress) onProgress,
  }) async {
    await _ensureGalleryAccess();
    final mp4 = await _renderVideoToTempMp4(
      inputVideoPath: inputVideoPath,
      overlayBoundaryKey: overlayBoundaryKey,
      speed: speed,
      blackAndWhite: blackAndWhite,
      muteAudio: muteAudio,
      onProgress: onProgress,
    );
    await Gal.putVideo(mp4.path, album: 'Ahlawy');
    return mp4.path;
  }

  static Future<void> shareVideo({
    required String inputVideoPath,
    required GlobalKey overlayBoundaryKey,
    required double speed,
    required bool blackAndWhite,
    required bool muteAudio,
    required void Function(double progress) onProgress,
  }) async {
    final mp4 = await _renderVideoToTempMp4(
      inputVideoPath: inputVideoPath,
      overlayBoundaryKey: overlayBoundaryKey,
      speed: speed,
      blackAndWhite: blackAndWhite,
      muteAudio: muteAudio,
      onProgress: onProgress,
    );
    await Share.shareXFiles(<XFile>[XFile(mp4.path)]);
  }
}
