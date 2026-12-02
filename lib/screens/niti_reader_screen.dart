import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/niti_item.dart';
import '../data/niti_repository.dart';
import 'home_screen.dart';

/// Ek sookti ko aaram se padhne ka parda.
///
/// Yeh [PageView] se baayein-daayein swipe karke pichhli agli niti kholta hai,
/// font chhota-bada karne deta hai, pasand aur share/copy ki suvidha deta hai.
class NitiReaderScreen extends StatefulWidget {
  const NitiReaderScreen({
    super.key,
    this.initialIndex = 0,
    this.isAlibiMode = false,
  });

  /// Shuruaati sookti ki index (0 se shuru).
  final int initialIndex;

  /// Alibi mode mein parda beech kitaab ki kisi sookti par khulta hai.
  final bool isAlibiMode;

  @override
  State<NitiReaderScreen> createState() => _NitiReaderScreenState();
}

class _NitiReaderScreenState extends State<NitiReaderScreen>
    with WidgetsBindingObserver {
  static const MethodChannel _guard =
      MethodChannel('com.desi.chanakya_niti/system_guard');

  final Random _random = Random();

  late final PageController _pageController;
  late int _index;

  double _fontSize = 19.0;
  bool _copied = false;
  NitiRepository? _repository;
  Set<int> _favoriteIds = <int>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    if (widget.isAlibiMode) {
      // Kitaab ke beech ki koi asli sookti par kholo (15 se 85 ke beech).
      _index = 15 + _random.nextInt(71);
    } else {
      _index = widget.initialIndex.clamp(0, NitiRepository.total - 1);
    }
    _pageController = PageController(initialPage: _index);

    _loadState();

    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _releaseSecureFlag();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _releaseSecureFlag();
    }
  }

  /// Native suraksha taur (secure flag) ko 350ms baad hata deta hai.
  Future<void> _releaseSecureFlag() async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!mounted) {
      return;
    }
    try {
      await _guard.invokeMethod<void>('setSecureFlag', false);
    } catch (_) {
      // Native side maujood na ho to chup-chaap aage badho.
    }
  }

  Future<void> _loadState() async {
    final SharedPreferences sp = await SharedPreferences.getInstance();
    final NitiRepository repo = NitiRepository(sp);
    final NitiItem current = NitiRepository.allNitis[_index];
    await repo.markRead(current.id);
    if (!mounted) {
      return;
    }
    setState(() {
      _repository = repo;
      _favoriteIds = repo.favoriteIds();
    });
  }

  NitiItem get _current => NitiRepository.allNitis[_index];

  void _goTo(int index) {
    if (index < 0 || index >= NitiRepository.total) {
      return;
    }
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _toggleFont(bool increase) {
    setState(() {
      final double next = _fontSize + (increase ? 2.0 : -2.0);
      _fontSize = next.clamp(14.0, 32.0);
    });
  }

  Future<void> _toggleFavorite(NitiItem item) async {
    final NitiRepository? repo = _repository;
    if (repo == null) {
      return;
    }
    await repo.toggleFavorite(item.id);
    if (!mounted) {
      return;
    }
    setState(() {
      _favoriteIds = repo.favoriteIds();
    });
  }

  Future<void> _copyText(NitiItem item) async {
    final String content = '${item.title}\n\n${item.text}';
    await Clipboard.setData(ClipboardData(text: content));
    if (!mounted) {
      return;
    }
    setState(() {
      _copied = true;
    });
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    if (!mounted) {
      return;
    }
    setState(() {
      _copied = false;
    });
  }

  void _handleBack() {
    final NavigatorState navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) {
          return;
        }
        _handleBack();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Chanakya Niti'),
          actions: <Widget>[
            IconButton(
              tooltip: 'A-',
              onPressed: () => _toggleFont(false),
              icon: const Icon(Icons.text_decrease),
            ),
            IconButton(
              tooltip: 'A+',
              onPressed: () => _toggleFont(true),
              icon: const Icon(Icons.text_increase),
            ),
          ],
        ),
        body: Column(
          children: <Widget>[
            if (widget.isAlibiMode) _buildReadingBadge(),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: NitiRepository.total,
                onPageChanged: (int page) {
                  setState(() {
                    _index = page;
                  });
                },
                itemBuilder: (BuildContext context, int page) {
                  return _buildPage(NitiRepository.allNitis[page]);
                },
              ),
            ),
            _buildBottomBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildReadingBadge() {
    return Container(
      width: double.infinity,
      color: const Color(0xFFF3E1C7),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          const Icon(Icons.menu_book, size: 16, color: Color(0xFF8C3B0E)),
          const SizedBox(width: 8),
          Text(
            'Reading #${_current.id} of ${NitiRepository.total}',
            style: const TextStyle(
              color: Color(0xFF8C3B0E),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPage(NitiItem item) {
    final bool isFavorite = _favoriteIds.contains(item.id);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    'Niti #${item.id} / ${NitiRepository.total}',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF8C3B0E),
                    ),
                  ),
                  IconButton(
                    onPressed: () => _toggleFavorite(item),
                    icon: Icon(
                      isFavorite ? Icons.favorite : Icons.favorite_border,
                      color: const Color(0xFFC62828),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3E1C7),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  item.category,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF8C3B0E),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                item.title,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF6B2E06),
                ),
              ),
              const Divider(height: 26),
              SelectableText(
                item.text,
                style: TextStyle(
                  fontSize: _fontSize,
                  height: 1.6,
                  color: const Color(0xFF33261A),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Row(
          children: <Widget>[
            OutlinedButton.icon(
              onPressed: _index > 0 ? () => _goTo(_index - 1) : null,
              icon: const Icon(Icons.chevron_left),
              label: const Text('Previous'),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Copy',
              onPressed: () => _copyText(_current),
              icon: const Icon(Icons.ios_share),
            ),
            if (_copied)
              const Text(
                'Copy ho gayi',
                style: TextStyle(fontSize: 12, color: Color(0xFF2E7D32)),
              ),
            const Spacer(),
            OutlinedButton.icon(
              onPressed:
                  _index < NitiRepository.total - 1 ? () => _goTo(_index + 1) : null,
              icon: const Icon(Icons.chevron_right),
              label: const Text('Next'),
            ),
          ],
        ),
      ),
    );
  }
}
