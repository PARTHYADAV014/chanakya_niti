/// Ek Chanakya Niti sookti ka data model.
///
/// Har sookti ka apna [id], [title], [category] aur poora [text] hota hai,
/// jismein sootra, uski vyakhya aur "Jeevan Mein Upyog" ka hissa shaamil hai.
class NitiItem {
  const NitiItem({
    required this.id,
    required this.title,
    required this.category,
    required this.text,
  });

  /// Soochi ke andar is sookti ki kram-sankhya (1 se shuru).
  final int id;

  /// Is sookti ka chhota shirshak.
  final String title;

  /// Kis vishay se judi hai, jaise 'Safalta & Mehnat'.
  final String category;

  /// Poora text: sootra, vyakhya aur "Jeevan Mein Upyog".
  final String text;
}
