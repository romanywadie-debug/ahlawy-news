import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../models/news_models.dart';
import '../services/export_service.dart';
import '../services/storage_service.dart';
import '../widgets/news_card_canvas.dart';

class StudioScreen extends StatefulWidget {
  const StudioScreen({super.key});

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen>
    with TickerProviderStateMixin {
  final StorageService _storage = StorageService();
  final ImagePicker _picker = ImagePicker();
  final GlobalKey _photoBoundaryKey = GlobalKey();
  final GlobalKey _videoOverlayBoundaryKey = GlobalKey();

  late final TabController _photoTabController;
  late final TabController _videoTabController;

  // Mode: false = Photo News Card, true = Branded Video Frame
  bool _isVideoMode = false;

  // Photo Card Text Controllers
  final TextEditingController _badgeCtrl = TextEditingController();
  final TextEditingController _highlightCtrl = TextEditingController();
  final TextEditingController _bodyCtrl = TextEditingController();
  final TextEditingController _speakerNameCtrl = TextEditingController();
  final TextEditingController _speakerRoleCtrl = TextEditingController();

  // Video Frame Text Controllers
  final TextEditingController _vidBadgeCtrl = TextEditingController();
  final TextEditingController _vidHighlightCtrl = TextEditingController();
  final TextEditingController _vidBodyCtrl = TextEditingController();
  final TextEditingController _vidSpeakerNameCtrl = TextEditingController();
  final TextEditingController _vidSpeakerRoleCtrl = TextEditingController();

  // Shared Brand Controller
  final TextEditingController _footerCtrl = TextEditingController();

  NewsCardData _card = const NewsCardData();
  VideoFrameData _video = const VideoFrameData();
  BrandSettings _settings = const BrandSettings();
  List<SpeakerProfile> _speakers = <SpeakerProfile>[];
  String _selectedSpeakerName = '';

  VideoPlayerController? _videoController;
  bool _isBusy = false;
  bool _previewExpanded = false;
  final ValueNotifier<double> _exportProgress = ValueNotifier<double>(0.0);

  // Gesture state for Photo Card Pinch-to-Zoom & Drag-to-Pan
  double _gestureStartZoom = 1.0;
  double _gestureStartOffsetX = 0.0;
  double _gestureStartOffsetY = 0.0;
  Offset _gestureStartFocal = Offset.zero;

  @override
  void initState() {
    super.initState();
    _photoTabController = TabController(length: 3, vsync: this);
    _videoTabController = TabController(length: 3, vsync: this);
    _syncPhotoControllers();
    _syncVideoControllers();
    _loadPersistedData();
  }

  @override
  void dispose() {
    _videoController?.dispose();
    _photoTabController.dispose();
    _videoTabController.dispose();
    _badgeCtrl.dispose();
    _highlightCtrl.dispose();
    _bodyCtrl.dispose();
    _speakerNameCtrl.dispose();
    _speakerRoleCtrl.dispose();
    _vidBadgeCtrl.dispose();
    _vidHighlightCtrl.dispose();
    _vidBodyCtrl.dispose();
    _vidSpeakerNameCtrl.dispose();
    _vidSpeakerRoleCtrl.dispose();
    _footerCtrl.dispose();
    _exportProgress.dispose();
    super.dispose();
  }

  Future<void> _loadPersistedData() async {
    final loadedSettings = await _storage.loadSettings();
    final loadedSpeakers = await _storage.loadSpeakers();
    if (!mounted) return;
    setState(() {
      _settings = loadedSettings;
      _speakers = loadedSpeakers;
      _footerCtrl.text = loadedSettings.footerText;
      if (_speakers.isNotEmpty) {
        final first = _speakers.first;
        _selectedSpeakerName = first.name;
        _card = _card.copyWith(
          speakerName: first.name,
          speakerRole: first.role,
          photo: first.photo,
        );
        _speakerNameCtrl.text = first.name;
        _speakerRoleCtrl.text = first.role;
      }
    });
  }

  void _syncPhotoControllers() {
    _badgeCtrl.text = _card.topBadge;
    _highlightCtrl.text = _card.highlightText;
    _bodyCtrl.text = _card.bodyText;
    _speakerNameCtrl.text = _card.speakerName;
    _speakerRoleCtrl.text = _card.speakerRole;
  }

  void _syncVideoControllers() {
    _vidBadgeCtrl.text = _video.topBadge;
    _vidHighlightCtrl.text = _video.highlightText;
    _vidBodyCtrl.text = _video.bodyText;
    _vidSpeakerNameCtrl.text = _video.speakerName;
    _vidSpeakerRoleCtrl.text = _video.speakerRole;
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w600),
        ),
        backgroundColor: isError ? kAhlyRed : const Color(0xFF1E8E3E),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _pasteInto(
    TextEditingController ctrl,
    void Function(String) onUpdated, {
    bool singleLine = false,
  }) async {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = clip?.text ?? '';
    if (raw.trim().isEmpty) {
      _showSnack('الحافظة فارغة', isError: true);
      return;
    }
    final cleaned = singleLine
        ? raw.replaceAll(RegExp(r'[\r\n]+'), ' ').trim()
        : raw.trim();
    ctrl.text = cleaned;
    ctrl.selection = TextSelection.collapsed(offset: cleaned.length);
    onUpdated(cleaned);
    _showSnack('تم اللصق بنجاح');
  }

