import 'package:flutter/material.dart';

// Canvas dimensions: 4:5 Facebook Mobile Feed Portrait (highest feed screen coverage)
const double kCardCanvasW = 1080.0;
const double kCardCanvasH = 1350.0;
const double kCardPhotoRegionH = 880.0;

// Video Frame Viewport inside the 1080x1350 Facebook 4:5 card:
// Exact 16:9 widescreen window (1080x608) at y=152..760 so match clips are 100% uncropped
// while Logo/Badge sit cleanly above (y=48..126) and the Editorial Card sits below (y=778..1244).
const double kVideoWindowTop = 152.0;
const double kVideoWindowH = 608.0;

// Brand Palette
const Color kAhlyRed = Color(0xFF9E0B0F);
const Color kAhlyRedBright = Color(0xFFC8102E);
const Color kAhlyRedHover = Color(0xFF7C080B);
const Color kAhlyGold = Color(0xFFD4AF37);
const Color kAhlyGoldLight = Color(0xFFF3D77A);
const Color kAhlyGoldBtn = Color(0xFFB89122);
const Color kCardBgDark = Color(0xFF121212);
const Color kCardSurfaceDark = Color(0xFF1C1C1C);
const Color kCardMuted = Color(0xFFCFCFCF);

// Executive Light UI Palette
const Color kUiBg = Color(0xFFF4F5F7);
const Color kUiPanel = Color(0xFFFFFFFF);
const Color kUiBorder = Color(0xFFE2E5EA);
const Color kUiText = Color(0xFF1B1E24);
const Color kUiSubtext = Color(0xFF5B6472);

const List<String> kNewsBadgePresets = <String>[
  'تصريح',
  'عاجل',
  'خبر هام',
  'رسمياً',
  'خاص',
];

const List<double> kVideoSpeedPresets = <double>[
  0.5,
  0.75,
  1.0,
  1.25,
  1.5,
];

// ITU-R BT.709 Grayscale ColorFilter matrix (matches Android Media3 grayscale)
const List<double> kGrayscaleMatrix = <double>[
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0, 0, 0, 1, 0,
];

class PhotoFrame {
  final String path;
  final double zoom;
  final double offsetX;
  final double offsetY;

  const PhotoFrame({
    this.path = '',
    this.zoom = 1.0,
    this.offsetX = 0.0,
    this.offsetY = 0.0,
  });

  PhotoFrame copyWith({
    String? path,
    double? zoom,
    double? offsetX,
    double? offsetY,
  }) {
    return PhotoFrame(
      path: path ?? this.path,
      zoom: zoom ?? this.zoom,
      offsetX: offsetX ?? this.offsetX,
      offsetY: offsetY ?? this.offsetY,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'path': path,
        'zoom': zoom,
        'offset_x': offsetX,
        'offset_y': offsetY,
      };

  factory PhotoFrame.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const PhotoFrame();
    return PhotoFrame(
      path: (json['path'] ?? '').toString(),
      zoom: ((json['zoom'] ?? 1.0) as num).toDouble().clamp(0.5, 2.5),
      offsetX: ((json['offset_x'] ?? 0.0) as num).toDouble().clamp(-450.0, 450.0),
      offsetY: ((json['offset_y'] ?? 0.0) as num).toDouble().clamp(-450.0, 450.0),
    );
  }
}

class SpeakerProfile {
  final String name;
  final String role;
  final PhotoFrame photo;

  const SpeakerProfile({
    required this.name,
    this.role = '',
    this.photo = const PhotoFrame(),
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'speaker_name': name.trim(),
        'speaker_role': role.trim(),
        'photo': photo.toJson(),
      };

  factory SpeakerProfile.fromJson(Map<String, dynamic> json) {
    return SpeakerProfile(
      name: (json['speaker_name'] ?? '').toString(),
      role: (json['speaker_role'] ?? '').toString(),
      photo: PhotoFrame.fromJson(
        json['photo'] is Map<String, dynamic>
            ? json['photo'] as Map<String, dynamic>
            : null,
      ),
    );
  }
}

class NewsCardData {
  final String topBadge;
  final String speakerName;
  final String speakerRole;
  final PhotoFrame photo;
  final String highlightText;
  final String bodyText;
  final bool showQuoteMarks;

