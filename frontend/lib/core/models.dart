import 'dart:ui' show Offset, Rect;

import 'api.dart';
import 'format.dart';
import 'geometry.dart';
import 'places.dart';

List<String> _days(Object? value) => value is List
    ? value.map((d) => '$d'.trim().toUpperCase()).toList()
    : <String>[];

class Bazaar {
  Bazaar.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        name = j['location_name'] as String,
        address = j['address'] as String,
        city = j['city'] as String,
        marketType = j['market_type'] as String?,
        openingDays = _days(j['opening_days']),
        caretakers = {
          for (final e in ((j['caretakers'] ?? const {}) as Map).entries)
            '${e.key}': '${e.value}',
        },
        plannedOpening = parseDate(j['planned_opening_date']),
        actualOpening = parseDate(j['actual_opening_date']),
        isActive = j['is_active'] as bool,
        isBookingOpen = j['is_booking_open'] as bool,
        total = j['total_stalls'] as int,
        booked = j['booked_stalls'] as int,
        free = j['free_stalls'] as int,
        hasLayout = j['has_layout'] as bool;

  final int id;
  final String name;
  final String address;
  final String city;
  final String? marketType;
  final List<String> openingDays;

  /// Day, such as MONDAY, and the caretaker on that day.
  final Map<String, String> caretakers;
  final DateTime? plannedOpening;
  final DateTime? actualOpening;
  final bool isActive;
  final bool isBookingOpen;
  final int total;
  final int booked;
  final int free;
  final bool hasLayout;

  late final Place place = Place.parse(city);

  bool isOpenOn(DateTime day) =>
      openingDays.isEmpty || openingDays.contains(weekDays[day.weekday - 1]);
}

class Customer {
  Customer.fromJson(this.json)
      : id = json['id'] as int,
        name = json['name'] as String,
        mobile = json['mobile'] as String,
        address = ((json['address'] ?? '') as String).trim(),
        business = (json['business_name'] ?? '') as String,
        product = (json['product_type'] ?? '') as String,
        isActive = json['is_active'] as bool;

  final Map<String, dynamic> json;
  final int id;
  final String name;
  final String mobile;
  final String address;
  final String business;
  final String product;
  final bool isActive;

  bool matches(String text) {
    final t = text.trim().toLowerCase();
    return t.isEmpty ||
        name.toLowerCase().contains(t) ||
        mobile.contains(t) ||
        business.toLowerCase().contains(t);
  }
}

/// All customers by id. Empty if they cannot be loaded: names still come with
/// the bookings, only products are then missing.
Future<Map<int, Customer>> loadPeople() async {
  try {
    final list = await api.getList('/customers/');
    return {
      for (final j in list) j['id'] as int: Customer.fromJson(j),
    };
  } on ApiException {
    return {};
  }
}

/// Anything that can be placed on the bazaar map.
abstract class MapPiece {
  double x = 0;
  double y = 0;
  double width = 50;
  double height = 40;
  double rotation = 0;

  void moveBy(double dx, double dy) {
    x += dx;
    y += dy;
  }

  Rect get bounds {
    final c = corners(x, y, width, height, rotation);
    var rect = Rect.fromLTWH(c.first.x, c.first.y, 0, 0);
    for (final p in c) {
      rect = rect.expandToInclude(Rect.fromLTWH(p.x, p.y, 0, 0));
    }
    return rect;
  }
}

class StallBooking {
  StallBooking.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        customerId = j['customer_id'] as int,
        customerName = j['customer_name'] as String,
        customerMobile = j['customer_mobile'] as String,
        tables = j['table_count'] as int,
        total = toNum(j['total_charges']);

  final int id;
  final int customerId;
  final String customerName;
  final String customerMobile;
  final int tables;
  final double total;
}

class MapStall extends MapPiece {
  MapStall({required this.number, required this.tables, this.id});

  MapStall.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        number = j['stall_number'] as String,
        tables = j['total_table_count'] as int {
    size = (j['stall_size'] ?? '') as String;
    category = (j['category'] ?? '') as String;
    isActive = j['is_active'] as bool;
    isPlaced = j['pos_x'] != null && j['pos_y'] != null;
    if (isPlaced) {
      x = toNum(j['pos_x']);
      y = toNum(j['pos_y']);
      width = j['width'] == null ? 50 : toNum(j['width']);
      height = j['height'] == null ? 40 : toNum(j['height']);
      rotation = toNum(j['rotation']);
    }
    final b = j['booking'];
    if (b != null) booking = StallBooking.fromJson(b as Map<String, dynamic>);
  }

