import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/news_models.dart';

class StorageService {
  static const String _speakersFileName = 'speakers_archive.json';
  static const String _settingsFileName = 'studio_settings.json';

  static final List<SpeakerProfile> _defaultSpeakers = <SpeakerProfile>[
    const SpeakerProfile(name: 'أحمد شوبير', role: 'إعلامي رياضي'),
    const SpeakerProfile(name: 'خالد الغندور', role: 'إعلامي رياضي'),
  ];

  Future<Directory> _appDir() async {
    return getApplicationDocumentsDirectory();
  }

  Future<Directory> _mediaDir() async {
    final base = await _appDir();
    final dir = Directory('${base.path}/media');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Copies a picked image into persistent app storage so it remains available
  /// even if the user deletes the original file from their phone gallery.
  Future<String> copyImageToAppStorage(String sourcePath, String prefix) async {
    final src = File(sourcePath);
    if (!await src.exists()) return sourcePath;
    final media = await _mediaDir();
    final dotIdx = sourcePath.lastIndexOf('.');
    final ext = (dotIdx != -1 && sourcePath.length - dotIdx <= 6)
        ? sourcePath.substring(dotIdx).toLowerCase()
        : '.jpg';
    final fileName = '${prefix}_${DateTime.now().millisecondsSinceEpoch}$ext';
    final target = File('${media.path}/$fileName');
    await src.copy(target.path);
    return target.path;
  }

  Future<List<SpeakerProfile>> loadSpeakers() async {
    try {
      final base = await _appDir();
      final file = File('${base.path}/$_speakersFileName');
      if (!await file.exists()) {
        await saveSpeakers(_defaultSpeakers);
        return List<SpeakerProfile>.from(_defaultSpeakers);
      }
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final list = decoded
            .whereType<Map<String, dynamic>>()
            .map(SpeakerProfile.fromJson)
            .where((s) => s.name.trim().isNotEmpty)
            .toList();
        if (list.isNotEmpty) return list;
      }
    } catch (_) {
      // Fallback to defaults cleanly
    }
    return List<SpeakerProfile>.from(_defaultSpeakers);
  }

  Future<void> saveSpeakers(List<SpeakerProfile> speakers) async {
    final base = await _appDir();
    final file = File('${base.path}/$_speakersFileName');
    final encoded = const JsonEncoder.withIndent('  ')
        .convert(speakers.map((s) => s.toJson()).toList());
    await file.writeAsString(encoded);
  }

  Future<BrandSettings> loadSettings() async {
    try {
      final base = await _appDir();
      final file = File('${base.path}/$_settingsFileName');
      if (!await file.exists()) {
        const defaults = BrandSettings();
        await saveSettings(defaults);
        return defaults;
      }
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return BrandSettings.fromJson(decoded);
      }
    } catch (_) {
      // Fallback cleanly
    }
    return const BrandSettings();
  }

  Future<void> saveSettings(BrandSettings settings) async {
    final base = await _appDir();
    final file = File('${base.path}/$_settingsFileName');
    final encoded =
        const JsonEncoder.withIndent('  ').convert(settings.toJson());
    await file.writeAsString(encoded);
  }
}