  const NewsCardData({
    this.topBadge = 'تصريح',
    this.speakerName = 'أحمد شوبير',
    this.speakerRole = 'إعلامي رياضي',
    this.photo = const PhotoFrame(),
    this.highlightText = 'الأهلي لا يعرف المستحيل في المباريات الكبرى',
    this.bodyText =
        'شخصية النادي الأهلي تظهر دائماً في الأوقات الصعبة، وجماهير القلعة الحمراء هي السند الحقيقي للفريق في كل البطولات.',
    this.showQuoteMarks = true,
  });

  NewsCardData copyWith({
    String? topBadge,
    String? speakerName,
    String? speakerRole,
    PhotoFrame? photo,
    String? highlightText,
    String? bodyText,
    bool? showQuoteMarks,
  }) {
    return NewsCardData(
      topBadge: topBadge ?? this.topBadge,
      speakerName: speakerName ?? this.speakerName,
      speakerRole: speakerRole ?? this.speakerRole,
      photo: photo ?? this.photo,
      highlightText: highlightText ?? this.highlightText,
      bodyText: bodyText ?? this.bodyText,
      showQuoteMarks: showQuoteMarks ?? this.showQuoteMarks,
    );
  }
}

class VideoFrameData {
  final String videoPath;
  final double speed;
  final bool blackAndWhite;
  final bool muteAudio;
  final String topBadge;
  final String speakerName;
  final String speakerRole;
  final String highlightText;
  final String bodyText;
  final bool showQuoteMarks;

  const VideoFrameData({
    this.videoPath = '',
    this.speed = 1.0,
    this.blackAndWhite = false,
    this.muteAudio = false,
    this.topBadge = 'فيديو',
    this.speakerName = '',
    this.speakerRole = '',
    this.highlightText = 'شاهد اللقطة كاملة من قلب الحدث',
    this.bodyText = 'شاركنا رأيك في التعليقات.. إيه تقييمك للقطة دي؟',
    this.showQuoteMarks = false,
  });

  VideoFrameData copyWith({
    String? videoPath,
    double? speed,
    bool? blackAndWhite,
    bool? muteAudio,
    String? topBadge,
    String? speakerName,
    String? speakerRole,
    String? highlightText,
    String? bodyText,
    bool? showQuoteMarks,
  }) {
    return VideoFrameData(
      videoPath: videoPath ?? this.videoPath,
      speed: speed ?? this.speed,
      blackAndWhite: blackAndWhite ?? this.blackAndWhite,
      muteAudio: muteAudio ?? this.muteAudio,
      topBadge: topBadge ?? this.topBadge,
      speakerName: speakerName ?? this.speakerName,
      speakerRole: speakerRole ?? this.speakerRole,
      highlightText: highlightText ?? this.highlightText,
      bodyText: bodyText ?? this.bodyText,
      showQuoteMarks: showQuoteMarks ?? this.showQuoteMarks,
    );
  }
}

class BrandSettings {
  final String logoPath;
  final String footerText;

  const BrandSettings({
    this.logoPath = '',
    this.footerText = 'أهلاوي • تاريخ من ذهب',
  });

  BrandSettings copyWith({
    String? logoPath,
    String? footerText,
  }) {
    return BrandSettings(
      logoPath: logoPath ?? this.logoPath,
      footerText: footerText ?? this.footerText,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'logo_path': logoPath,
        'footer_text': footerText,
      };

  factory BrandSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const BrandSettings();
    return BrandSettings(
      logoPath: (json['logo_path'] ?? '').toString(),
      footerText: (json['footer_text'] ?? 'أهلاوي • تاريخ من ذهب').toString(),
    );
  }
}
