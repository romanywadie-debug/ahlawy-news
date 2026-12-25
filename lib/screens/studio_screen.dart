import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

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
    with SingleTickerProviderStateMixin {
  final StorageService _storage = StorageService();
  final ImagePicker _picker = ImagePicker();
  final GlobalKey _cardBoundaryKey = GlobalKey();

  late final TabController _tabController;

  // Text Controllers
  final TextEditingController _badgeCtrl = TextEditingController();
  final TextEditingController _highlightCtrl = TextEditingController();
  final TextEditingController _bodyCtrl = TextEditingController();
  final TextEditingController _speakerNameCtrl = TextEditingController();
  final TextEditingController _speakerRoleCtrl = TextEditingController();
  final TextEditingController _footerCtrl = TextEditingController();

  NewsCardData _card = const NewsCardData();
  BrandSettings _settings = const BrandSettings();
  List<SpeakerProfile> _speakers = <SpeakerProfile>[];
  String _selectedSpeakerName = '';

  bool _isBusy = false;
  bool _previewExpanded = false;

  // Gesture state for direct Pinch-to-Zoom & Drag-to-Pan on live preview
  double _gestureStartZoom = 1.0;
  double _gestureStartOffsetX = 0.0;
  double _gestureStartOffsetY = 0.0;
  Offset _gestureStartFocal = Offset.zero;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _syncControllersFromCard();
    _loadPersistedData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _badgeCtrl.dispose();
    _highlightCtrl.dispose();
    _bodyCtrl.dispose();
    _speakerNameCtrl.dispose();
    _speakerRoleCtrl.dispose();
    _footerCtrl.dispose();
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

  void _syncControllersFromCard() {
    _badgeCtrl.text = _card.topBadge;
    _highlightCtrl.text = _card.highlightText;
    _bodyCtrl.text = _card.bodyText;
    _speakerNameCtrl.text = _card.speakerName;
    _speakerRoleCtrl.text = _card.speakerRole;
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
      _syncControllersFromCard();
    });
    _showSnack('تم تجهيز كارت خبر جديد');
  }

  Future<void> _saveToGallery() async {
    if (_isBusy) return;
    FocusScope.of(context).unfocus();
    setState(() => _isBusy = true);
    try {
      final tag = _card.speakerName.trim().isNotEmpty
          ? _card.speakerName.trim()
          : _card.topBadge.trim();
      await ExportService.saveCardToGallery(_cardBoundaryKey, tag);
      _showSnack('تم حفظ الكارت في المعرض بدقة 1080×1350');
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _shareCard() async {
    if (_isBusy) return;
    FocusScope.of(context).unfocus();
    setState(() => _isBusy = true);
    try {
      final tag = _card.speakerName.trim().isNotEmpty
          ? _card.speakerName.trim()
          : _card.topBadge.trim();
      await ExportService.shareCard(_cardBoundaryKey, tag);
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenH = MediaQuery.of(context).size.height;
    final double previewH = _previewExpanded
        ? (screenH * 0.64).clamp(320.0, 620.0)
        : (screenH * 0.36).clamp(220.0, 340.0);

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
        titleSpacing: 12,
        title: Row(
          children: <Widget>[
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: kAhlyRed,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: kAhlyGold, width: 1.5),
              ),
              child: const Icon(Icons.campaign_rounded,
                  color: kAhlyGoldLight, size: 20),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'أهلاوي',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: kAhlyRed,
                    height: 1.1,
                  ),
                ),
                Text(
                  'كروت الأخبار والتصريحات',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: kUiSubtext,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'مشاركة فورية',
            onPressed: _isBusy ? null : _shareCard,
            icon: const Icon(Icons.share_rounded, color: kUiText),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 10, right: 4, top: 8, bottom: 8),
            child: FilledButton.icon(
              onPressed: _isBusy ? null : _saveToGallery,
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
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.download_rounded, size: 18),
              label: const Text(
                'حفظ',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          // 1. Live Interactive Preview Area (Pinch to Zoom + Drag to Pan)
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            height: previewH,
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFE7EAEF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: kUiBorder),
            ),
            child: Stack(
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
                              (details.focalPoint - _gestureStartFocal) /
                                  safeScale;
                          final nextZoom = (_gestureStartZoom * details.scale)
                              .clamp(0.5, 2.5);
                          final nextX = (_gestureStartOffsetX + delta.dx)
                              .clamp(-450.0, 450.0);
                          final nextY = (_gestureStartOffsetY + delta.dy)
                              .clamp(-450.0, 450.0);
                          setState(() {
                            _card = _card.copyWith(
                              photo: _card.photo.copyWith(
                                zoom: nextZoom,
                                offsetX: nextX,
                                offsetY: nextY,
                              ),
                            );
                          });
                        },
                        child: Container(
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
                            child: FittedBox(
                              fit: BoxFit.contain,
                              child: RepaintBoundary(
                                key: _cardBoundaryKey,
                                child: NewsCardCanvas(
                                  data: _card,
                                  settings: _settings,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // Expand / Collapse Preview button
                Positioned(
                  top: 2,
                  left: 2,
                  child: Material(
                    color: const Color.fromARGB(220, 255, 255, 255),
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () =>
                          setState(() => _previewExpanded = !_previewExpanded),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              _previewExpanded
                                  ? Icons.close_fullscreen_rounded
                                  : Icons.open_in_full_rounded,
                              size: 15,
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
                ),

                // Quick Pick Photo shortcut on preview
                Positioned(
                  bottom: 2,
                  left: 2,
                  child: Material(
                    color: const Color.fromARGB(225, 158, 11, 15),
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: _pickSubjectPhoto,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(Icons.add_photo_alternate_rounded,
                                size: 15, color: Colors.white),
                            SizedBox(width: 4),
                            Text(
                              'صورة',
                              style: TextStyle(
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
                  ),
                ),
              ],
            ),
          ),

          // 2. Clean 3-Tab Editor Switcher
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: kUiPanel,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kUiBorder),
            ),
            child: TabBar(
              controller: _tabController,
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
              tabs: const <Widget>[
                Tab(height: 40, text: 'النص والشارة'),
                Tab(height: 40, text: 'المتحدث والصورة'),
                Tab(height: 40, text: 'الهوية'),
              ],
            ),
          ),

          // 3. Scrollable Tab Content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: <Widget>[
                _buildContentTab(),
                _buildSpeakerAndPhotoTab(),
                _buildBrandingTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TAB 1: BADGE, HIGHLIGHT & BODY TEXT
  // ---------------------------------------------------------------------------
  Widget _buildContentTab() {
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
  // TAB 2: SPEAKERS ARCHIVE, SPEAKER INFO & PHOTO FRAMING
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
  // TAB 3: PAGE BRANDING (LOGO & FOOTER)
  // ---------------------------------------------------------------------------
  Widget _buildBrandingTab() {
    final bool hasLogo =
        _settings.logoPath.isNotEmpty && File(_settings.logoPath).existsSync();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
      children: <Widget>[
        _sectionCard(
          title: 'هوية الصفحة (تُحفظ تلقائياً)',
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
                'نص التذييل أسفل الكارت (اسم الصفحة / الهاشتاج)',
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
