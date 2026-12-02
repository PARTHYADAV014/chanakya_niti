import 'package:shared_preferences/shared_preferences.dart';

import 'niti_batch_a.dart';
import 'niti_batch_b.dart';
import 'niti_item.dart';

/// Saari Chanakya Niti sootiyon ka sangrah aur unse jude sahayak functions.
///
/// Yeh class Batch A aur Batch B ko jodkar kul 100 sootiyan deti hai, aur
/// pasand (favorite) tatha padhi gayi (read) sootiyon ko shared_preferences
/// mein yaad rakhti hai.
class NitiRepository {
  NitiRepository(this._prefs);

  final SharedPreferences _prefs;

  static const String _favoriteKey = 'niti_favorite_ids';
  static const String _readKey = 'niti_read_ids';

  /// Batch A aur Batch B milakar kul 100 sootiyan (id 1 se 100).
  static const List<NitiItem> allNitis = <NitiItem>[
    ...kNitiBatchA,
    ...kNitiBatchB,
  ];

  /// App ki saari shreniyan (categories) ek fix kram mein.
  static const List<String> categories = <String>[
    'Safalta & Mehnat',
    'Dosti & Vishwas',
    'Dhan & Vyapar',
    'Parivar & Sanskar',
    'Gyan & Shiksha',
    'Samay & Anushasan',
    'Vyavahar & Vani',
    'Sankat & Sahas',
    'Rajneeti & Netritva',
    'Atmavishwas & Soch',
  ];

  /// Kul sootiyon ki sankhya.
  static int get total => allNitis.length;

  /// Kisi ek shreni ki saari sootiyan.
  static List<NitiItem> byCategory(String category) {
    return allNitis
        .where((NitiItem item) => item.category == category)
        .toList();
  }

  /// Keyword se sootiyan dhoondhta hai.
  ///
  /// Keyword ko title, text ya shreni (category) ke andar khoja jata hai.
  /// Agar [category] di jaaye to sirf usi shreni ke andar talaash hoti hai.
  static List<NitiItem> search(String query, {String? category}) {
    final String keyword = query.trim().toLowerCase();
    Iterable<NitiItem> items = allNitis;
    if (category != null && category.isNotEmpty) {
      items = items.where((NitiItem item) => item.category == category);
    }
    if (keyword.isEmpty) {
      return items.toList();
    }
    return items.where((NitiItem item) {
      return item.title.toLowerCase().contains(keyword) ||
          item.text.toLowerCase().contains(keyword) ||
          item.category.toLowerCase().contains(keyword);
    }).toList();
  }

  /// Title ya text ke andar keyword dhundo (shreni ko chhodkar).
  static List<NitiItem> searchByText(String query) {
    final String keyword = query.trim().toLowerCase();
    if (keyword.isEmpty) {
      return allNitis.toList();
    }
    return allNitis.where((NitiItem item) {
      return item.title.toLowerCase().contains(keyword) ||
          item.text.toLowerCase().contains(keyword);
    }).toList();
  }

  /// Id se ek sookti nikaale.
  static NitiItem? byId(int id) {
    for (final NitiItem item in allNitis) {
      if (item.id == id) {
        return item;
      }
    }
    return null;
  }

  /// Soochi ke andar sookti ki index (id-1 ke barabar).
  static int indexOfId(int id) => id - 1;

  // ---------------------------------------------------------------------------
  // Pasand (favorites)
  // ---------------------------------------------------------------------------

  /// Pasand ki gayi sootiyon ke id.
  Set<int> favoriteIds() {
    final List<String>? stored = _prefs.getStringList(_favoriteKey);
    if (stored == null) {
      return <int>{};
    }
    return stored.map(int.parse).toSet();
  }

  bool isFavorite(int id) => favoriteIds().contains(id);

  /// Pasand ko badle: agar pehle se hai to hata de, warna jod de.
  Future<void> toggleFavorite(int id) async {
    final Set<int> ids = favoriteIds();
    if (!ids.add(id)) {
      ids.remove(id);
    }
    await _saveIds(_favoriteKey, ids);
  }

  /// Pasand ki gayi sootiyan (poori soochi ke kram mein).
  List<NitiItem> favorites() {
    final Set<int> ids = favoriteIds();
    return allNitis
        .where((NitiItem item) => ids.contains(item.id))
        .toList();
  }

  // ---------------------------------------------------------------------------
  // Padha gaya (read)
  // ---------------------------------------------------------------------------

  /// Padhi ja chuki sootiyon ke id.
  Set<int> readIds() {
    final List<String>? stored = _prefs.getStringList(_readKey);
    if (stored == null) {
      return <int>{};
    }
    return stored.map(int.parse).toSet();
  }

  bool isRead(int id) => readIds().contains(id);

  /// Kitni sootiyan padh li gayi.
  int get readCount => readIds().length;

  /// Ek sookti ko padha hua nishaan lagaye (agar pehle se nahin hai).
  Future<void> markRead(int id) async {
    final Set<int> ids = readIds();
    if (ids.add(id)) {
      await _saveIds(_readKey, ids);
    }
  }

  Future<void> _saveIds(String key, Set<int> ids) async {
    final List<String> values =
        ids.map((int value) => value.toString()).toList();
    await _prefs.setStringList(key, values);
  }
}