  /// Null until the stall has been saved.
  final int? id;
  String number;
  int tables;
  String size = '';
  String category = '';
  bool isActive = true;
  bool isPlaced = true;
  StallBooking? booking;

  /// The customer who has this stall on the chosen date.
  Customer? owner(Map<int, Customer> people) => people[booking?.customerId];

  /// What is sold here. The customer's own products come first, because they
  /// say what is on the table that day. Without them, the stall's type counts.
  String sells(Map<int, Customer> people) {
    final product = owner(people)?.product.trim() ?? '';
    return product.isNotEmpty ? product : category.trim();
  }

  MapStall copy() => MapStall(id: id, number: number, tables: tables)
    ..size = size
    ..category = category
    ..isActive = isActive
    ..isPlaced = isPlaced
    ..booking = booking
    ..x = x
    ..y = y
    ..width = width
    ..height = height
    ..rotation = rotation;

  Map<String, dynamic> toJson(double dx, double dy) => {
        if (id != null) 'id': id,
        'stall_number': number,
        'total_table_count': tables,
        'pos_x': x + dx,
        'pos_y': y + dy,
        'width': width,
        'height': height,
        'rotation': normalAngle(rotation),
      };
}

/// Roads, gates, blocks and labels. A curved road ("lane") also has points.
class MapItem extends MapPiece {
  MapItem(this.type, {this.label = ''});

  MapItem.fromJson(Map<String, dynamic> j)
      : type = '${j['type'] ?? 'block'}',
        label = '${j['label'] ?? ''}' {
    x = toNum(j['x']);
    y = toNum(j['y']);
    width = j['w'] == null ? 100 : toNum(j['w']);
    height = j['h'] == null ? 40 : toNum(j['h']);
    rotation = toNum(j['rotation']);
    final raw = j['points'];
    if (raw is List) {
      points = [
        for (final p in raw)
          if (p is List && p.length == 2) Offset(toNum(p[0]), toNum(p[1])),
      ];
    }
  }

  final String type;
  String label;
  List<Offset> points = [];

  bool get isLane => type == 'lane' && points.length > 1;

  @override
  void moveBy(double dx, double dy) {
    super.moveBy(dx, dy);
    points = [for (final p in points) p.translate(dx, dy)];
  }

  @override
  Rect get bounds {
    if (!isLane) return super.bounds;
    var rect = Rect.fromCircle(center: points.first, radius: height / 2);
    for (final p in points) {
      rect =
          rect.expandToInclude(Rect.fromCircle(center: p, radius: height / 2));
    }
    return rect;
  }

  MapItem copy() => MapItem(type, label: label)
    ..x = x
    ..y = y
    ..width = width
    ..height = height
    ..rotation = rotation
    ..points = List<Offset>.of(points);

  Map<String, dynamic> toJson(double dx, double dy) => {
        'type': type,
        'label': label,
        'x': x + dx,
        'y': y + dy,
        'w': width,
        'h': height,
        'rotation': normalAngle(rotation),
        if (points.isNotEmpty)
          'points': [
            for (final p in points) [p.dx + dx, p.dy + dy],
          ],
      };
}

/// The structure of one bazaar on one date.
class BazaarLayout {
  BazaarLayout.fromJson(Map<String, dynamic> j)
      : id = j['location_id'] as int,
        name = j['location_name'] as String,
        city = j['city'] as String,
        isActive = j['is_active'] as bool,
        isBookingOpen = j['is_booking_open'] as bool,
        openingDays = _days(j['opening_days']),
        items = [
          for (final i in j['layout_items'] as List)
            MapItem.fromJson(i as Map<String, dynamic>),
        ],
        stalls = [
          for (final s in j['stalls'] as List)
            MapStall.fromJson(s as Map<String, dynamic>),
        ];

  final int id;
  final String name;
  final String city;
  final bool isActive;
  final bool isBookingOpen;
  final List<String> openingDays;
  final List<MapItem> items;
  final List<MapStall> stalls;

  List<MapStall> get active => stalls.where((s) => s.isActive).toList();
  List<MapStall> get placed => active.where((s) => s.isPlaced).toList();
  List<MapStall> get unplaced => active.where((s) => !s.isPlaced).toList();
  int get bookedCount => active.where((s) => s.booking != null).length;

  bool isOpenOn(DateTime day) =>
      openingDays.isEmpty || openingDays.contains(weekDays[day.weekday - 1]);
}

Rect? boundsOf(Iterable<MapPiece> pieces) {
  Rect? all;
  for (final piece in pieces) {
    final rect = piece.bounds;
    all = all == null ? rect : all.expandToInclude(rect);
  }
  return all;
}