  // ---------------------------------------------------------------------------
  // PHOTO & BRAND PICKERS
  // ---------------------------------------------------------------------------
  Future<void> _pickSubjectPhoto() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2400,
        imageQuality: 95,
      );
      if (picked == null) return;
      final savedPath =
          await _storage.copyImageToAppStorage(picked.path, 'subject');
      setState(() {
        _card = _card.copyWith(
          photo: PhotoFrame(path: savedPath, zoom: 1.0, offsetX: 0, offsetY: 0),
        );
      });
    } catch (e) {
      _showSnack('تعذر اختيار الصورة: $e', isError: true);
    }
  }

  Future<void> _pickLogo() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
      );
      if (picked == null) return;
      final savedPath =
          await _storage.copyImageToAppStorage(picked.path, 'logo');
      final updated = _settings.copyWith(logoPath: savedPath);
      await _storage.saveSettings(updated);
      setState(() => _settings = updated);
      _showSnack('تم حفظ لوجو الصفحة');
    } catch (e) {
      _showSnack('تعذر اختيار اللوجو: $e', isError: true);
    }
  }

  Future<void> _clearLogo() async {
    final updated = _settings.copyWith(logoPath: '');
    await _storage.saveSettings(updated);
    setState(() => _settings = updated);
    _showSnack('تمت إزالة اللوجو');
  }

  // ---------------------------------------------------------------------------
  // VIDEO PICKER & LIVE PREVIEW CONTROLS
  // ---------------------------------------------------------------------------
  Future<void> _pickVideo() async {
    try {
      final picked = await _picker.pickVideo(source: ImageSource.gallery);
      if (picked == null) return;

      final oldCtrl = _videoController;
      final newCtrl = VideoPlayerController.file(File(picked.path));
      await newCtrl.initialize();
      await newCtrl.setLooping(true);
      await newCtrl.setPlaybackSpeed(_video.speed);
      await newCtrl.setVolume(_video.muteAudio ? 0.0 : 1.0);
      await newCtrl.play();

      if (!mounted) {
        await newCtrl.dispose();
        return;
      }

      setState(() {
        _videoController = newCtrl;
        _video = _video.copyWith(videoPath: picked.path);
      });
      await oldCtrl?.dispose();
    } catch (e) {
      _showSnack('تعذر فتح الفيديو: $e', isError: true);
    }
  }

  Future<void> _toggleVideoPlayPause() async {
    final ctrl = _videoController;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (ctrl.value.isPlaying) {
      await ctrl.pause();
    } else {
      await ctrl.play();
    }
    if (mounted) setState(() {});
  }

  Future<void> _setVideoSpeed(double speed) async {
    setState(() => _video = _video.copyWith(speed: speed));
    final ctrl = _videoController;
    if (ctrl != null && ctrl.value.isInitialized) {
      await ctrl.setPlaybackSpeed(speed);
    }
  }

  Future<void> _setVideoMute(bool muted) async {
    setState(() => _video = _video.copyWith(muteAudio: muted));
    final ctrl = _videoController;
    if (ctrl != null && ctrl.value.isInitialized) {
      await ctrl.setVolume(muted ? 0.0 : 1.0);
    }
  }

  void _switchMode(bool videoMode) {
    if (_isVideoMode == videoMode) return;
    if (!videoMode) {
      _videoController?.pause();
    }
    setState(() => _isVideoMode = videoMode);
  }

  // ---------------------------------------------------------------------------
  // SPEAKERS ARCHIVE
  // ---------------------------------------------------------------------------
  void _selectSpeaker(SpeakerProfile sp) {
    setState(() {
      _selectedSpeakerName = sp.name;
      _card = _card.copyWith(
        speakerName: sp.name,
        speakerRole: sp.role,
        photo: sp.photo,
      );
      _speakerNameCtrl.text = sp.name;
      _speakerRoleCtrl.text = sp.role;
    });
  }

  Future<void> _saveCurrentSpeaker() async {
    final name = _card.speakerName.trim();
    if (name.isEmpty) {
      _showSnack('اكتب اسم المتحدث أولاً قبل الحفظ في الأرشيف', isError: true);
      return;
    }
    final profile = SpeakerProfile(
      name: name,
      role: _card.speakerRole.trim(),
      photo: _card.photo,
    );
    final updated = List<SpeakerProfile>.from(_speakers);
    final idx = updated.indexWhere((s) => s.name == name);
    if (idx >= 0) {
      updated[idx] = profile;
    } else {
      updated.insert(0, profile);
    }
    await _storage.saveSpeakers(updated);
    setState(() {
      _speakers = updated;
      _selectedSpeakerName = name;
    });
    _showSnack('تم حفظ "$name" في أرشيف الشخصيات');
  }

  Future<void> _deleteSelectedSpeaker() async {
    if (_selectedSpeakerName.isEmpty) return;
    if (_speakers.length <= 1) {
      _showSnack('يجب الإبقاء على شخصية واحدة على الأقل في الأرشيف', isError: true);
      return;
    }
    final updated =
        _speakers.where((s) => s.name != _selectedSpeakerName).toList();
    await _storage.saveSpeakers(updated);
    setState(() {
      _speakers = updated;
      _selectedSpeakerName = updated.isNotEmpty ? updated.first.name : '';
    });
    _showSnack('تم حذف الشخصية من الأرشيف');
  }

  void _startBlankNews() {
    setState(() {
      _selectedSpeakerName = '';
      _card = const NewsCardData(
        topBadge: 'عاجل',
        speakerName: '',
        speakerRole: '',
        photo: PhotoFrame(),
        highlightText: '',
        bodyText: '',
        showQuoteMarks: false,
      );
      _syncPhotoControllers();
    });
    _showSnack('تم تجهيز كارت خبر جديد');
  }

  // ---------------------------------------------------------------------------
  // EXPORT (PHOTO PNG OR VIDEO MP4)
  // ---------------------------------------------------------------------------
  Future<void> _onSavePressed() async {
    if (_isVideoMode) {
      await _exportVideo(shareAfter: false);
    } else {
      await _savePhotoToGallery();
    }
  }

  Future<void> _onSharePressed() async {
    if (_isVideoMode) {
      await _exportVideo(shareAfter: true);
    } else {
      await _sharePhoto();
    }
  }

  Future<void> _savePhotoToGallery() async {
    if (_isBusy) return;
    FocusScope.of(context).unfocus();
    setState(() => _isBusy = true);
    try {
      final tag = _card.speakerName.trim().isNotEmpty
          ? _card.speakerName.trim()
          : _card.topBadge.trim();
      await ExportService.saveCardToGallery(_photoBoundaryKey, tag);
      _showSnack('تم حفظ الكارت في المعرض بدقة 1080×1350');
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _sharePhoto() async {
    if (_isBusy) return;
    FocusScope.of(context).unfocus();
    setState(() => _isBusy = true);
    try {
      final tag = _card.speakerName.trim().isNotEmpty
          ? _card.speakerName.trim()
          : _card.topBadge.trim();
      await ExportService.shareCard(_photoBoundaryKey, tag);
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _exportVideo({required bool shareAfter}) async {
    if (_isBusy) return;
    if (_video.videoPath.isEmpty || !File(_video.videoPath).existsSync()) {
      _showSnack('اختار فيديو من المعرض الأول', isError: true);
      return;
    }

    FocusScope.of(context).unfocus();
    await _videoController?.pause();
    _exportProgress.value = 0.02;
    setState(() => _isBusy = true);

    bool dialogOpen = true;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) {
        return PopScope(
          canPop: false,
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(
              shareAfter ? 'تجهيز الفيديو للمشاركة' : 'جاري حفظ الفيديو (MP4)',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: kAhlyRed,
              ),
            ),
            content: ValueListenableBuilder<double>(
              valueListenable: _exportProgress,
              builder: (_, double pct, __) {
                final int pctInt = (pct * 100).round().clamp(0, 100);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: pct > 0.03 ? pct : null,
                        minHeight: 10,
                        backgroundColor: kUiBorder,
                        color: kAhlyRed,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '$pctInt% • مقاس فيسبوك 1080×1350',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: kUiText,
                      ),
                    ),
                  ],
                );
              },
            ),
            actionsAlignment: MainAxisAlignment.center,
            actions: <Widget>[
              TextButton(
                onPressed: () {
                  ExportService.cancelVideoExport();
                },
                child: const Text(
                  'إلغاء',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w700,
                    color: kAhlyRed,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ).then((_) => dialogOpen = false);

    try {
      if (shareAfter) {
        await ExportService.shareVideo(
          inputVideoPath: _video.videoPath,
          overlayBoundaryKey: _videoOverlayBoundaryKey,
          speed: _video.speed,
          blackAndWhite: _video.blackAndWhite,
          muteAudio: _video.muteAudio,
          onProgress: (p) => _exportProgress.value = p,
        );
      } else {
        await ExportService.saveVideoToGallery(
          inputVideoPath: _video.videoPath,
          overlayBoundaryKey: _videoOverlayBoundaryKey,
          speed: _video.speed,
          blackAndWhite: _video.blackAndWhite,
          muteAudio: _video.muteAudio,
          onProgress: (p) => _exportProgress.value = p,
        );
      }
      if (dialogOpen && mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        dialogOpen = false;
      }
      if (!shareAfter) {
        _showSnack('تم حفظ الفيديو في المعرض داخل ألبوم Ahlawy');
      }
    } catch (e) {
      if (dialogOpen && mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        dialogOpen = false;
      }
      final msg = e.toString().replaceFirst('Exception: ', '');
      if (!msg.contains('إلغاء')) {
        _showSnack(msg, isError: true);
      } else {
        _showSnack('تم إلغاء تصدير الفيديو', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  // ---------------------------------------------------------------------------
  // BUILD UI
  // ---------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final screenH = MediaQuery.of(context).size.height;
    final double previewH = _previewExpanded
        ? (screenH * 0.62).clamp(300.0, 600.0)
        : (screenH * 0.35).clamp(210.0, 325.0);

    return Scaffold(
      backgroundColor: kUiBg,
      appBar: AppBar(
        backgroundColor: kUiPanel,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: kUiBorder),
        ),
        titleSpacing: 10,
        title: Row(
          children: <Widget>[
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: kAhlyRed,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: kAhlyGold, width: 1.5),
              ),
              child: Icon(
                _isVideoMode ? Icons.movie_creation_rounded : Icons.campaign_rounded,
                color: kAhlyGoldLight,
                size: 18,
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'أهلاوي',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: kAhlyRed,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'مشاركة فورية',
            onPressed: _isBusy ? null : _onSharePressed,
            icon: const Icon(Icons.share_rounded, color: kUiText),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 10, right: 4, top: 8, bottom: 8),
            child: FilledButton.icon(
              onPressed: _isBusy ? null : _onSavePressed,
              style: FilledButton.styleFrom(
                backgroundColor: kAhlyRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              icon: _isBusy
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      _isVideoMode
                          ? Icons.video_file_rounded
                          : Icons.download_rounded,
                      size: 17,
                    ),
              label: Text(
                _isVideoMode ? 'حفظ فيديو' : 'حفظ',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          // Top Mode Switcher: كارت صورة  |  فريم فيديو
          Container(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: kUiPanel,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kUiBorder),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: _modeSwitchButton(
                    active: !_isVideoMode,
                    icon: Icons.photo_rounded,
                    label: 'كارت صورة',
                    onTap: () => _switchMode(false),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _modeSwitchButton(
                    active: _isVideoMode,
                    icon: Icons.videocam_rounded,
                    label: 'فريم فيديو',
                    onTap: () => _switchMode(true),
                  ),
                ),
              ],
            ),
          ),

          // Live Preview Area
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            height: previewH,
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 6),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFE7EAEF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: kUiBorder),
            ),
            child: _isVideoMode
                ? _buildVideoPreviewArea()
                : _buildPhotoPreviewArea(),
          ),

          // Inner Editor Tabs
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            decoration: BoxDecoration(
              color: kUiPanel,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kUiBorder),
            ),
            child: TabBar(
              controller:
                  _isVideoMode ? _videoTabController : _photoTabController,
              indicator: BoxDecoration(
                color: kAhlyRed,
                borderRadius: BorderRadius.circular(10),
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              indicatorPadding: const EdgeInsets.all(4),
              dividerColor: Colors.transparent,
              labelColor: Colors.white,
              unselectedLabelColor: kUiSubtext,
              labelStyle: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
              tabs: _isVideoMode
                  ? const <Widget>[
                      Tab(height: 38, text: 'الفيديو والمؤثرات'),
                      Tab(height: 38, text: 'النص والشارة'),
                      Tab(height: 38, text: 'الهوية'),
                    ]
                  : const <Widget>[
                      Tab(height: 38, text: 'النص والشارة'),
                      Tab(height: 38, text: 'المتحدث والصورة'),
                      Tab(height: 38, text: 'الهوية'),
                    ],
            ),
          ),

          // Scrollable Editor Body
          Expanded(
            child: _isVideoMode
                ? TabBarView(
                    controller: _videoTabController,
                    children: <Widget>[
                      _buildVideoEffectsTab(),
                      _buildVideoTextTab(),
                      _buildBrandingTab(),
                    ],
                  )
                : TabBarView(
                    controller: _photoTabController,
                    children: <Widget>[
                      _buildPhotoContentTab(),
                      _buildSpeakerAndPhotoTab(),
                      _buildBrandingTab(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _modeSwitchButton({
    required bool active,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: active ? kAhlyRed : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(
                icon,
                size: 17,
                color: active ? kAhlyGoldLight : kUiSubtext,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.white : kUiSubtext,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPhotoPreviewArea() {
    return Stack(
      children: <Widget>[
        Center(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) {
              final double scale = (box.maxWidth / kCardCanvasW <
                      box.maxHeight / kCardCanvasH)
                  ? box.maxWidth / kCardCanvasW
                  : box.maxHeight / kCardCanvasH;
              return GestureDetector(
                onScaleStart: (ScaleStartDetails details) {
                  _gestureStartZoom = _card.photo.zoom;
                  _gestureStartOffsetX = _card.photo.offsetX;
                  _gestureStartOffsetY = _card.photo.offsetY;
                  _gestureStartFocal = details.focalPoint;
                },
                onScaleUpdate: (ScaleUpdateDetails details) {
                  if (_card.photo.path.isEmpty) return;
                  final safeScale = scale > 0.01 ? scale : 0.25;
                  final delta =
                      (details.focalPoint - _gestureStartFocal) / safeScale;
                  setState(() {
                    _card = _card.copyWith(
                      photo: _card.photo.copyWith(
                        zoom: (_gestureStartZoom * details.scale).clamp(0.5, 2.5),
                        offsetX:
                            (_gestureStartOffsetX + delta.dx).clamp(-450.0, 450.0),
                        offsetY:
                            (_gestureStartOffsetY + delta.dy).clamp(-450.0, 450.0),
                      ),
                    );
                  });
                },
                child: _framedPreviewShell(
                  RepaintBoundary(
                    key: _photoBoundaryKey,
                    child: NewsCardCanvas(data: _card, settings: _settings),
                  ),
                ),
              );
            },
          ),
        ),
        _expandPreviewChip(),
        Positioned(
          bottom: 2,
          left: 2,
          child: _floatingPreviewAction(
            icon: Icons.add_photo_alternate_rounded,
            label: 'صورة',
            onTap: _pickSubjectPhoto,
          ),
        ),
      ],
    );
  }

  Widget _buildVideoPreviewArea() {
    final bool hasVideo =
        _videoController != null && _videoController!.value.isInitialized;
    final bool isPlaying = hasVideo && _videoController!.value.isPlaying;

    return Stack(
      children: <Widget>[
        Center(
          child: GestureDetector(
            onTap: hasVideo ? _toggleVideoPlayPause : _pickVideo,
            child: _framedPreviewShell(
              VideoFrameCanvas(
                data: _video,
                settings: _settings,
                controller: _videoController,
                overlayBoundaryKey: _videoOverlayBoundaryKey,
              ),
            ),
          ),
        ),
        _expandPreviewChip(),
        Positioned(
          bottom: 2,
          left: 2,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _floatingPreviewAction(
                icon: Icons.video_library_rounded,
                label: 'فيديو',
                onTap: _pickVideo,
              ),
              if (hasVideo) ...<Widget>[
                const SizedBox(width: 6),
                _floatingPreviewAction(
                  icon: isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  label: isPlaying ? 'إيقاف' : 'تشغيل',
                  color: const Color(0xFF1E8E3E),
                  onTap: _toggleVideoPlayPause,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _framedPreviewShell(Widget child) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color.fromARGB(55, 0, 0, 0),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: FittedBox(fit: BoxFit.contain, child: child),
      ),
    );
  }

  Widget _expandPreviewChip() {
    return Positioned(
      top: 2,
      left: 2,
      child: Material(
        color: const Color.fromARGB(225, 255, 255, 255),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _previewExpanded = !_previewExpanded),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  _previewExpanded
                      ? Icons.close_fullscreen_rounded
                      : Icons.open_in_full_rounded,
                  size: 14,
                  color: kAhlyRed,
                ),
                const SizedBox(width: 4),
                Text(
                  _previewExpanded ? 'تصغير' : 'تكبير',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: kUiText,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _floatingPreviewAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color color = kAhlyRed,
  }) {
    return Material(
      color: color.withAlpha(235),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 15, color: Colors.white),
              const SizedBox(width: 4),
              Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // VIDEO MODE — TAB 1: VIDEO PICK, SPEED, B&W & MUTE
  // ---------------------------------------------------------------------------
  Widget _buildVideoEffectsTab() {
    final bool hasVideo =
        _videoController != null && _videoController!.value.isInitialized;
    final Duration dur =
        hasVideo ? _videoController!.value.duration : Duration.zero;
    final String durText = hasVideo
        ? '${(dur.inMilliseconds / 1000.0 / _video.speed).toStringAsFixed(1)} ثانية بعد السرعة'
        : 'مقاس فيسبوك 4:5 (1080×1350) — الفيديو يظهر كاملاً بالعرض بدون قص';

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
      children: <Widget>[
        _sectionCard(
          title: 'اختيار الفيديو',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              FilledButton.icon(
                onPressed: _pickVideo,
                style: FilledButton.styleFrom(
                  backgroundColor: kAhlyRed,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.video_library_rounded, size: 20),
                label: Text(
                  hasVideo ? 'تغيير الفيديو من المعرض' : 'اختيار فيديو من المعرض',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                durText,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: kUiSubtext,
                ),
              ),
            ],
          ),
        ),
        _sectionCard(
          title: 'سرعة الفيديو',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: kVideoSpeedPresets.map((double spd) {
              final bool selected = (_video.speed - spd).abs() < 0.01;
              final String label = spd == 1.0
                  ? '1.0x عادي'
                  : (spd < 1.0 ? '${spd}x بطيء' : '${spd}x سريع');
              return ChoiceChip(
                label: Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : kUiText,
                  ),
                ),
                selected: selected,
                selectedColor: kAhlyRed,
                backgroundColor: const Color(0xFFECEEF2),
                side: BorderSide.none,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                onSelected: (_) => _setVideoSpeed(spd),
              );
            }).toList(),
          ),
        ),
        _sectionCard(
          title: 'الألوان والصوت',
          child: Column(
            children: <Widget>[
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                activeColor: kAhlyRed,
                secondary: const Icon(Icons.contrast_rounded, color: kUiText),
                title: const Text(
                  'تحويل الفيديو لأبيض وأسود (B&W)',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: kUiText,
                  ),
                ),
                subtitle: const Text(
                  'يبقى الفريم الذهبي واللوجو بالألوان',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: kUiSubtext,
                  ),
                ),
                value: _video.blackAndWhite,
                onChanged: (val) =>
                    setState(() => _video = _video.copyWith(blackAndWhite: val)),
              ),
              const Divider(height: 12, color: kUiBorder),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                activeColor: kAhlyRed,
                secondary: Icon(
                  _video.muteAudio
                      ? Icons.volume_off_rounded
                      : Icons.volume_up_rounded,
                  color: _video.muteAudio ? kAhlyRed : const Color(0xFF1E8E3E),
                ),
                title: const Text(
                  'كتم صوت الفيديو الأصلي',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: kUiText,
                  ),
                ),
                value: _video.muteAudio,
                onChanged: _setVideoMute,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // VIDEO MODE — TAB 2: TEXT, BADGE & OPTIONAL SPEAKER
  // ---------------------------------------------------------------------------
  Widget _buildVideoTextTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
      children: <Widget>[
        _sectionCard(
          title: 'الشارة العلوية (Badge)',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <String>['فيديو', ...kNewsBadgePresets]
                    .map((String preset) {
                  final bool selected = _video.topBadge.trim() == preset;
                  return ChoiceChip(
                    label: Text(
                      preset,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : kUiText,
                      ),
                    ),
                    selected: selected,
                    selectedColor: kAhlyRed,
                    backgroundColor: const Color(0xFFECEEF2),
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    onSelected: (_) {
                      setState(() {
                        _video = _video.copyWith(
                          topBadge: preset,
                          showQuoteMarks: preset == 'تصريح',
                        );
                        _vidBadgeCtrl.text = preset;
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _vidBadgeCtrl,
                decoration: _inputDecoration('أو اكتب نص شارة مخصص...'),
                onChanged: (v) =>
                    setState(() => _video = _video.copyWith(topBadge: v)),
              ),
            ],
          ),
        ),
        _sectionCard(
          title: 'النص أسفل الفيديو',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                activeColor: kAhlyRed,
                title: const Text(
                  'إظهار علامات التنصيص الذهبية (“ ”)',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: kUiText,
                  ),
                ),
                value: _video.showQuoteMarks,
                onChanged: (val) => setState(
                    () => _video = _video.copyWith(showQuoteMarks: val)),
              ),
              _fieldHeaderWithPaste(
                label: 'العنوان الذهبي المميز (اختياري)',
                onPaste: () => _pasteInto(
                  _vidHighlightCtrl,
                  (v) => setState(
                      () => _video = _video.copyWith(highlightText: v)),
                  singleLine: true,
                ),
                onClear: () {
                  _vidHighlightCtrl.clear();
                  setState(() => _video = _video.copyWith(highlightText: ''));
                },
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _vidHighlightCtrl,
                decoration: _inputDecoration('عنوان ذهبي مختصر للفيديو...'),
                onChanged: (v) =>
                    setState(() => _video = _video.copyWith(highlightText: v)),
              ),
              const SizedBox(height: 12),
              _fieldHeaderWithPaste(
                label: 'التعليق أو الخبر أسفل الفيديو',
                onPaste: () => _pasteInto(
                  _vidBodyCtrl,
                  (v) => setState(() => _video = _video.copyWith(bodyText: v)),
                ),
                onClear: () {
                  _vidBodyCtrl.clear();
                  setState(() => _video = _video.copyWith(bodyText: ''));
                },
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _vidBodyCtrl,
                minLines: 2,
                maxLines: 5,
                decoration: _inputDecoration('اكتب أو الصق النص هنا...'),
                onChanged: (v) =>
                    setState(() => _video = _video.copyWith(bodyText: v)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _vidSpeakerNameCtrl,
                decoration:
                    _inputDecoration('اسم المتحدث (اختياري — اتركه فارغاً)'),
                onChanged: (v) =>
                    setState(() => _video = _video.copyWith(speakerName: v)),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _vidSpeakerRoleCtrl,
                decoration: _inputDecoration('الصفة أو البرنامج (اختياري)'),
                onChanged: (v) =>
                    setState(() => _video = _video.copyWith(speakerRole: v)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // PHOTO MODE — TAB 1: BADGE, HIGHLIGHT & BODY TEXT
  // ---------------------------------------------------------------------------
  Widget _buildPhotoContentTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
      children: <Widget>[
        _sectionCard(
          title: 'الشارة العلوية (Badge)',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: kNewsBadgePresets.map((String preset) {
                  final bool selected = _card.topBadge.trim() == preset;
                  return ChoiceChip(
                    label: Text(
                      preset,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : kUiText,
                      ),
                    ),
                    selected: selected,
                    selectedColor: kAhlyRed,
                    backgroundColor: const Color(0xFFECEEF2),
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    onSelected: (_) {
                      setState(() {
                        _card = _card.copyWith(
                          topBadge: preset,
                          showQuoteMarks: preset == 'تصريح',
                        );
                        _badgeCtrl.text = preset;
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _badgeCtrl,
                decoration: _inputDecoration('أو اكتب نص شارة مخصص...'),
                onChanged: (v) =>
                    setState(() => _card = _card.copyWith(topBadge: v)),
              ),
            ],
          ),
        ),
        _sectionCard(
          title: 'محتوى الخبر أو التصريح',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                activeColor: kAhlyRed,
                title: const Text(
                  'إظهار علامات التنصيص الذهبية (“ ”)',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: kUiText,
                  ),
                ),
                value: _card.showQuoteMarks,
                onChanged: (val) =>
                    setState(() => _card = _card.copyWith(showQuoteMarks: val)),
              ),
              const SizedBox(height: 4),
              _fieldHeaderWithPaste(
                label: 'العنوان الذهبي المميز (اختياري)',
                onPaste: () => _pasteInto(
                  _highlightCtrl,
                  (v) => setState(
                      () => _card = _card.copyWith(highlightText: v)),
                  singleLine: true,
                ),
                onClear: () {
                  _highlightCtrl.clear();
                  setState(() => _card = _card.copyWith(highlightText: ''));
                },
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _highlightCtrl,
                decoration: _inputDecoration('مثال: الأهلي لا يعرف المستحيل...'),
                onChanged: (v) =>
                    setState(() => _card = _card.copyWith(highlightText: v)),
              ),
              const SizedBox(height: 12),
              _fieldHeaderWithPaste(
                label: 'النص الأساسي للتصريح أو الخبر',
                onPaste: () => _pasteInto(
                  _bodyCtrl,
                  (v) => setState(() => _card = _card.copyWith(bodyText: v)),
                ),
                onClear: () {
                  _bodyCtrl.clear();
                  setState(() => _card = _card.copyWith(bodyText: ''));
                },
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _bodyCtrl,
                minLines: 3,
                maxLines: 6,
                decoration: _inputDecoration('اكتب أو الصق النص هنا...'),
                onChanged: (v) =>
                    setState(() => _card = _card.copyWith(bodyText: v)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // PHOTO MODE — TAB 2: SPEAKERS ARCHIVE & PHOTO FRAMING
  // ---------------------------------------------------------------------------
  Widget _buildSpeakerAndPhotoTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
      children: <Widget>[
        _sectionCard(
          title: 'أرشيف الشخصيات المحفوظة',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (_speakers.isNotEmpty)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _speakers.map((SpeakerProfile sp) {
                      final bool selected = sp.name == _selectedSpeakerName;
                      return Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: ChoiceChip(
                          avatar: (sp.photo.path.isNotEmpty &&
                                  File(sp.photo.path).existsSync())
                              ? CircleAvatar(
                                  backgroundImage:
                                      FileImage(File(sp.photo.path)),
                                )
                              : const Icon(Icons.person_rounded, size: 16),
                          label: Text(
                            sp.name,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: selected ? Colors.white : kUiText,
                            ),
                          ),
                          selected: selected,
                          selectedColor: kAhlyRed,
                          backgroundColor: const Color(0xFFECEEF2),
                          side: BorderSide.none,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          onSelected: (_) => _selectSpeaker(sp),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _saveCurrentSpeaker,
                      style: FilledButton.styleFrom(
                        backgroundColor: kAhlyGoldBtn,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.bookmark_add_rounded, size: 17),
                      label: const Text(
                        'حفظ بالأرشيف',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    onPressed: _startBlankNews,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF1A56DB),
                      side: const BorderSide(color: Color(0xFFBFDBFE)),
                      backgroundColor: const Color(0xFFEFF6FF),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'جديد',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'حذف الشخصية المحددة',
                    onPressed: _deleteSelectedSpeaker,
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFFFBEAEA),
                      foregroundColor: kAhlyRed,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _speakerNameCtrl,
                decoration: _inputDecoration(
                  'اسم المتحدث (اتركه فارغاً للأخبار العامة)',
                ),
                onChanged: (v) =>
                    setState(() => _card = _card.copyWith(speakerName: v)),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _speakerRoleCtrl,
                decoration: _inputDecoration('الصفة أو البرنامج (اختياري)'),
                onChanged: (v) =>
                    setState(() => _card = _card.copyWith(speakerRole: v)),
              ),
            ],
          ),
        ),
        _sectionCard(
          title: 'صورة الكارت والتحكم بالإطار',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Text(
                'يمكنك تحريك الصورة وتكبيرها مباشرة بإصبعيك فوق المعاينة، أو من هنا:',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11.5,
                  color: kUiSubtext,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _pickSubjectPhoto,
                      style: FilledButton.styleFrom(
                        backgroundColor: kAhlyRed,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.photo_library_rounded, size: 18),
                      label: const Text(
                        'اختيار صورة من المعرض',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () {
                      setState(() {
                        _card = _card.copyWith(
                          photo: _card.photo.copyWith(
                            zoom: 1.0,
                            offsetX: 0.0,
                            offsetY: 0.0,
                          ),
                        );
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kUiText,
                      side: const BorderSide(color: kUiBorder),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'إعادة ضبط',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildSliderRow(
                label: 'التكبير',
                value: _card.photo.zoom,
                min: 0.5,
                max: 2.5,
                valueLabel: '${_card.photo.zoom.toStringAsFixed(2)}x',
                onChanged: (v) => setState(
                  () => _card = _card.copyWith(
                    photo: _card.photo.copyWith(zoom: v),
                  ),
                ),
              ),
              _buildSliderRow(
                label: 'أفقي X',
                value: _card.photo.offsetX,
                min: -450,
                max: 450,
                valueLabel: _card.photo.offsetX.round().toString(),
                onChanged: (v) => setState(
                  () => _card = _card.copyWith(
                    photo: _card.photo.copyWith(offsetX: v),
                  ),
                ),
              ),
              _buildSliderRow(
                label: 'رأسي Y',
                value: _card.photo.offsetY,
                min: -450,
                max: 450,
                valueLabel: _card.photo.offsetY.round().toString(),
                onChanged: (v) => setState(
                  () => _card = _card.copyWith(
                    photo: _card.photo.copyWith(offsetY: v),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // SHARED BRANDING TAB (LOGO & FOOTER FOR BOTH PHOTO & VIDEO)
  // ---------------------------------------------------------------------------
  Widget _buildBrandingTab() {
    final bool hasLogo =
        _settings.logoPath.isNotEmpty && File(_settings.logoPath).existsSync();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
      children: <Widget>[
        _sectionCard(
          title: 'هوية الصفحة (مشتركة للصور والفيديو وتُحفظ تلقائياً)',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: kCardBgDark,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kAhlyGold, width: 1.5),
                    ),
                    child: hasLogo
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.file(
                              File(_settings.logoPath),
                              fit: BoxFit.contain,
                            ),
                          )
                        : const Icon(
                            Icons.shield_rounded,
                            color: kAhlyGoldLight,
                            size: 28,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _pickLogo,
                      style: FilledButton.styleFrom(
                        backgroundColor: kAhlyRed,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.upload_rounded, size: 18),
                      label: const Text(
                        'اختيار لوجو الصفحة',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (hasLogo) ...<Widget>[
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'إزالة اللوجو',
                      onPressed: _clearLogo,
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFFFBEAEA),
                        foregroundColor: kAhlyRed,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'نص التذييل أسفل الكارت والفيديو (اسم الصفحة / الهاشتاج)',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: kUiSubtext,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _footerCtrl,
                decoration: _inputDecoration('أهلاوي • تاريخ من ذهب'),
                onChanged: (v) {
                  final updated = _settings.copyWith(footerText: v);
                  setState(() => _settings = updated);
                  _storage.saveSettings(updated);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Center(
          child: Text(
            'Created by Romany Wadie',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: kUiSubtext,
              letterSpacing: 0.4,
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // REUSABLE UI HELPERS
  // ---------------------------------------------------------------------------
  Widget _sectionCard({required String title, required Widget child}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kUiPanel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kUiBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: kAhlyRed,
            ),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _fieldHeaderWithPaste({
    required String label,
    required VoidCallback onPaste,
    required VoidCallback onClear,
  }) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: kUiSubtext,
            ),
          ),
        ),
        TextButton.icon(
          onPressed: onPaste,
          style: TextButton.styleFrom(
            backgroundColor: const Color(0xFFE8F0FE),
            foregroundColor: const Color(0xFF1A56DB),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            minimumSize: const Size(0, 28),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          icon: const Icon(Icons.content_paste_rounded, size: 14),
          label: const Text(
            'لصق',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 6),
        TextButton(
          onPressed: onClear,
          style: TextButton.styleFrom(
            backgroundColor: const Color(0xFFFBEAEA),
            foregroundColor: kAhlyRed,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            minimumSize: const Size(0, 28),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: const Text(
            'مسح',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSliderRow({
    required String label,
    required double value,
    required double min,
    required double max,
    required String valueLabel,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: <Widget>[
        SizedBox(
          width: 58,
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: kUiSubtext,
            ),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: kAhlyGoldBtn,
              inactiveTrackColor: kUiBorder,
              thumbColor: kAhlyRed,
              trackHeight: 4,
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
        ),
        SizedBox(
          width: 46,
          child: Text(
            valueLabel,
            textAlign: TextAlign.left,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: kUiText,
            ),
          ),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 12.5,
        color: Color(0xFF9AA3B2),
      ),
      filled: true,
      fillColor: const Color(0xFFF8F9FB),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: kUiBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: kUiBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: kAhlyRed, width: 1.5),
      ),
    );
  }
}
