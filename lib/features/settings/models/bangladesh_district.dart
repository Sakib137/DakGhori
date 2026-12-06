import '../../parser/models/prayer_times_config.dart';

/// Offline Bangladesh district coordinates for local `adhan` prayer-time
/// calculation (Karachi method, Hanafi madhab, UTC+6).
class BangladeshDistrict {
  const BangladeshDistrict({
    required this.id,
    required this.nameEn,
    required this.nameBn,
    required this.latitude,
    required this.longitude,
  });

  final String id;
  final String nameEn;
  final String nameBn;
  final double latitude;
  final double longitude;

  /// Computes offline prayer times for [date] using `adhan`.
  PrayerTimesConfig prayerTimesFor(DateTime date) {
    return PrayerTimesConfig.fromCoordinates(
      latitude: latitude,
      longitude: longitude,
      date: date,
      utcOffset: const Duration(hours: 6),
    );
  }
}

/// Built-in offline coordinate catalog for major Bangladesh districts.
abstract final class BangladeshDistricts {
  static const List<BangladeshDistrict> all = [
    BangladeshDistrict(
      id: 'dhaka',
      nameEn: 'Dhaka',
      nameBn: 'ঢাকা',
      latitude: 23.8103,
      longitude: 90.4125,
    ),
    BangladeshDistrict(
      id: 'gazipur',
      nameEn: 'Gazipur',
      nameBn: 'গাজীপুর',
      latitude: 23.9999,
      longitude: 90.4203,
    ),
    BangladeshDistrict(
      id: 'chattogram',
      nameEn: 'Chattogram',
      nameBn: 'চট্টগ্রাম',
      latitude: 22.3569,
      longitude: 91.7832,
    ),
    BangladeshDistrict(
      id: 'sylhet',
      nameEn: 'Sylhet',
      nameBn: 'সিলেট',
      latitude: 24.8949,
      longitude: 91.8687,
    ),
    BangladeshDistrict(
      id: 'rajshahi',
      nameEn: 'Rajshahi',
      nameBn: 'রাজশাহী',
      latitude: 24.3745,
      longitude: 88.6042,
    ),
    BangladeshDistrict(
      id: 'khulna',
      nameEn: 'Khulna',
      nameBn: 'খুলনা',
      latitude: 22.8456,
      longitude: 89.5403,
    ),
    BangladeshDistrict(
      id: 'barishal',
      nameEn: 'Barishal',
      nameBn: 'বরিশাল',
      latitude: 22.7010,
      longitude: 90.3535,
    ),
    BangladeshDistrict(
      id: 'rangpur',
      nameEn: 'Rangpur',
      nameBn: 'রংপুর',
      latitude: 25.7439,
      longitude: 89.2752,
    ),
    BangladeshDistrict(
      id: 'mymensingh',
      nameEn: 'Mymensingh',
      nameBn: 'ময়মনসিংহ',
      latitude: 24.7471,
      longitude: 90.4203,
    ),
    BangladeshDistrict(
      id: 'cumilla',
      nameEn: 'Cumilla',
      nameBn: 'কুমিল্লা',
      latitude: 23.4607,
      longitude: 91.1809,
    ),
    BangladeshDistrict(
      id: 'narayanganj',
      nameEn: 'Narayanganj',
      nameBn: 'নারায়ণগঞ্জ',
      latitude: 23.6238,
      longitude: 90.5000,
    ),
    BangladeshDistrict(
      id: 'bogura',
      nameEn: 'Bogura',
      nameBn: 'বগুড়া',
      latitude: 24.8465,
      longitude: 89.3773,
    ),
    BangladeshDistrict(
      id: 'coxsbazar',
      nameEn: "Cox's Bazar",
      nameBn: 'কক্সবাজার',
      latitude: 21.4272,
      longitude: 92.0058,
    ),
    BangladeshDistrict(
      id: 'jashore',
      nameEn: 'Jashore',
      nameBn: 'যশোর',
      latitude: 23.1664,
      longitude: 89.2081,
    ),
  ];

  static BangladeshDistrict byId(String id) {
    return all.firstWhere(
      (d) => d.id == id,
      orElse: () => all.first,
    );
  }
}
