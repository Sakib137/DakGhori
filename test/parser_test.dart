import 'package:flutter_test/flutter_test.dart';

import 'package:dakghori/features/parser/banglish_parser.dart';
import 'package:dakghori/features/parser/models/parsed_reminder.dart';
import 'package:dakghori/features/parser/models/prayer_times_config.dart';
import 'package:dakghori/features/parser/models/time_anchor_config.dart';
import 'package:dakghori/features/parser/utils/bangla_normalizer.dart';

void main() {
  const parser = BanglishParser();

  // Fixed anchor timestamp: Sunday, June 14, 2026 at 09:00 AM.
  final fixedNow = DateTime(2026, 6, 14, 9, 0);

  // Deterministic prayer schedule for unit testing.
  const fixedPrayers = PrayerTimesConfig(
    fajr: ClockTime(4, 0),
    dhuhr: ClockTime(12, 15),
    asr: ClockTime(16, 30),
    maghrib: ClockTime(18, 45),
    isha: ClockTime(20, 10),
    jumma: ClockTime(13, 0),
    defaultAfterOffsetMinutes: 15,
    defaultBeforeOffsetMinutes: 15,
  );

  group('Normalization & empty input', () {
    test('1. returns empty list for blank or whitespace input', () {
      expect(parser.parse('', now: fixedNow), isEmpty);
      expect(parser.parse('   \n\t  ', now: fixedNow), isEmpty);
    });

    test('2. normalizes Bangla digits to ASCII digits', () {
      expect(BanglaNormalizer.normalizeDigits('৫:৩০ এবং ১২৩৪৫৬৭৮৯০'), '5:30 এবং 1234567890');
    });

    test('3. normalizes decomposed and composed Bangla nukta characters identically', () {
      const decomposed = 'সা\u09A1\u09BCে ৫টা\u09AF\u09BC বাবাকে ফোন দিবো';
      const composed = 'সা\u09DCে ৫টা\u09DF বাবাকে ফোন দিবো';

      final r1 = parser.parse(decomposed, now: fixedNow).single;
      final r2 = parser.parse(composed, now: fixedNow).single;

      expect(r1.scheduledAt, DateTime(2026, 6, 14, 17, 30));
      expect(r2.scheduledAt, r1.scheduledAt);
      expect(r1.category, ReminderCategory.calls);
    });
  });

  group('Relative days & weekdays', () {
    test('4. parses "kal sokale gas bill dite hobe"', () {
      final results = parser.parse('kal sokale gas bill dite hobe', now: fixedNow);
      expect(results, hasLength(1));
      final r = results.single;
      expect(r.scheduledAt, DateTime(2026, 6, 15, 8, 0));
      expect(r.title, 'gas bill dite hobe');
      expect(r.category, ReminderCategory.bills);
      expect(r.needsAiFallback, isFalse);
    });

    test('5. parses "porshu bikele baba ke phone dibo"', () {
      final r = parser.parse('porshu bikele baba ke phone dibo', now: fixedNow).single;
      expect(r.scheduledAt, DateTime(2026, 6, 16, 16, 30));
      expect(r.title, 'baba ke phone dibo');
      expect(r.category, ReminderCategory.calls);
    });

    test('6. parses "aaj rate oshudh khabo"', () {
      final r = parser.parse('aaj rate oshudh khabo', now: fixedNow).single;
      expect(r.scheduledAt, DateTime(2026, 6, 14, 21, 0));
      expect(r.title, 'oshudh khabo');
      expect(r.category, ReminderCategory.medicine);
    });

    test('7. parses weekday "shukrobar sokale bazar korbo"', () {
      // June 14, 2026 is Sunday -> upcoming Friday is June 19, 2026.
      final r = parser.parse('shukrobar sokale bazar korbo', now: fixedNow).single;
      expect(r.scheduledAt, DateTime(2026, 6, 19, 8, 0));
      expect(r.title, 'bazar korbo');
      expect(r.category, ReminderCategory.bazar);
    });

    test('8. rolls same weekday forward by 7 days if time already passed', () {
      // fixedNow is Sunday 09:00 -> sokal (08:00) passed today.
      final pastSameDay = parser.parse('robibar sokale meeting', now: fixedNow).single;
      expect(pastSameDay.scheduledAt, DateTime(2026, 6, 21, 8, 0));

      // bikal (16:30) is still upcoming today.
      final upcomingSameDay = parser.parse('robibar bikele meeting', now: fixedNow).single;
      expect(upcomingSameDay.scheduledAt, DateTime(2026, 6, 14, 16, 30));
    });

    test('9. parses Bangla Unicode relative day & weekday', () {
      final r1 = parser.parse('আগামীকাল বিকেলে ডাক্তার দেখাবো', now: fixedNow).single;
      expect(r1.scheduledAt, DateTime(2026, 6, 15, 16, 30));
      expect(r1.category, ReminderCategory.medicine);

      final r2 = parser.parse('সোমবার সকালে অফিসে যাবো', now: fixedNow).single;
      expect(r2.scheduledAt, DateTime(2026, 6, 15, 8, 0));
    });
  });

  group('Time-of-day anchors', () {
    test('10. applies default time-of-day anchors (dupur, bikal, sondha, raat)', () {
      expect(
        parser.parse('dupure lunch korbo', now: fixedNow).single.scheduledAt,
        DateTime(2026, 6, 14, 13, 30),
      );
      expect(
        parser.parse('bikele hatbo', now: fixedNow).single.scheduledAt,
        DateTime(2026, 6, 14, 16, 30),
      );
      expect(
        parser.parse('sondhay cha khabo', now: fixedNow).single.scheduledAt,
        DateTime(2026, 6, 14, 18, 30),
      );
      expect(
        parser.parse('raate boi porbo', now: fixedNow).single.scheduledAt,
        DateTime(2026, 6, 14, 21, 0),
      );
    });

    test('11. respects custom TimeAnchorConfig overrides', () {
      const customAnchors = TimeAnchorConfig(
        sokal: ClockTime(7, 15),
        dupur: ClockTime(13, 0),
        bikal: ClockTime(17, 0),
        sondha: ClockTime(19, 0),
        raat: ClockTime(22, 30),
      );

      final r1 = parser
          .parse('kal sokale jogging korbo', now: fixedNow, anchors: customAnchors)
          .single;
      final r2 = parser
          .parse('raate oshudh khabo', now: fixedNow, anchors: customAnchors)
          .single;

      expect(r1.scheduledAt, DateTime(2026, 6, 15, 7, 15));
      expect(r2.scheduledAt, DateTime(2026, 6, 14, 22, 30));
    });

    test('12. rolls past time-of-day anchor to next day when no day is specified', () {
      // fixedNow is 09:00, sokal is 08:00 -> rolls to tomorrow 08:00.
      final r = parser.parse('sokale gas bill dibo', now: fixedNow).single;
      expect(r.scheduledAt, DateTime(2026, 6, 15, 8, 0));
      expect(r.title, 'gas bill dibo');
    });
  });

  group('Prayer-time anchors', () {
    test('13. parses "Fajr er por" and rolls past prayer to tomorrow', () {
      // fixedNow is 09:00 -> Fajr (04:00 + 15 = 04:15) already passed today.
      final r = parser
          .parse('Fajr er por oshudh khabo', now: fixedNow, prayerTimes: fixedPrayers)
          .single;
      expect(r.scheduledAt, DateTime(2026, 6, 15, 4, 15));
      expect(r.title, 'oshudh khabo');
      expect(r.category, ReminderCategory.medicine);
    });

    test('14. parses "Maghrib er por" with default +15 min offset', () {
      final r = parser
          .parse(
            'Maghrib er por baba ke phone dibo',
            now: fixedNow,
            prayerTimes: fixedPrayers,
          )
          .single;
      expect(r.scheduledAt, DateTime(2026, 6, 14, 19, 0));
      expect(r.title, 'baba ke phone dibo');
      expect(r.category, ReminderCategory.calls);
    });

    test('15. parses explicit minute offsets before and after prayers', () {
      final before = parser
          .parse(
            'Maghrib er 20 minute age iftar ready korbo',
            now: fixedNow,
            prayerTimes: fixedPrayers,
          )
          .single;
      expect(before.scheduledAt, DateTime(2026, 6, 14, 18, 25));
      expect(before.title, 'iftar ready korbo');

      final after = parser
          .parse(
            'Ishar 30 minute por porashona korbo',
            now: fixedNow,
            prayerTimes: fixedPrayers,
          )
          .single;
      expect(after.scheduledAt, DateTime(2026, 6, 14, 20, 40));
    });

    test('16. schedules "Jummar namaj er por" on upcoming Friday', () {
      final r = parser
          .parse(
            'Jummar namaj er por daktar dekhabo',
            now: fixedNow,
            prayerTimes: fixedPrayers,
          )
          .single;
      // Upcoming Friday from Sunday June 14 is Friday June 19.
      expect(r.scheduledAt, DateTime(2026, 6, 19, 13, 15));
      expect(r.title, 'daktar dekhabo');
      expect(r.category, ReminderCategory.medicine);
    });

    test('17. parses Bangla Unicode prayer phrases and supports offline adhan fallback', () {
      final rFixed = parser
          .parse(
            'মাগরিবের নামাজের পর বাজার করবো',
            now: fixedNow,
            prayerTimes: fixedPrayers,
          )
          .single;
      expect(rFixed.scheduledAt, DateTime(2026, 6, 14, 19, 0));
      expect(rFixed.title, 'বাজার করবো');
      expect(rFixed.category, ReminderCategory.bazar);

      // Without custom prayerTimes, falls back to offline adhan calculation for Dhaka.
      final rAdhan = parser.parse('Asr er por hatbo', now: fixedNow).single;
      expect(rAdhan.needsAiFallback, isFalse);
      expect(rAdhan.scheduledAt, isNotNull);
      expect(rAdhan.scheduledAt!.hour, inInclusiveRange(15, 18));
    });
  });

  group('Clock times & local idioms', () {
    test('18. parses plain clock time "5 tay"', () {
      final r = parser.parse('5 tay meeting ache', now: fixedNow).single;
      expect(r.scheduledAt, DateTime(2026, 6, 14, 17, 0));
      expect(r.title, 'meeting ache');
    });

    test('19. parses colon clock time "5:30 e"', () {
      final r = parser.parse('5:30 e baba ke phone dibo', now: fixedNow).single;
      expect(r.scheduledAt, DateTime(2026, 6, 14, 17, 30));
      expect(r.title, 'baba ke phone dibo');
      expect(r.category, ReminderCategory.calls);
    });

    test('20. parses "sare 5 tay" idiom (5:30)', () {
      final r = parser.parse('sare 5 tay baba ke phone dibo', now: fixedNow).single;
      expect(r.scheduledAt, DateTime(2026, 6, 14, 17, 30));
      expect(r.title, 'baba ke phone dibo');
    });

    test('21. parses "pone 6 tay" idiom (5:45)', () {
      final r = parser.parse('pone 6 tay office theke ber hobo', now: fixedNow).single;
      expect(r.scheduledAt, DateTime(2026, 6, 14, 17, 45));
      expect(r.title, 'office theke ber hobo');
    });

    test('22. parses "soya 6 tay" idiom (6:15 -> 18:15 after 09:00)', () {
      final r = parser.parse('soya 6 tay gym jabo', now: fixedNow).single;
      expect(r.scheduledAt, DateTime(2026, 6, 14, 18, 15));
      expect(r.title, 'gym jabo');
    });

    test('23. parses "der tay" (1:30) and "arai tay" (2:30)', () {
      final der = parser.parse('der tay lunch korbo', now: fixedNow).single;
      expect(der.scheduledAt, DateTime(2026, 6, 14, 13, 30));

      final arai = parser.parse('arai tay client call', now: fixedNow).single;
      expect(arai.scheduledAt, DateTime(2026, 6, 14, 14, 30));
    });

    test('24. rolls past clock times to the next upcoming occurrence', () {
      final eveningNow = DateTime(2026, 6, 14, 18, 0);
      final r1 = parser.parse('sare 5 tay baba ke phone dibo', now: eveningNow).single;
      expect(r1.scheduledAt, DateTime(2026, 6, 15, 17, 30));

      final nightNow = DateTime(2026, 6, 14, 22, 0);
      final r2 = parser.parse('8 tay uthbo', now: nightNow).single;
      expect(r2.scheduledAt, DateTime(2026, 6, 15, 8, 0));
    });

    test('25. disambiguates clock times using time-of-day anchors and AM/PM', () {
      // "sokal 5 tay" at 09:00 -> 05:00 already passed -> tomorrow 05:00.
      final sokal5 = parser.parse('sokal 5 tay uthbo', now: fixedNow).single;
      expect(sokal5.scheduledAt, DateTime(2026, 6, 15, 5, 0));

      // "raat 9 tay" -> today 21:00.
      final raat9 = parser.parse('raat 9 tay oshudh khabo', now: fixedNow).single;
      expect(raat9.scheduledAt, DateTime(2026, 6, 14, 21, 0));

      // "aaj raat 12 tay" -> midnight tonight (00:00 of June 15).
      final midnight = parser.parse('aaj raat 12 tay birthday wish korbo', now: fixedNow).single;
      expect(midnight.scheduledAt, DateTime(2026, 6, 15, 0, 0));

      // Explicit AM/PM & mixed English.
      final englishPm = parser
          .parse('tomorrow 3:30 pm e client er sathe zoom meeting', now: fixedNow)
          .single;
      expect(englishPm.scheduledAt, DateTime(2026, 6, 15, 15, 30));
    });

    test('26. parses Bangla Unicode clock idioms (সাড়ে, পৌনে, সোয়া)', () {
      final pone = parser.parse('পৌনে ৬টায় ওষুধ খাবো', now: fixedNow).single;
      expect(pone.scheduledAt, DateTime(2026, 6, 14, 17, 45));
      expect(pone.category, ReminderCategory.medicine);

      final soya = parser.parse('সোয়া ৬টায় বাসায় ফিরবো', now: fixedNow).single;
      expect(soya.scheduledAt, DateTime(2026, 6, 14, 18, 15));
    });
  });

  group('Relative durations', () {
    test('27. parses "30 minute por"', () {
      final r = parser.parse('30 minute por chula bondho korbo', now: fixedNow).single;
      expect(r.scheduledAt, DateTime(2026, 6, 14, 9, 30));
      expect(r.title, 'chula bondho korbo');
    });

    test('28. parses "2 ghonta por"', () {
      final r = parser.parse('2 ghonta por oshudh khabo', now: fixedNow).single;
      expect(r.scheduledAt, DateTime(2026, 6, 14, 11, 0));
      expect(r.title, 'oshudh khabo');
      expect(r.category, ReminderCategory.medicine);
    });

    test('29. parses "adha ghonta por" and compound hour+minute durations', () {
      final adha = parser.parse('adha ghonta por phone dibo', now: fixedNow).single;
      expect(adha.scheduledAt, DateTime(2026, 6, 14, 9, 30));

      final compound = parser
          .parse('1 ghonta 30 minute por cake check korbo', now: fixedNow)
          .single;
      expect(compound.scheduledAt, DateTime(2026, 6, 14, 10, 30));
    });

    test('30. parses Bangla Unicode durations and N-day offset with anchor', () {
      final bnMin = parser.parse('৩০ মিনিট পর চা বানাবো', now: fixedNow).single;
      expect(bnMin.scheduledAt, DateTime(2026, 6, 14, 9, 30));
      expect(bnMin.title, 'চা বানাবো');

      final bnAdha = parser.parse('আধা ঘণ্টা পর ফোন দিবো', now: fixedNow).single;
      expect(bnAdha.scheduledAt, DateTime(2026, 6, 14, 9, 30));

      final daysWithAnchor = parser
          .parse('3 din por sokale doctor dekhabo', now: fixedNow)
          .single;
      expect(daysWithAnchor.scheduledAt, DateTime(2026, 6, 17, 8, 0));
      expect(daysWithAnchor.title, 'doctor dekhabo');
    });
  });

  group('Recurring patterns', () {
    test('31. parses daily recurrence "protidin sokale oshudh khabo"', () {
      final r = parser.parse('protidin sokale oshudh khabo', now: fixedNow).single;
      expect(r.recurrence, const RecurrenceRule.daily());
      // sokal (08:00) already passed at 09:00 -> next occurrence is tomorrow 08:00.
      expect(r.scheduledAt, DateTime(2026, 6, 15, 8, 0));
      expect(r.title, 'oshudh khabo');
      expect(r.category, ReminderCategory.medicine);
    });

    test('32. parses weekly weekday recurrence "proti shukrobar bikal 5 tay meeting"', () {
      final r = parser
          .parse('proti shukrobar bikal 5 tay meeting', now: fixedNow)
          .single;
      expect(r.recurrence, const RecurrenceRule.weekly(weekday: DateTime.friday));
      expect(r.scheduledAt, DateTime(2026, 6, 19, 17, 0));
      expect(r.title, 'meeting');
    });

    test('33. parses monthly recurrence "masher 1 tarikh basha vara dibo"', () {
      // fixedNow is June 14 -> 1st of June passed -> July 1, 2026 at 08:00.
      final r = parser
          .parse('masher 1 tarikh basha vara dibo', now: fixedNow)
          .single;
      expect(r.recurrence, const RecurrenceRule.monthly(dayOfMonth: 1));
      expect(r.scheduledAt, DateTime(2026, 7, 1, 8, 0));
      expect(r.title, 'basha vara dibo');
      expect(r.category, ReminderCategory.bills);
    });

    test('34. parses interval-days recurrence "2 din por por gache pani dibo"', () {
      final r = parser.parse('2 din por por gache pani dibo', now: fixedNow).single;
      expect(r.recurrence, const RecurrenceRule.intervalDays(2));
      expect(r.scheduledAt, DateTime(2026, 6, 15, 8, 0));
      expect(r.title, 'gache pani dibo');
      expect(r.needsAiFallback, isFalse);
    });

    test('35. parses Bangla Unicode recurring patterns', () {
      final dailyBn = parser.parse('প্রতিদিন রাত ৯টায় ওষুধ খাবো', now: fixedNow).single;
      expect(dailyBn.recurrence, const RecurrenceRule.daily());
      expect(dailyBn.scheduledAt, DateTime(2026, 6, 14, 21, 0));
      expect(dailyBn.category, ReminderCategory.medicine);

      final monthlyBn = parser
          .parse('মাসের ১৫ তারিখে বিদ্যুৎ বিল দিবো', now: fixedNow)
          .single;
      expect(monthlyBn.recurrence, const RecurrenceRule.monthly(dayOfMonth: 15));
      expect(monthlyBn.scheduledAt, DateTime(2026, 6, 15, 8, 0));
      expect(monthlyBn.category, ReminderCategory.bills);
    });
  });

  group('Multi-task splitting', () {
    test('36. splits compound sentence on "ar" when both clauses have times', () {
      final results = parser.parse(
        'kal sokale gas bill dibo ar bikele baba ke phone dibo',
        now: fixedNow,
      );
      expect(results, hasLength(2));

      expect(results[0].title, 'gas bill dibo');
      expect(results[0].scheduledAt, DateTime(2026, 6, 15, 8, 0));
      expect(results[0].category, ReminderCategory.bills);

      // Second clause inherits "kal" from the first clause.
      expect(results[1].title, 'baba ke phone dibo');
      expect(results[1].scheduledAt, DateTime(2026, 6, 15, 16, 30));
      expect(results[1].category, ReminderCategory.calls);
    });

    test('37. splits Bangla compound sentence on "এবং" and "তারপর"', () {
      final results = parser.parse(
        'সকালে বাজার করবো এবং সন্ধ্যায় বাবাকে ফোন দিবো',
        now: fixedNow,
      );
      expect(results, hasLength(2));
      expect(results[0].category, ReminderCategory.bazar);
      expect(results[0].scheduledAt, DateTime(2026, 6, 15, 8, 0));
      expect(results[1].category, ReminderCategory.calls);
      expect(results[1].scheduledAt, DateTime(2026, 6, 14, 18, 30));
    });

    test('38. does NOT split single-time sentence containing "ar" in item list', () {
      final results = parser.parse('kal sokale chal ar dal kinbo', now: fixedNow);
      expect(results, hasLength(1));
      expect(results.single.title, 'chal ar dal kinbo');
      expect(results.single.scheduledAt, DateTime(2026, 6, 15, 8, 0));
      expect(results.single.category, ReminderCategory.bazar);
    });

    test('39. merges timeless fragment while splitting timed clauses on "tarpor"', () {
      final results = parser.parse(
        'kal sokale chal ar dal kinbo tarpor bikele baba ke phone dibo',
        now: fixedNow,
      );
      expect(results, hasLength(2));
      expect(results[0].title, 'chal ar dal kinbo');
      expect(results[0].scheduledAt, DateTime(2026, 6, 15, 8, 0));
      expect(results[1].title, 'baba ke phone dibo');
      expect(results[1].scheduledAt, DateTime(2026, 6, 15, 16, 30));
    });
  });

  group('Auto-categorization & AI fallback', () {
    test('40. auto-categorizes bills, medicine, bazar, calls, and general', () {
      expect(
        parser.parse('kal wifi bill dibo', now: fixedNow).single.category,
        ReminderCategory.bills,
      );
      expect(
        parser.parse('raate insulin nibo', now: fixedNow).single.category,
        ReminderCategory.medicine,
      );
      expect(
        parser.parse('bikele alu peyaj kinbo', now: fixedNow).single.category,
        ReminderCategory.bazar,
      );
      expect(
        parser.parse('5 tay ammu ke call dibo', now: fixedNow).single.category,
        ReminderCategory.calls,
      );
      expect(
        parser.parse('kal presentation prepare korbo', now: fixedNow).single.category,
        ReminderCategory.general,
      );
    });

    test('41. flags needsAiFallback: true when no time/date is detected', () {
      final r1 = parser.parse('gas bill dite hobe', now: fixedNow).single;
      expect(r1.needsAiFallback, isTrue);
      expect(r1.scheduledAt, isNull);
      expect(r1.title, 'gas bill dite hobe');
      expect(r1.category, ReminderCategory.bills);

      final r2 = parser.parse('আমার পাসপোর্ট রিনিউ করতে হবে', now: fixedNow).single;
      expect(r2.needsAiFallback, isTrue);
      expect(r2.scheduledAt, isNull);
      expect(r2.category, ReminderCategory.general);
    });
  });

  group('Real-world Google bn_BD STT transcripts', () {
    test('42. parses spoken hour + minute without colon ("৫টা ৩০ মিনিটে", "সকাল ৮টা ১৫")', () {
      final r1 = parser
          .parse('৫টা ৩০ মিনিটে বাবাকে ফোন দিবো', now: fixedNow)
          .single;
      expect(r1.scheduledAt, DateTime(2026, 6, 14, 17, 30));
      expect(r1.title, 'বাবাকে ফোন দিবো');
      expect(r1.category, ReminderCategory.calls);

      final r2 = parser
          .parse('সকাল ৮টা ১৫ মিনিটে গ্যাস বিল দিতে হবে', now: fixedNow)
          .single;
      expect(r2.scheduledAt, DateTime(2026, 6, 15, 8, 15));
      expect(r2.title, 'গ্যাস বিল দিতে হবে');
      expect(r2.category, ReminderCategory.bills);
    });

    test('43. parses colloquial Bangla hours ("দুটোয়", "তিনটে"), dot time, and Bangla AM/PM', () {
      final r1 = parser.parse('দুটোয় লাঞ্চ করবো', now: fixedNow).single;
      expect(r1.scheduledAt, DateTime(2026, 6, 14, 14, 0));
      expect(r1.title, 'লাঞ্চ করবো');

      final r2 = parser.parse('৫.৩০ পিএম ডাক্তার দেখাবো', now: fixedNow).single;
      expect(r2.scheduledAt, DateTime(2026, 6, 14, 17, 30));
      expect(r2.title, 'ডাক্তার দেখাবো');
      expect(r2.category, ReminderCategory.medicine);
    });

    test('44. strips conversational Bangla & English reminder boilerplate cleanly', () {
      final r1 = parser
          .parse('আমাকে ৫ মিনিট পর মনে করিয়ে দিও চা বানাতে হবে', now: fixedNow)
          .single;
      expect(r1.scheduledAt, DateTime(2026, 6, 14, 9, 5));
      expect(r1.title, 'চা বানাতে হবে');

      final r2 = parser
          .parse('remind me after 10 minutes to call baba', now: fixedNow)
          .single;
      expect(r2.scheduledAt, DateTime(2026, 6, 14, 9, 10));
      expect(r2.title, 'call baba');
      expect(r2.category, ReminderCategory.calls);
    });

    test('45. parses seconds duration, possessive days, bare anchor hour, and tarikh date', () {
      final sec = parser.parse('৩০ সেকেন্ড পর চুলা বন্ধ করবো', now: fixedNow).single;
      expect(sec.scheduledAt, DateTime(2026, 6, 14, 9, 0, 30));
      expect(sec.title, 'চুলা বন্ধ করবো');

      final bareAnchor = parser.parse('কালকের সকাল ৮ গ্যাস বিল', now: fixedNow).single;
      expect(bareAnchor.scheduledAt, DateTime(2026, 6, 15, 8, 0));
      expect(bareAnchor.title, 'গ্যাস বিল');
      expect(bareAnchor.category, ReminderCategory.bills);

      final tarikh = parser.parse('১৫ তারিখে বিদ্যুৎ বিল দিবো', now: fixedNow).single;
      expect(tarikh.scheduledAt, DateTime(2026, 6, 15, 8, 0));
      expect(tarikh.title, 'বিদ্যুৎ বিল দিবো');
      expect(tarikh.recurrence, isNull);
    });
  });
}
