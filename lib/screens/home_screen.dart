import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/niti_item.dart';
import '../data/niti_repository.dart';
import '../storage/portal_prefs.dart';
import 'niti_reader_screen.dart';
import 'web_portal_screen.dart';

/// Ghar ka parda: 100 Chanakya Niti ki list, khoj aur shreni-chips.
///
/// Upar wala search box do kaam karta hai:
///  1. Aam shabd likhne par sootiyan turant chhaanti hai.
///  2. Access PIN likhne par seedha portal screen kholta hai.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const String _allLabel = 'All';
  static const String _favoritesLabel = 'Favorites';

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  String _accessPin = PortalPrefs.defaultAccessPin;
  String _query = '';
  String _selectedCategory = _allLabel;
  Set<int> _favoriteIds = <int>{};
  Set<int> _readIds = <int>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reload();
    }
  }

  /// PIN aur progress ko hamesha fresh rakhta hai.
  Future<void> _reload() async {
    final SharedPreferences sp = await SharedPreferences.getInstance();
    final PortalPrefs prefs = PortalPrefs(sp);
    final NitiRepository repo = NitiRepository(sp);
    if (!mounted) {
      return;
    }
    setState(() {
      _accessPin = prefs.accessPin;
      _favoriteIds = repo.favoriteIds();
      _readIds = repo.readIds();
    });
  }

  Future<void> _openPortal() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const WebPortalScreen()),
    );
    await _reload();
  }

  Future<void> _openReader(NitiItem item) async {
    final int index = NitiRepository.allNitis.indexOf(item);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NitiReaderScreen(initialIndex: index < 0 ? 0 : index),
      ),
    );
    await _reload();
  }

  void _onSearchChanged(String value) {
    // PIN milte hi turant portal kholo aur keyboard band karo.
    if (value == _accessPin) {
      _searchController.clear();
      _searchFocus.unfocus();
      _openPortal();
      return;
    }
    setState(() {
      _query = value;
    });
  }

  List<NitiItem> get _visibleNitis {
    List<NitiItem> items;
    if (_selectedCategory == _favoritesLabel) {
      items = NitiRepository.allNitis
          .where((NitiItem item) => _favoriteIds.contains(item.id))
          .toList();
    } else if (_selectedCategory == _allLabel) {
      items = List<NitiItem>.of(NitiRepository.allNitis);
    } else {
      items = NitiRepository.byCategory(_selectedCategory);
    }

    final String keyword = _query.trim().toLowerCase();
    if (keyword.isNotEmpty) {
      items = items.where((NitiItem item) {
        return item.title.toLowerCase().contains(keyword) ||
            item.text.toLowerCase().contains(keyword) ||
            item.category.toLowerCase().contains(keyword);
      }).toList();
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final List<NitiItem> items = _visibleNitis;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildHeader(),
            _buildSearchField(),
            _buildCategoryChips(),
            Expanded(child: _buildList(items)),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[Color(0xFFB4531A), Color(0xFF8C3B0E)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.auto_stories, color: Color(0xFFFFD9A0), size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '100 Chanakya Niti',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Jeevan, Safalta aur Vyavahar Ke Anmol Sutra',
            style: TextStyle(color: Color(0xFFFFE6C2), fontSize: 14),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(30),
            ),
            child: Text(
              'Read: ${_readIds.length} / ${NitiRepository.total}',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: TextField(
        controller: _searchController,
        focusNode: _searchFocus,
        onChanged: _onSearchChanged,
        autocorrect: false,
        enableSuggestions: false,
        enableIMEPersonalizedLearning: false,
        decoration: InputDecoration(
          hintText: 'Search niti, title or category...',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _searchController.clear();
                    setState(() {
                      _query = '';
                    });
                  },
                ),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 4),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryChips() {
    final List<Widget> chips = <Widget>[
      _buildChip('All (${NitiRepository.total})', _allLabel),
      _buildChip(_favoritesLabel, _favoritesLabel),
      ...NitiRepository.categories.map(
        (String category) => _buildChip(category, category),
      ),
    ];
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        children: chips,
      ),
    );
  }

  Widget _buildChip(String label, String value) {
    final bool selected = _selectedCategory == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) {
          setState(() {
            _selectedCategory = value;
          });
        },
      ),
    );
  }

  Widget _buildList(List<NitiItem> items) {
    if (items.isEmpty) {
      return const Center(
        child: Text('Koi niti nahin mili.'),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: items.length,
      itemBuilder: (BuildContext context, int index) {
        final NitiItem item = items[index];
        final bool isRead = _readIds.contains(item.id);
        final bool isFavorite = _favoriteIds.contains(item.id);
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 8,
            ),
            leading: CircleAvatar(
              backgroundColor: const Color(0xFFB4531A),
              child: Text(
                '#${item.id}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Text(
              item.title,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          item.category,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFFB4531A),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (isFavorite) ...<Widget>[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.favorite,
                          size: 14,
                          color: Color(0xFFC62828),
                        ),
                      ],
                      if (isRead) ...<Widget>[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.check_circle,
                          size: 14,
                          color: Color(0xFF2E7D32),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _preview(item.text),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, height: 1.35),
                  ),
                ],
              ),
            ),
            isThreeLine: true,
            onTap: () => _openReader(item),
          ),
        );
      },
    );
  }

  String _preview(String text) {
    final String first = text.split('\n').firstWhere(
          (String line) => line.trim().isNotEmpty,
          orElse: () => text,
        );
    return first.trim();
  }
}
