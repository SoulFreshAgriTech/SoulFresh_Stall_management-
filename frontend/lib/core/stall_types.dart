/// What a stall sells. Plain Dart, no Flutter.
///
/// People write this in their own words ("Fresh vegetables", "भाजी"). The words
/// below put each text into one type, so stalls can be counted. Add words or
/// types here. A type keeps its colour everywhere: on the map and in charts.
class StallType {
  const StallType(this.name, this.color, this.words, {this.darkText = false});

  final String name;
  final int color;

  /// Beginnings of words. "fruit" also finds "fruits".
  final List<String> words;

  /// True when dark text is easier to read on the colour.
  final bool darkText;
}

const stallTypes = [
  StallType(
      'Vegetables',
      0xFF00B894,
      [
        'vegetable', 'veg ', 'veggie', 'sabzi', 'sabji', 'bhaji', 'bhajya', //
        'onion', 'potato', 'tomato', 'kanda', 'batata', 'भाजी', 'भाज्या',
        'सब्जी', 'सब्ज़ी', 'कांदा', 'बटाटा',
      ],
      darkText: true),
  StallType(
      'Fruits',
      0xFFF47230,
      [
        'fruit', 'phal', 'fal ', 'mango', 'banana', 'apple', 'orange', //
        'फळ', 'फल', 'आंबा', 'केळी',
      ],
      darkText: true),
  StallType('Clothes', 0xFF257DE0, [
    'cloth', 'garment', 'saree', 'sari ', 'textile', 'kapde', 'kapade', //
    'kapda', 'dress', 'fashion', 'readymade', 'कपडे', 'कपड', 'साडी',
  ]),
  StallType(
      'Food',
      0xFFF2A600,
      [
        'food', 'snack', 'vada', 'tea ', 'chai', 'nashta', 'sweet', //
        'farsan', 'juice', 'bakery', 'खाद्य', 'नाश्ता', 'वडा', 'चहा', 'मिठाई',
      ],
      darkText: true),
  StallType('Grocery', 0xFF6A4CE2, [
    'grocer', 'kirana', 'spice', 'masala', 'grain', 'rice', 'pulses', //
    'dal ', 'किराणा', 'मसाला', 'मसाले', 'धान्य',
  ]),
  StallType('Flowers', 0xFFEE7FAC,
      ['flower', 'phool', 'phul ', 'pooja', 'puja', 'फुल', 'फुले', 'फूल'],
      darkText: true),
  StallType('Household', 0xFF008A17, [
    'household', 'utensil', 'bhandi', 'plastic', 'kitchen', 'hardware', //
    'भांडी', 'घरगुती',
  ]),
];

/// Anything else, such as toys or footwear.
const otherType = StallType('Other', 0xFF7A8496, []);

/// Nobody has entered what the stall sells.
const noType = StallType('Not set', 0xFFDDE1E8, [], darkText: true);

/// The type of a text. With several products, the first one counts.
StallType typeOf(String text) {
  if (text.trim().isEmpty) return noType;
  // Spaces around every word, so "tea " does not match "teak".
  final plain =
      ' ${text.toLowerCase().replaceAll(RegExp(r'[,./&+;:()\-\s]+'), ' ')} ';
  StallType? found;
  var first = plain.length;
  for (final type in stallTypes) {
    for (final word in type.words) {
      final at = plain.indexOf(' $word');
      if (at >= 0 && at < first) {
        first = at;
        found = type;
      }
    }
  }
  return found ?? otherType;
}

class TypeCount {
  TypeCount(this.type);

  final StallType type;
  int total = 0;
  int booked = 0;
}

/// Most stalls first. "Other" and "Not set" are always last.
List<TypeCount> countTypes(Iterable<({StallType type, bool booked})> stalls) {
  final counts = <StallType, TypeCount>{};
  for (final s in stalls) {
    final count = counts.putIfAbsent(s.type, () => TypeCount(s.type));
    count.total++;
    if (s.booked) count.booked++;
  }
  int place(StallType t) => t == noType
      ? 2
      : t == otherType
          ? 1
          : 0;
  return counts.values.toList()
    ..sort((a, b) {
      final last = place(a.type).compareTo(place(b.type));
      if (last != 0) return last;
      final more = b.total.compareTo(a.total);
      return more != 0
          ? more
          : stallTypes.indexOf(a.type).compareTo(stallTypes.indexOf(b.type));
    });
}
