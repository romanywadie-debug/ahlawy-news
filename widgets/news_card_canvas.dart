import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../models/news_models.dart';

/// Renders the exact 1080x1350 Photo News / Quote card matching Ahly Cards Studio Tab 3.
class NewsCardCanvas extends StatelessWidget {
  final NewsCardData data;
  final BrandSettings settings;

  const NewsCardCanvas({
    super.key,
    required this.data,
    required this.settings,
  });

  @override
  Widget build(BuildContext context) {
    final bool hasSpeaker = data.speakerName.trim().isNotEmpty;
    final double boxTop = hasSpeaker ? 830.0 : 770.0;
    const double boxBottom = 1244.0;

    final bool hasPhoto =
        data.photo.path.isNotEmpty && File(data.photo.path).existsSync();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ClipRect(
        child: Container(
          width: kCardCanvasW,
          height: kCardCanvasH,
          color: kCardBgDark,
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: <Widget>[
              // 1. Upper 1080x880 Subject Photo or Studio Red/Gold Backdrop
              Positioned(
                top: 0,
                left: 0,
                width: kCardCanvasW,
                height: kCardPhotoRegionH,
                child: ClipRect(
                  child: hasPhoto
                      ? Container(
                          color: kCardBgDark,
                          child: Transform.translate(
                            offset:
                                Offset(data.photo.offsetX, data.photo.offsetY),
                            child: Transform.scale(
                              scale: data.photo.zoom,
                              child: Image.file(
                                File(data.photo.path),
                                width: kCardCanvasW,
                                height: kCardPhotoRegionH,
                                fit: BoxFit.cover,
                                alignment: const Alignment(0.0, -0.68),
                                filterQuality: FilterQuality.high,
                              ),
                            ),
                          ),
                        )
                      : CustomPaint(
                          size: const Size(kCardCanvasW, kCardPhotoRegionH),
                          painter: _StudioBackdropPainter(),
                        ),
                ),
              ),

              // 2. Top Vignette Gradient (y: 0 -> 195)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 195,
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        Color.fromARGB(155, 18, 18, 18),
                        Color.fromARGB(0, 18, 18, 18),
                      ],
                    ),
                  ),
                ),
              ),

              // 3. Bottom Smooth Fade into Solid #121212
              Positioned(
                top: 440,
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: <double>[0.0, 0.22, 0.46, 1.0],
                      colors: <Color>[
                        Color.fromARGB(0, 18, 18, 18),
                        Color.fromARGB(115, 18, 18, 18),
                        Color.fromARGB(255, 18, 18, 18),
                        Color.fromARGB(255, 18, 18, 18),
                      ],
                    ),
                  ),
                ),
              ),

              // 4..9 Shared Branded Editorial Overlay
              ..._buildSharedEditorialLayers(
                topBadge: data.topBadge,
                speakerName: data.speakerName,
                speakerRole: data.speakerRole,
                highlightText: data.highlightText,
                bodyText: data.bodyText,
                showQuoteMarks: data.showQuoteMarks,
                settings: settings,
                boxTop: boxTop,
                boxBottom: boxBottom,
                topBadgeY: 58,
                logoY: 54,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Live 1080x1350 Facebook 4:5 Branded Video Frame Canvas.
/// The transparent overlay sits inside [overlayBoundaryKey] so it is captured
/// at exact 1080x1350 with a transparent video window (y=152..760) for Media3 MP4 export.
class VideoFrameCanvas extends StatelessWidget {
  final VideoFrameData data;
  final BrandSettings settings;
  final VideoPlayerController? controller;
  final GlobalKey overlayBoundaryKey;

  const VideoFrameCanvas({
    super.key,
    required this.data,
    required this.settings,
    required this.controller,
    required this.overlayBoundaryKey,
  });

  @override
  Widget build(BuildContext context) {
    final bool hasVideo =
        controller != null && controller!.value.isInitialized;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ClipRect(
        child: Container(
          width: kCardCanvasW,
          height: kCardCanvasH,
          color: kCardBgDark,
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: <Widget>[
              // 1. Live Video inside exact 1080x608 (16:9) Window at y=152..760
              Positioned(
                top: kVideoWindowTop,
                left: 0,
                width: kCardCanvasW,
                height: kVideoWindowH,
                child: ClipRect(
                  child: hasVideo
                      ? _buildLiveVideoWidget(controller!)
                      : CustomPaint(
                          size: const Size(kCardCanvasW, kVideoWindowH),
                          painter: _StudioBackdropPainter(isVideoPlaceholder: true),
                        ),
                ),
              ),

              // 2. Transparent Brand Overlay PNG (captured by RepaintBoundary for MP4 export)
              Positioned.fill(
                child: RepaintBoundary(
                  key: overlayBoundaryKey,
                  child: VideoFrameOverlay(
                    data: data,
                    settings: settings,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLiveVideoWidget(VideoPlayerController ctrl) {
    final Size sz = ctrl.value.size;
    final double vidW = sz.width > 0 ? sz.width : 1280.0;
    final double vidH = sz.height > 0 ? sz.height : 720.0;
    final bool isPortrait = vidH > vidW * 1.25;

    Widget player = Container(
      color: Colors.black,
      child: FittedBox(
        fit: isPortrait ? BoxFit.cover : BoxFit.contain,
        child: SizedBox(
          width: vidW,
          height: vidH,
          child: VideoPlayer(ctrl),
        ),
      ),
    );

    if (data.blackAndWhite) {
      player = ColorFiltered(
        colorFilter: const ColorFilter.matrix(kGrayscaleMatrix),
        child: player,
      );
    }
    return player;
  }
}

/// Transparent 1080x1350 PNG Overlay with opaque branded header (y=0..152),
/// completely transparent 16:9 video window (y=152..760), and opaque bottom editorial card (y=760..1350).
class VideoFrameOverlay extends StatelessWidget {
  final VideoFrameData data;
  final BrandSettings settings;

  const VideoFrameOverlay({
    super.key,
    required this.data,
    required this.settings,
  });

  @override
  Widget build(BuildContext context) {
    final bool hasSpeaker = data.speakerName.trim().isNotEmpty;
    final double boxTop = hasSpeaker ? 824.0 : 782.0;
    const double boxBottom = 1244.0;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: SizedBox(
        width: kCardCanvasW,
        height: kCardCanvasH,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: <Widget>[
            // Opaque Branded Top Header (y: 0 -> 152)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: kVideoWindowTop,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      Color(0xFF4C080B),
                      Color(0xFF1A0D0E),
                      Color(0xFF121212),
                    ],
                  ),
                ),
              ),
            ),

            // Opaque Branded Bottom Region (y: 760 -> 1350)
            Positioned(
              top: kVideoWindowTop + kVideoWindowH,
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(color: kCardBgDark),
            ),

            // Subtle Golden Hairlines Framing Top & Bottom of Video Window
            Positioned(
              top: kVideoWindowTop - 2,
              left: 30,
              right: 30,
              height: 3,
              child: Container(color: const Color.fromARGB(200, 212, 175, 55)),
            ),
            Positioned(
              top: kVideoWindowTop + kVideoWindowH - 1,
              left: 30,
              right: 30,
              height: 3,
              child: Container(color: const Color.fromARGB(200, 212, 175, 55)),
            ),

            // Shared Editorial Card, Speaker Pill, Golden Frame, Badge, Logo & Footer
            ..._buildSharedEditorialLayers(
              topBadge: data.topBadge,
              speakerName: data.speakerName,
              speakerRole: data.speakerRole,
              highlightText: data.highlightText,
              bodyText: data.bodyText,
              showQuoteMarks: data.showQuoteMarks,
              settings: settings,
              boxTop: boxTop,
              boxBottom: boxBottom,
              topBadgeY: 48,
              logoY: 42,
              logoSize: 96,
            ),
          ],
        ),
      ),
    );
  }
}

List<Widget> _buildSharedEditorialLayers({
  required String topBadge,
  required String speakerName,
  required String speakerRole,
  required String highlightText,
  required String bodyText,
  required bool showQuoteMarks,
  required BrandSettings settings,
  required double boxTop,
  required double boxBottom,
  required double topBadgeY,
  required double logoY,
  double logoSize = 110,
}) {
  final bool hasSpeaker = speakerName.trim().isNotEmpty;
  final double boxHeight = boxBottom - boxTop;
  final String speakerCombined = speakerRole.trim().isNotEmpty
      ? '${speakerName.trim()}  •  ${speakerRole.trim()}'
      : speakerName.trim();
  final bool hasLogo =
      settings.logoPath.isNotEmpty && File(settings.logoPath).existsSync();

  return <Widget>[
    // Editorial Dark Card
    Positioned(
      top: boxTop,
      left: 64.0,
      right: 64.0,
      height: boxHeight,
      child: Container(
        decoration: BoxDecoration(
          color: const Color.fromARGB(240, 28, 28, 28),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: const Color.fromARGB(220, 212, 175, 55),
            width: 3,
          ),
        ),
        child: Stack(
          children: <Widget>[
            if (showQuoteMarks)
              Positioned.fill(
                child: CustomPaint(
                  painter: _QuoteMarksPainter(hasSpeaker: hasSpeaker),
                ),
              ),
            Positioned(
              top: hasSpeaker ? 54 : 40,
              bottom: 34,
              left: showQuoteMarks ? 65 : 40,
              right: showQuoteMarks ? 65 : 40,
              child: _AutoFittedEditorialText(
                highlightText: highlightText,
                bodyText: bodyText,
              ),
            ),
            Positioned(
              bottom: 2,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  width: 280,
                  height: 6,
                  decoration: BoxDecoration(
                    color: kAhlyRedBright,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),

    // Floating Speaker Pill
    if (hasSpeaker)
      Positioned(
        top: boxTop - 31,
        left: 95,
        right: 95,
        height: 62,
        child: Center(
          child: Container(
            constraints: const BoxConstraints(
              minWidth: 280,
              maxWidth: 890,
              minHeight: 62,
              maxHeight: 62,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 34),
            decoration: BoxDecoration(
              color: kAhlyRed,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: kAhlyGoldLight, width: 2),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color.fromARGB(170, 0, 0, 0),
                  offset: Offset(3, 5),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Center(
              widthFactor: 1.0,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  speakerCombined,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    height: 1.2,
                    shadows: <Shadow>[
                      Shadow(
                        color: Color.fromARGB(190, 0, 0, 0),
                        offset: Offset(2, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),

    // Outer Golden Frame & 4 Corner Brackets
    Positioned.fill(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _GoldenFramePainter(),
        ),
      ),
    ),

    // Top-Right Badge
    if (topBadge.trim().isNotEmpty)
      Positioned(
        top: topBadgeY,
        right: 58,
        child: Container(
          constraints: const BoxConstraints(
            minHeight: 56,
            maxWidth: 482,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: 26,
            vertical: 10,
          ),
          decoration: BoxDecoration(
            color: const Color.fromARGB(238, 158, 11, 15),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color.fromARGB(240, 212, 175, 55),
              width: 2,
            ),
          ),
          child: Center(
            widthFactor: 1.0,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                topBadge.trim(),
                maxLines: 1,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  height: 1.2,
                ),
              ),
            ),
          ),
        ),
      ),

    // Top-Left Page Logo
    if (hasLogo)
      Positioned(
        top: logoY,
        left: 60,
        width: logoSize,
        height: logoSize,
        child: Align(
          alignment: Alignment.topLeft,
          child: Image.file(
            File(settings.logoPath),
            width: logoSize,
            height: logoSize,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
          ),
        ),
      ),

    // Bottom Footer Text
    if (settings.footerText.trim().isNotEmpty)
      Positioned(
        left: 80,
        right: 80,
        bottom: 44,
        height: 36,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              settings.footerText.trim(),
              maxLines: 1,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 22,
                fontWeight: FontWeight.w400,
                color: Color.fromARGB(195, 207, 207, 207),
                height: 1.2,
              ),
            ),
          ),
        ),
      ),
  ];
}

class _AutoFittedEditorialText extends StatelessWidget {
  final String highlightText;
  final String bodyText;

  const _AutoFittedEditorialText({
    required this.highlightText,
    required this.bodyText,
  });

  @override
  Widget build(BuildContext context) {
    final String hlRaw = highlightText.trim();
    final String bodyRaw = (hlRaw.isEmpty && bodyText.trim().isEmpty)
        ? 'اكتب نص الخبر أو التصريح هنا...'
        : bodyText.trim();

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double maxW = constraints.maxWidth;
        final double availH = constraints.maxHeight;

        double chosenHlSize = 36;
        double chosenBdSize = 30;
        double chosenSectionGap =
            (hlRaw.isNotEmpty && bodyRaw.isNotEmpty) ? 20 : 0;

        for (int step = 0; step <= 15; step++) {
          final double tryHl = (38.0 - step * 2.0).clamp(20.0, 38.0);
          final double tryBd =
              ((hlRaw.isEmpty ? 36.0 : 31.0) - step * 2.0).clamp(17.0, 36.0);
          final double trySecGap = (hlRaw.isNotEmpty && bodyRaw.isNotEmpty)
              ? (tryBd >= 24 ? 22.0 : 14.0)
              : 0.0;

          double neededH = 0.0;
          bool overflowed = false;

          if (hlRaw.isNotEmpty) {
            final tpHl = TextPainter(
              text: TextSpan(
                text: hlRaw,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: tryHl,
                  fontWeight: FontWeight.w700,
                  height: 1.32,
                ),
              ),
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
              maxLines: 3,
            )..layout(maxWidth: maxW);
            neededH += tpHl.height;
            if (tpHl.didExceedMaxLines) overflowed = true;
          }

          if (bodyRaw.isNotEmpty) {
            final tpBd = TextPainter(
              text: TextSpan(
                text: bodyRaw,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: tryBd,
                  fontWeight: hlRaw.isEmpty ? FontWeight.w700 : FontWeight.w600,
                  height: 1.42,
                ),
              ),
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
              maxLines: hlRaw.isEmpty ? 8 : 6,
            )..layout(maxWidth: maxW);
            neededH += tpBd.height;
            if (tpBd.didExceedMaxLines) overflowed = true;
          }

          neededH += trySecGap;

          chosenHlSize = tryHl;
          chosenBdSize = tryBd;
          chosenSectionGap = trySecGap;

          if (!overflowed && neededH <= availH) {
            break;
          }
        }

        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (hlRaw.isNotEmpty)
                Text(
                  hlRaw,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: chosenHlSize,
                    fontWeight: FontWeight.w700,
                    color: kAhlyGoldLight,
                    height: 1.32,
                    shadows: const <Shadow>[
                      Shadow(
                        color: Color.fromARGB(195, 0, 0, 0),
                        offset: Offset(2, 2),
                        blurRadius: 3,
                      ),
                    ],
                  ),
                ),
              if (hlRaw.isNotEmpty && bodyRaw.isNotEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: chosenSectionGap / 2),
                  child: Container(
                    width: 290,
                    height: 2,
                    color: const Color.fromARGB(125, 212, 175, 55),
                  ),
                ),
              if (bodyRaw.isNotEmpty)
                Text(
                  bodyRaw,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  maxLines: hlRaw.isEmpty ? 8 : 6,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: chosenBdSize,
                    fontWeight:
                        hlRaw.isEmpty ? FontWeight.w700 : FontWeight.w600,
                    color: const Color.fromARGB(250, 255, 255, 255),
                    height: 1.42,
                    shadows: const <Shadow>[
                      Shadow(
                        color: Color.fromARGB(195, 0, 0, 0),
                        offset: Offset(2, 2),
                        blurRadius: 3,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _StudioBackdropPainter extends CustomPainter {
  final bool isVideoPlaceholder;

  _StudioBackdropPainter({this.isVideoPlaceholder = false});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color(0xFF5F0A0E),
          Color(0xFF280D10),
          Color(0xFF121212),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    final center = Offset(
      size.width / 2,
      isVideoPlaceholder ? size.height * 0.5 : size.height * 0.34,
    );
    const radii = <double>[180, 270, 360];
    const alphas = <int>[30, 18, 12];
    for (int i = 0; i < radii.length; i++) {
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Color.fromARGB(alphas[i], 212, 175, 55);
      canvas.drawCircle(center, radii[i], ringPaint);
    }

    if (isVideoPlaceholder) {
      // Subtle centered Play icon emblem
      final circlePaint = Paint()
        ..color = const Color.fromARGB(160, 158, 11, 15)
        ..style = PaintingStyle.fill;
      final strokePaint = Paint()
        ..color = kAhlyGoldLight
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4;
      canvas.drawCircle(center, 74, circlePaint);
      canvas.drawCircle(center, 74, strokePaint);
      final tri = Path()
        ..moveTo(center.dx - 22, center.dy - 30)
        ..lineTo(center.dx + 34, center.dy)
        ..lineTo(center.dx - 22, center.dy + 30)
        ..close();
      canvas.drawPath(tri, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _StudioBackdropPainter oldDelegate) =>
      oldDelegate.isVideoPlaceholder != isVideoPlaceholder;
}

class _GoldenFramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const double inset = 30.0;
    const double corner = 26.0;

    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..color = const Color.fromARGB(215, 212, 175, 55);

    canvas.drawRect(
      Rect.fromLTRB(inset, inset, size.width - inset, size.height - inset),
      borderPaint,
    );

    final cornerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.square
      ..color = kAhlyGoldLight;

    canvas.drawPath(
      Path()
        ..moveTo(inset, inset + corner)
        ..lineTo(inset, inset)
        ..lineTo(inset + corner, inset),
      cornerPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(size.width - inset - corner, inset)
        ..lineTo(size.width - inset, inset)
        ..lineTo(size.width - inset, inset + corner),
      cornerPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(inset, size.height - inset - corner)
        ..lineTo(inset, size.height - inset)
        ..lineTo(inset + corner, size.height - inset),
      cornerPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(size.width - inset - corner, size.height - inset)
        ..lineTo(size.width - inset, size.height - inset)
        ..lineTo(size.width - inset, size.height - inset - corner),
      cornerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _QuoteMarksPainter extends CustomPainter {
  final bool hasSpeaker;

  _QuoteMarksPainter({required this.hasSpeaker});

  void _drawPair(Canvas canvas, double x, double y, {required bool closing}) {
    const double r = 11.5;
    const double spacing = 30.0;
    final paint = Paint()
      ..style = PaintingStyle.fill
      ..color = const Color.fromARGB(215, 212, 175, 55);

    for (int i = 0; i < 2; i++) {
      final double cx = x + i * spacing;
      final double cy = y;
      canvas.drawCircle(Offset(cx, cy), r, paint);
      final path = Path();
      if (!closing) {
        path
          ..moveTo(cx + r * 0.2, cy + r * 0.4)
          ..lineTo(cx + r * 1.0, cy)
          ..lineTo(cx + r * 0.5, cy + r * 2.2)
          ..lineTo(cx - r * 0.4, cy + r * 2.0)
          ..close();
      } else {
        path
          ..moveTo(cx - r * 0.2, cy - r * 0.4)
          ..lineTo(cx - r * 1.0, cy)
          ..lineTo(cx - r * 0.5, cy - r * 2.2)
          ..lineTo(cx + r * 0.4, cy - r * 2.0)
          ..close();
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double topY = hasSpeaker ? 48.0 : 36.0;
    _drawPair(canvas, size.width - 72.0, topY, closing: false);
    _drawPair(canvas, 38.0, size.height - 38.0, closing: true);
  }

  @override
  bool shouldRepaint(covariant _QuoteMarksPainter oldDelegate) =>
      oldDelegate.hasSpeaker != hasSpeaker;
}
