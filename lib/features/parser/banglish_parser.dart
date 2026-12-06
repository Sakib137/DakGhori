import '../../core/constants/banglish_lexicon.dart';
import 'models/parsed_reminder.dart';
import 'models/prayer_times_config.dart';
import 'models/time_anchor_config.dart';
import 'utils/bangla_normalizer.dart';

/// Pure-Dart offline Bangla, Banglish, and mixed-English NLP reminder parser.
///
/// Zero Flutter dependencies — safe to run in isolates, CLI tools, and unit
/// tests without widget bindings.
class BanglishParser {
  const BanglishParser();

  static const String _wordChar = r'a-zA-Z0-9_\u0980-\u09FF';
  static const String _lb = '(?<![$_wordChar])';
  static const String _rb = '(?![$_wordChar])';

  static String _wb(String pattern) => '$_lb(?:$pattern)$_rb';

  static final String _numWordPattern = () {
    final keys = BanglishLexicon.numberWords.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return keys.map(RegExp.escape).join('|');
  }();

  static final String _weekdayPattern = () {
    final keys = BanglishLexicon.weekdays.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return keys.map(RegExp.escape).join('|');
  }();

  static final String _relativeDayPattern = () {
    final keys = BanglishLexicon.relativeDayOffsets.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return keys.map(RegExp.escape).join('|');
  }();

  // Multi-task splitting conjunctions.
  static final RegExp _conjunctionRegex = RegExp(
    _wb(r'tarpor|erpor|and|then|ar|aar|এবং|আর|তারপর|এরপর'),
    caseSensitive: false,
  );

  // Recurrence regexes.
  static final RegExp _intervalDaysRecurrenceRegex = RegExp(
    '$_lb(\\d+|$_numWordPattern)\\s*(?:din|দিন)\\s*(?:por\\s*por|পর\\s*পর|পরপর)$_rb',
    caseSensitive: false,
  );
  static final RegExp _everyNDaysRegex = RegExp(
    '$_lb(?:every)\\s+(\\d+|$_numWordPattern)\\s+days?$_rb',
    caseSensitive: false,
  );
  static final RegExp _monthlyRecurrenceRegex = RegExp(
    '$_lb(?:(?:proti|protyek|প্রতি|প্রত্যেক)\\s+)?(?:masher|maser|মাসের)\\s+(\\d{1,2})\\s*(?:tarikhe|tarikh|তারিখে|তারিখ)$_rb',
    caseSensitive: false,
  );
  static final RegExp _monthlyAltRegex = RegExp(
    '$_lb(?:proti\\s+mashe|প্রতি\\s+মাসে|monthly)\\s+(?:on\\s+)?(\\d{1,2})(?:st|nd|rd|th)?$_rb',
    caseSensitive: false,
  );
  static final RegExp _weeklyWeekdayRecurrenceRegex = RegExp(
    '$_lb(?:proti|protyek|every|প্রতি|প্রত্যেক)\\s+($_weekdayPattern)$_rb',
    caseSensitive: false,
  );
  static final RegExp _dailyRecurrenceRegex = RegExp(
    _wb(r'protidin|proti\s+din|roj|daily|every\s*day|প্রতিদিন|রোজ|প্রত্যেক\s*দিন'),
    caseSensitive: false,
  );
  static final RegExp _weeklyGenericRecurrenceRegex = RegExp(
    _wb(r'proti\s+shoptah[eo]?|proti\s+soptah[eo]?|weekly|every\s+week|প্রতি\s+সপ্তাহে?'),
    caseSensitive: false,
  );

  // Relative duration regexes.
  static final RegExp _compoundDurationRegex = RegExp(
    '$_lb(\\d+|$_numWordPattern)\\s*(?:ghonta|ghanta|hrs?|hours?|ঘণ্টা|ঘন্টা)\\s*(\\d+|$_numWordPattern)\\s*(?:minutes?|mins?|মিনিট)\\s*(?:por|pore|later|পর|পরে)$_rb',
    caseSensitive: false,
  );
  static final RegExp _halfHourDurationRegex = RegExp(
    _wb(
      r'(?:adha|adh|আধা|আধ)\s*(?:ghonta|ghanta|ঘণ্টা|ঘন্টা)\s*(?:por|pore|পর|পরে)|'
      r'(?:in|after)\s+half\s+(?:an\s+)?hour|'
      r'half\s+(?:an\s+)?hour(?:\s+later)?',
    ),
    caseSensitive: false,
  );
  static final RegExp _oneAndHalfHourDurationRegex = RegExp(
    _wb(r'(?:der|dera|দেড়|দের)\s*(?:ghonta|ghanta|ঘণ্টা|ঘন্টা)\s*(?:por|pore|পর|পরে)'),
    caseSensitive: false,
  );
  static final RegExp _twoAndHalfHourDurationRegex = RegExp(
    _wb(r'(?:arai|আড়াই|আরাই)\s*(?:ghonta|ghanta|ঘণ্টা|ঘন্টা)\s*(?:por|pore|পর|পরে)'),
    caseSensitive: false,
  );
  static final RegExp _hourDurationRegex = RegExp(
    '$_lb(\\d+|$_numWordPattern)\\s*(?:ghonta|ghanta|hrs?|hours?|ঘণ্টা|ঘন্টা)\\s*(?:er\\s+moddhe|এর\\s+মধ্যে|por|pore|later|পর|পরে)$_rb',
    caseSensitive: false,
  );
  static final RegExp _inOrAfterHourDurationRegex = RegExp(
    '$_lb(?:in|after)\\s+(\\d+|$_numWordPattern)\\s*(?:hrs?|hours?)$_rb',
    caseSensitive: false,
  );
  static final RegExp _minuteDurationRegex = RegExp(
    '$_lb(\\d+|$_numWordPattern)\\s*(?:minutes?|mins?|মিনিটের|মিনিট)\\s*(?:er\\s+moddhe|এর\\s+মধ্যে|মধ্যে|por|pore|later|পর|পরে)$_rb',
    caseSensitive: false,
  );
  static final RegExp _inOrAfterMinuteDurationRegex = RegExp(
    '$_lb(?:in|after)\\s+(\\d+|$_numWordPattern)\\s*(?:minutes?|mins?)$_rb',
    caseSensitive: false,
  );
  static final RegExp _secondDurationRegex = RegExp(
    '$_lb(\\d+|$_numWordPattern)\\s*(?:seconds?|secs?|সেকেন্ডের|সেকেন্ড)\\s*(?:er\\s+moddhe|এর\\s+মধ্যে|মধ্যে|por|pore|later|পর|পরে)$_rb',
    caseSensitive: false,
  );
  static final RegExp _inOrAfterSecondDurationRegex = RegExp(
    '$_lb(?:in|after)\\s+(\\d+|$_numWordPattern)\\s*(?:seconds?|secs?)$_rb',
    caseSensitive: false,
  );
  static final RegExp _dayDurationRegex = RegExp(
    '$_lb(\\d+|$_numWordPattern)\\s*(?:din|days?|দিন)\\s*(?:por|pore|later|পর|পরে)$_rb',
    caseSensitive: false,
  );

  // Prayer-time regex.
  static final RegExp _prayerRegex = RegExp(
    '$_lb'
    '(fajrer|fajr|fajar|fojorer|fojor|ফজরের|ফজরে|ফজর|'
    'johrer|johorer|johr|johor|dhuhr|zuhr|zohr|যোহরের|যোহরে|যোহর|জোহরের|জোহরে|জোহর|'
    'asorer|asrer|asr|asor|আসরের|আসরে|আসর|'
    'maghriber|magriber|maghrib|magrib|মাগরিবের|মাগরিবে|মাগরিব|'
    'ishar|eshar|isha|esha|এশার|এশায়|এশা|ইশার|ইশায়|ইশা|'
    'jummar|jumar|jummah|jumma|juma|জুম্মার|জুমার|জুম্মা|জুমা)'
    '(?:\\s+(?:namajer|namazer|namaj|namaz|নামাজের|নামাযের|নামাজ|নামায))?'
    '(?:\\s+(?:er|এর))?'
    '(?:\\s+(\\d+|$_numWordPattern)\\s*(?:minutes?|mins?|মিনিট))?'
    '(?:\\s+(por|pore|after|age|agey|before|e|পর|পরে|আগে|এ))?'
    '$_rb',
    caseSensitive: false,
  );

  // Clock idiom & time regexes.
  static final RegExp _sareRegex = RegExp(
    '$_lb(?:sare|share|সাড়ে|সারে)\\s*(\\d{1,2}|$_numWordPattern)\\s*(?:tar\\s+sh?omoy|tay|ta|te|baje|টার\\s+সময়|টায়|টা|টে|টো|বাজে)?(?:\\s*(am|pm))?$_rb',
    caseSensitive: false,
  );
  static final RegExp _poneRegex = RegExp(
    '$_lb(?:pone|poune|পৌনে)\\s*(\\d{1,2}|$_numWordPattern)\\s*(?:tar\\s+sh?omoy|tay|ta|te|baje|টার\\s+সময়|টায়|টা|টে|টো|বাজে)?(?:\\s*(am|pm))?$_rb',
    caseSensitive: false,
  );
  static final RegExp _soyaRegex = RegExp(
    '$_lb(?:soya|shoya|sowa|সোয়া|সওয়া)\\s*(\\d{1,2}|$_numWordPattern)\\s*(?:tar\\s+sh?omoy|tay|ta|te|baje|টার\\s+সময়|টায়|টা|টে|টো|বাজে)?(?:\\s*(am|pm))?$_rb',
    caseSensitive: false,
  );
  static final RegExp _derTaRegex = RegExp(
    '$_lb(?:der|dera|দেড়|দের)\\s*(?:tar\\s+sh?omoy|tay|ta|টার\\s+সময়|টায়|টা|বাজে)(?:\\s*(am|pm))?$_rb',
    caseSensitive: false,
  );
  static final RegExp _araiTaRegex = RegExp(
    '$_lb(?:arai|আড়াই|আরাই)\\s*(?:tar\\s+sh?omoy|tay|ta|টার\\s+সময়|টায়|টা|বাজে)(?:\\s*(am|pm))?$_rb',
    caseSensitive: false,
  );

  // Spoken hour + minute without colon (common in Google bn_BD STT):
  // e.g. "৫টা ৩০ মিনিটে", "সকাল ৮টা ১৫", "5 ta 30", "পাঁচটা ত্রিশ মিনিটে".
  static final RegExp _hourTaMinuteRegex = RegExp(
    '$_lb(\\d{1,2}|$_numWordPattern)\\s*(?:tay|ta|টায়|টা|টো|টে)\\s*(\\d{1,2}|$_numWordPattern)(?:\\s*(?:minutes?|mins?|মিনিটে|মিনিট|e|এ))?(?:\\s*(am|pm))?$_rb',
    caseSensitive: false,
  );

  // Colon or dot time: "5:30 e", "৫:৩০ টায়", "5.30 pm", "৫.৩০ টায়".
  static final RegExp _colonOrDotTimeRegex = RegExp(
    '$_lb(?:at\\s+)?(\\d{1,2})[:.](\\d{2})(?:\\s*(am|pm))?(?:\\s*(?:tar\\s+sh?omoy|tay|ta|te|e|baje|টার\\s+সময়|টায়|টা|এ|তে|বাজে))?$_rb',
    caseSensitive: false,
  );

  static final RegExp _numericHourWithMarkerRegex = RegExp(
    '$_lb(\\d{1,2})\\s*(?:tar\\s+sh?omoy|tay|ta|baje|টার\\s+সময়|টায়|টা|টার|টো|টে|বাজে)(?:\\s*(am|pm))?$_rb',
    caseSensitive: false,
  );
  static final RegExp _numericHourAmPmRegex = RegExp(
    '$_lb(?:at\\s+)?(\\d{1,2})\\s*(am|pm)$_rb',
    caseSensitive: false,
  );
  static final RegExp _atNumericHourRegex = RegExp(
    '$_lb(?:at)\\s+(\\d{1,2})$_rb',
    caseSensitive: false,
  );

  // Spoken hour word with marker ("pach tay", "পাঁচটায়", "দুটোয়", "তিনটে", "আটটা").
  static final RegExp _wordHourWithMarkerRegex = RegExp(
    '$_lb(ek|dui|tin|char|pach|paach|choy|chhoy|sat|saat|shat|at|aat|noy|noi|dosh|egaro|baro|'
    'এক|দুই|দু|তিন|চার|পাঁচ|পাচ|ছয়|ছ|সাত|আট|নয়|ন|দশ|এগারো|এগার|বারো|বার)'
    '\\s*(?:tar\\s+sh?omoy|tay|ta|টার\\s+সময়|টায়|টা|টার|টোয়|টো|টেয়|টে|বাজে)(?:\\s*(am|pm))?$_rb',
    caseSensitive: false,
  );

  // Bare clock number right after a time-of-day anchor: e.g. "রাত ৯ ওষুধ", "sokal 8 gas bill".
  static final RegExp _anchorPlusBareHourRegex = RegExp(
    '$_lb(sokalbelay|sokal\\s+bela|sokaler|sokale|shokale|sokal|shokal|bhorer|bhore|bhor|morning|'
    'সকালবেলায়|সকালবেলা|সকালের|সকালে|সকাল|ভোরের|ভোরে|ভোর|'
    'dupurbelay|dupur\\s+bela|dupurer|dupure|dupur|noon|afternoon|'
    'দুপুরবেলায়|দুপুরবেলা|দুপুরের|দুপুরে|দুপুর|'
    'bikalbelay|bikelbelay|bikaler|bikeler|bikale|bikele|bikal|bikel|'
    'বিকালবেলায়|বিকেলবেলায়|বিকালের|বিকেলের|বিকালে|বিকেলে|বিকাল|বিকেল|'
    'sondhabelay|shondhabelay|sondhar|sondhay|shondhay|sondha|shondha|sondhe|evening|'
    'সন্ধ্যাবেলায়|সন্ধ্যাবেলা|সন্ধ্যার|সন্ধ্যায়|সন্ধ্যা|সন্ধেবেলা|সন্ধেয়|সন্ধে|'
    'raatbelay|ratbelay|raater|rater|raate|rate|raat|rat|raatre|tonight|night|'
    'রাতবেলায়|রাতবেলা|রাতের|রাতে|রাত্রে|রাত্রিতে|রাত্রি|রাত)'
    '\\s+(\\d{1,2})(?!\\s*(?:minutes?|mins?|ghonta|ghanta|hrs?|hours?|din|days?|seconds?|secs?|tarikh|kg|taka|মিনিট|ঘণ্টা|ঘন্টা|দিন|সেকেন্ড|তারিখ|কেজি|টাকা))$_rb',
    caseSensitive: false,
  );

  // Time-of-day anchor regexes.
  static final RegExp _sokalRegex = RegExp(
    _wb(
      r'sokalbelay|sokal\s+bela|sokaler|sokale|shokale|sokal|shokal|bhorer|bhore|bhor|morning|'
      r'সকালবেলায়|সকালবেলা|সকালের|সকালে|সকাল|ভোরবেলায়|ভোরবেলা|ভোরের|ভোরে|ভোর',
    ),
    caseSensitive: false,
  );
  static final RegExp _dupurRegex = RegExp(
    _wb(
      r'dupurbelay|dupur\s+bela|dupurer|dupure|dupur|noon|afternoon|'
      r'দুপুরবেলায়|দুপুরবেলা|দুপুরের|দুপুরে|দুপুর',
    ),
    caseSensitive: false,
  );
  static final RegExp _bikalRegex = RegExp(
    _wb(
      r'bikalbelay|bikelbelay|bikal\s+bela|bikel\s+bela|bikaler|bikeler|bikale|bikele|bikal|bikel|'
      r'বিকালবেলায়|বিকেলবেলায়|বিকালবেলা|বিকেলবেলা|বিকালের|বিকেলের|বিকালে|বিকেলে|বিকাল|বিকেল',
    ),
    caseSensitive: false,
  );
  static final RegExp _sondhaRegex = RegExp(
    _wb(
      r'sondhabelay|shondhabelay|sondha\s+bela|sondhar|sondhay|shondhay|sondha|shondha|sondhe|evening|'
      r'সন্ধ্যাবেলায়|সন্ধ্যাবেলা|সন্ধ্যার|সন্ধ্যায়|সন্ধ্যা|সন্ধেবেলায়|সন্ধেবেলা|সন্ধেয়|সন্ধে',
    ),
    caseSensitive: false,
  );
  static final RegExp _raatRegex = RegExp(
    _wb(
      r'raatbelay|ratbelay|raat\s+bela|raater|rater|raate|rate|raatre|raat|rat|tonight|night|'
      r'রাতবেলায়|রাতবেলা|রাতের|রাতে|রাত্রে|রাত্রিতে|রাত্রি|রাত|মধ্যরাতে|মধ্যরাত',
    ),
    caseSensitive: false,
  );

  // Non-recurring calendar day-of-month ("১৫ তারিখে", "15 tarikh").
  static final RegExp _dayOfMonthRegex = RegExp(
    '$_lb(\\d{1,2})\\s*(?:tarikhe|tarikh|তারিখে|তারিখ)$_rb',
    caseSensitive: false,
  );

  // Relative day & weekday regexes.
  static final RegExp _multiWordRelativeDayRegex = RegExp(
    _wb(r'day\s+after\s+tomorrow|agami\s+kal|আগামী\s+কাল|আগামী\s+পরশু|this\s+evening|this\s+morning|this\s+afternoon'),
    caseSensitive: false,
  );
  static final RegExp _relativeDayRegex = RegExp(
    '$_lb($_relativeDayPattern)$_rb',
    caseSensitive: false,
  );
  static final RegExp _weekdayRegex = RegExp(
    '$_lb(?:(?:agami|next|samner|ei|আগামী|সামনের|এই)\\s+)?($_weekdayPattern)$_rb',
    caseSensitive: false,
  );

  /// Parses [input] into one or more [ParsedReminder] objects using offline
  /// Bangla/Banglish rules.
  List<ParsedReminder> parse(
    String input, {
    required DateTime now,
    TimeAnchorConfig? anchors,
    PrayerTimesConfig? prayerTimes,
  }) {
    final normalized = BanglaNormalizer.normalize(input);
    if (normalized.isEmpty) return const [];

    final effectiveAnchors = anchors ?? const TimeAnchorConfig.defaults();
    final clauses = _splitClauses(normalized);

    final results = <ParsedReminder>[];
    DateTime? inheritedDate;

    for (final clause in clauses) {
      final parsed = _parseClause(
        clause,
        now: now,
        anchors: effectiveAnchors,
        prayerTimes: prayerTimes,
        inheritedDate: inheritedDate,
      );
      results.add(parsed.reminder);
      if (parsed.explicitDate != null) {
        inheritedDate = parsed.explicitDate;
      }
    }

    return results;
  }

  /// Splits compound sentences on `ar` / `এবং` / `tarpor` ONLY when at least
  /// two clauses contain independent temporal expressions.
  List<String> _splitClauses(String normalized) {
    final matches = _conjunctionRegex.allMatches(normalized).toList();
    if (matches.isEmpty) return [normalized];

    final parts = <String>[];
    final separators = <String>[];
    var cursor = 0;

    for (final m in matches) {
      parts.add(normalized.substring(cursor, m.start).trim());
      separators.add(normalized.substring(m.start, m.end).trim());
      cursor = m.end;
    }
    parts.add(normalized.substring(cursor).trim());

    final hasSignal = parts.map((p) => _extractSignals(p).hasTemporalSignal).toList();
    final timedCount = hasSignal.where((v) => v).length;
    if (timedCount < 2) {
      return [normalized];
    }

    final merged = <String>[];
    var leadingBuffer = '';

    for (var i = 0; i < parts.length; i++) {
      final part = parts[i];
      if (part.isEmpty) continue;

      if (hasSignal[i]) {
        if (leadingBuffer.isNotEmpty) {
          final sep = i > 0 ? separators[i - 1] : '';
          merged.add('$leadingBuffer $sep $part'.trim());
          leadingBuffer = '';
        } else {
          merged.add(part);
        }
      } else {
        if (merged.isEmpty) {
          final sep = leadingBuffer.isNotEmpty && i > 0 ? ' ${separators[i - 1]} ' : '';
          leadingBuffer = '$leadingBuffer$sep$part'.trim();
        } else {
          final sep = i > 0 ? separators[i - 1] : '';
          merged[merged.length - 1] = '${merged.last} $sep $part'.trim();
        }
      }
    }

    if (leadingBuffer.isNotEmpty) {
      if (merged.isEmpty) {
        merged.add(leadingBuffer);
      } else {
        merged[merged.length - 1] = '${merged.last} $leadingBuffer'.trim();
      }
    }

    return merged.where((s) => s.isNotEmpty).toList();
  }

  _ClauseResult _parseClause(
    String clause, {
    required DateTime now,
    required TimeAnchorConfig anchors,
    required PrayerTimesConfig? prayerTimes,
    required DateTime? inheritedDate,
  }) {
    final signals = _extractSignals(clause);
    final category = _detectCategory(clause);
    final extractedTitle = _extractTitle(clause, signals.consumedSpans);
    final title = extractedTitle.isEmpty ? clause : extractedTitle;

    if (!signals.hasTemporalSignal) {
      return _ClauseResult(
        reminder: ParsedReminder(
          title: title,
          rawInput: clause,
          scheduledAt: null,
          category: category,
          recurrence: null,
          needsAiFallback: true,
        ),
        explicitDate: null,
      );
    }

    final resolved = _resolveDateTime(
      signals,
      now: now,
      anchors: anchors,
      prayerTimes: prayerTimes,
      inheritedDate: inheritedDate,
    );

    return _ClauseResult(
      reminder: ParsedReminder(
        title: title,
        rawInput: clause,
        scheduledAt: resolved.scheduledAt,
        category: category,
        recurrence: signals.recurrence,
        needsAiFallback: false,
      ),
      explicitDate: resolved.explicitDate,
    );
  }

  _TemporalSignals _extractSignals(String text) {
    final consumed = <_Span>[];

    bool overlaps(int start, int end) =>
        consumed.any((s) => start < s.end && end > s.start);

    void consume(Match m) => consumed.add(_Span(m.start, m.end));

    // 1. Recurrence patterns.
    RecurrenceRule? recurrence;
    int? targetWeekday;
    int? explicitDayOfMonth;

    for (final m in _intervalDaysRecurrenceRegex.allMatches(text)) {
      if (overlaps(m.start, m.end)) continue;
      final n = BanglaNormalizer.parseNumberToken(m.group(1)!);
      if (n != null && n > 0) {
        recurrence = RecurrenceRule.intervalDays(n);
        consume(m);
        break;
      }
    }

    if (recurrence == null) {
      for (final m in _everyNDaysRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        final n = BanglaNormalizer.parseNumberToken(m.group(1)!);
        if (n != null && n > 0) {
          recurrence = RecurrenceRule.intervalDays(n);
          consume(m);
          break;
        }
      }
    }

    if (recurrence == null) {
      for (final m in _monthlyRecurrenceRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        final day = int.tryParse(m.group(1)!);
        if (day != null && day >= 1 && day <= 31) {
          recurrence = RecurrenceRule.monthly(dayOfMonth: day);
          consume(m);
          break;
        }
      }
    }

    if (recurrence == null) {
      for (final m in _monthlyAltRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        final day = int.tryParse(m.group(1)!);
        if (day != null && day >= 1 && day <= 31) {
          recurrence = RecurrenceRule.monthly(dayOfMonth: day);
          consume(m);
          break;
        }
      }
    }

    if (recurrence == null) {
      for (final m in _weeklyWeekdayRecurrenceRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        final wd = BanglishLexicon.weekdays[m.group(1)!.toLowerCase()];
        if (wd != null) {
          recurrence = RecurrenceRule.weekly(weekday: wd);
          targetWeekday = wd;
          consume(m);
          break;
        }
      }
    }

    if (recurrence == null) {
      for (final m in _dailyRecurrenceRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        recurrence = const RecurrenceRule.daily();
        consume(m);
        break;
      }
    }

    if (recurrence == null) {
      for (final m in _weeklyGenericRecurrenceRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        recurrence = const RecurrenceRule.weekly();
        consume(m);
        break;
      }
    }

    // 2. Prayer-time anchors (before relative durations so phrases like
    // "Ishar 30 minute por" bind the offset to the prayer rather than `now`).
    _PrayerSignal? prayerSignal;
    for (final m in _prayerRegex.allMatches(text)) {
      if (overlaps(m.start, m.end)) continue;
      final anchor = _mapPrayerToken(m.group(1)!.toLowerCase());
      if (anchor == null) continue;

      final explicitOffsetNum = m.group(2) != null
          ? BanglaNormalizer.parseNumberToken(m.group(2)!)
          : null;
      final relation = m.group(3)?.toLowerCase();

      final _PrayerRelation parsedRelation;
      if (relation == 'por' ||
          relation == 'pore' ||
          relation == 'after' ||
          relation == 'পর' ||
          relation == 'পরে') {
        parsedRelation = _PrayerRelation.after;
      } else if (relation == 'age' ||
          relation == 'agey' ||
          relation == 'before' ||
          relation == 'আগে') {
        parsedRelation = _PrayerRelation.before;
      } else {
        parsedRelation = _PrayerRelation.exact;
      }

      prayerSignal = _PrayerSignal(
        anchor: anchor,
        relation: parsedRelation,
        explicitOffsetMinutes: explicitOffsetNum,
      );
      if (anchor == PrayerAnchor.jumma && targetWeekday == null) {
        targetWeekday = DateTime.friday;
      }
      consume(m);
      break;
    }

    // 3. Relative durations (hours, minutes, seconds, days).
    Duration? relativeDuration;
    int? explicitDayOffset;

    for (final m in _compoundDurationRegex.allMatches(text)) {
      if (overlaps(m.start, m.end)) continue;
      final h = BanglaNormalizer.parseNumberToken(m.group(1)!);
      final min = BanglaNormalizer.parseNumberToken(m.group(2)!);
      if (h != null && min != null) {
        relativeDuration = Duration(hours: h, minutes: min);
        consume(m);
        break;
      }
    }

    if (relativeDuration == null) {
      for (final m in _halfHourDurationRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        relativeDuration = const Duration(minutes: 30);
        consume(m);
        break;
      }
    }

    if (relativeDuration == null) {
      for (final m in _oneAndHalfHourDurationRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        relativeDuration = const Duration(minutes: 90);
        consume(m);
        break;
      }
    }

    if (relativeDuration == null) {
      for (final m in _twoAndHalfHourDurationRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        relativeDuration = const Duration(minutes: 150);
        consume(m);
        break;
      }
    }

    if (relativeDuration == null) {
      for (final regex in [_hourDurationRegex, _inOrAfterHourDurationRegex]) {
        for (final m in regex.allMatches(text)) {
          if (overlaps(m.start, m.end)) continue;
          final h = BanglaNormalizer.parseNumberToken(m.group(1)!);
          if (h != null && h > 0) {
            relativeDuration = Duration(hours: h);
            consume(m);
            break;
          }
        }
        if (relativeDuration != null) break;
      }
    }

    if (relativeDuration == null) {
      for (final regex in [
        _minuteDurationRegex,
        _inOrAfterMinuteDurationRegex,
      ]) {
        for (final m in regex.allMatches(text)) {
          if (overlaps(m.start, m.end)) continue;
          final min = BanglaNormalizer.parseNumberToken(m.group(1)!);
          if (min != null && min > 0) {
            relativeDuration = Duration(minutes: min);
            consume(m);
            break;
          }
        }
        if (relativeDuration != null) break;
      }
    }

    if (relativeDuration == null) {
      for (final regex in [
        _secondDurationRegex,
        _inOrAfterSecondDurationRegex,
      ]) {
        for (final m in regex.allMatches(text)) {
          if (overlaps(m.start, m.end)) continue;
          final sec = BanglaNormalizer.parseNumberToken(m.group(1)!);
          if (sec != null && sec > 0) {
            relativeDuration = Duration(seconds: sec);
            consume(m);
            break;
          }
        }
        if (relativeDuration != null) break;
      }
    }

    if (relativeDuration == null) {
      for (final m in _dayDurationRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        final d = BanglaNormalizer.parseNumberToken(m.group(1)!);
        if (d != null && d > 0) {
          explicitDayOffset = d;
          consume(m);
          break;
        }
      }
    }

    // 4. Clock times & local idioms.
    _ClockSignal? clockSignal;
    TimeOfDayAnchor? timeAnchor;
    var impliedTonight = false;

    // 4a. sare X -> X:30
    for (final m in _sareRegex.allMatches(text)) {
      if (overlaps(m.start, m.end)) continue;
      final h = BanglaNormalizer.parseNumberToken(m.group(1)!);
      if (h != null && h >= 1 && h <= 12) {
        clockSignal = _ClockSignal(
          hour: h,
          minute: 30,
          meridiem: m.group(2)?.toLowerCase(),
        );
        consume(m);
        break;
      }
    }

    // 4b. pone X -> (X - 1):45
    if (clockSignal == null) {
      for (final m in _poneRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        final h = BanglaNormalizer.parseNumberToken(m.group(1)!);
        if (h != null && h >= 1 && h <= 12) {
          final resolvedHour = h == 1 ? 12 : h - 1;
          clockSignal = _ClockSignal(
            hour: resolvedHour,
            minute: 45,
            meridiem: m.group(2)?.toLowerCase(),
          );
          consume(m);
          break;
        }
      }
    }

    // 4c. soya X -> X:15
    if (clockSignal == null) {
      for (final m in _soyaRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        final h = BanglaNormalizer.parseNumberToken(m.group(1)!);
        if (h != null && h >= 1 && h <= 12) {
          clockSignal = _ClockSignal(
            hour: h,
            minute: 15,
            meridiem: m.group(2)?.toLowerCase(),
          );
          consume(m);
          break;
        }
      }
    }

    // 4d. der ta -> 1:30
    if (clockSignal == null) {
      for (final m in _derTaRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        clockSignal = _ClockSignal(
          hour: 1,
          minute: 30,
          meridiem: m.group(1)?.toLowerCase(),
        );
        consume(m);
        break;
      }
    }

    // 4e. arai ta -> 2:30
    if (clockSignal == null) {
      for (final m in _araiTaRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        clockSignal = _ClockSignal(
          hour: 2,
          minute: 30,
          meridiem: m.group(1)?.toLowerCase(),
        );
        consume(m);
        break;
      }
    }

    // 4f. Spoken hour + minute without colon ("৫টা ৩০ মিনিটে", "5 ta 30")
    if (clockSignal == null) {
      for (final m in _hourTaMinuteRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        final h = BanglaNormalizer.parseNumberToken(m.group(1)!);
        final min = BanglaNormalizer.parseNumberToken(m.group(2)!);
        if (h != null && min != null && h >= 0 && h <= 23 && min >= 0 && min <= 59) {
          clockSignal = _ClockSignal(
            hour: h,
            minute: min,
            meridiem: m.group(3)?.toLowerCase(),
            is24Hour: h >= 13 || h == 0,
          );
          consume(m);
          break;
        }
      }
    }

    // 4g. HH:MM or HH.MM
    if (clockSignal == null) {
      for (final m in _colonOrDotTimeRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        final h = int.tryParse(m.group(1)!);
        final min = int.tryParse(m.group(2)!);
        if (h != null && min != null && h >= 0 && h <= 23 && min >= 0 && min <= 59) {
          clockSignal = _ClockSignal(
            hour: h,
            minute: min,
            meridiem: m.group(3)?.toLowerCase(),
            is24Hour: h >= 13 || h == 0,
          );
          consume(m);
          break;
        }
      }
    }

    // 4h. Numeric hour with marker ("5 tay", "৫টায়", "5 pm", "at 5")
    if (clockSignal == null) {
      for (final regex in [
        _numericHourWithMarkerRegex,
        _numericHourAmPmRegex,
        _atNumericHourRegex,
      ]) {
        for (final m in regex.allMatches(text)) {
          if (overlaps(m.start, m.end)) continue;
          final h = int.tryParse(m.group(1)!);
          final meridiem = m.groupCount >= 2 ? m.group(2)?.toLowerCase() : null;
          if (h != null && h >= 0 && h <= 23) {
            clockSignal = _ClockSignal(
              hour: h,
              minute: 0,
              meridiem: meridiem,
              is24Hour: h >= 13 || h == 0,
            );
            consume(m);
            break;
          }
        }
        if (clockSignal != null) break;
      }
    }

    // 4i. Spoken hour word with marker ("pach tay", "পাঁচটায়", "দুটোয়", "তিনটে")
    if (clockSignal == null) {
      for (final m in _wordHourWithMarkerRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        final h = BanglaNormalizer.parseNumberToken(m.group(1)!);
        if (h != null && h >= 1 && h <= 12) {
          clockSignal = _ClockSignal(
            hour: h,
            minute: 0,
            meridiem: m.group(2)?.toLowerCase(),
          );
          consume(m);
          break;
        }
      }
    }

    // 4j. Time-of-day anchor + bare clock hour ("সকাল ৮ গ্যাস বিল", "রাত ৯ ওষুধ")
    if (clockSignal == null) {
      for (final m in _anchorPlusBareHourRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        final anchorToken = m.group(1)!.toLowerCase();
        final h = int.tryParse(m.group(2)!);
        final mapped = _mapTimeAnchorToken(anchorToken);
        if (mapped != null && h != null && h >= 1 && h <= 12) {
          timeAnchor = mapped;
          if (anchorToken == 'tonight') impliedTonight = true;
          clockSignal = _ClockSignal(hour: h, minute: 0);
          consume(m);
          break;
        }
      }
    }

    // 5. Time-of-day anchors.
    if (timeAnchor == null) {
      final anchorMatchers = <(TimeOfDayAnchor, RegExp)>[
        (TimeOfDayAnchor.sokal, _sokalRegex),
        (TimeOfDayAnchor.dupur, _dupurRegex),
        (TimeOfDayAnchor.bikal, _bikalRegex),
        (TimeOfDayAnchor.sondha, _sondhaRegex),
        (TimeOfDayAnchor.raat, _raatRegex),
      ];

      for (final (anchor, regex) in anchorMatchers) {
        for (final m in regex.allMatches(text)) {
          if (overlaps(m.start, m.end)) continue;
          timeAnchor = anchor;
          if (m.group(0)!.toLowerCase() == 'tonight') {
            impliedTonight = true;
          }
          consume(m);
          break;
        }
        if (timeAnchor != null) break;
      }
    }

    // 6. Relative days, calendar day-of-month, & weekdays.
    if (explicitDayOffset == null) {
      for (final m in _multiWordRelativeDayRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        final phrase = m.group(0)!.toLowerCase();
        if (phrase.contains('tomorrow') || phrase.contains('পরশু')) {
          explicitDayOffset = 2;
        } else if (phrase.startsWith('this ')) {
          explicitDayOffset = 0;
          if (phrase.contains('morning')) {
            timeAnchor ??= TimeOfDayAnchor.sokal;
          } else if (phrase.contains('afternoon')) {
            timeAnchor ??= TimeOfDayAnchor.dupur;
          } else if (phrase.contains('evening')) {
            timeAnchor ??= TimeOfDayAnchor.sondha;
          }
        } else {
          explicitDayOffset = 1;
        }
        consume(m);
        break;
      }
    }

    if (explicitDayOffset == null) {
      for (final m in _relativeDayRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        final offset = BanglishLexicon.relativeDayOffsets[m.group(1)!.toLowerCase()];
        if (offset != null) {
          explicitDayOffset = offset;
          consume(m);
          break;
        }
      }
    }

    if (explicitDayOffset == null && impliedTonight) {
      explicitDayOffset = 0;
    }

    if (explicitDayOffset == null &&
        recurrence?.frequency != RecurrenceFrequency.monthly) {
      for (final m in _dayOfMonthRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        final day = int.tryParse(m.group(1)!);
        if (day != null && day >= 1 && day <= 31) {
          explicitDayOfMonth = day;
          consume(m);
          break;
        }
      }
    }

    if (targetWeekday == null) {
      for (final m in _weekdayRegex.allMatches(text)) {
        if (overlaps(m.start, m.end)) continue;
        final wd = BanglishLexicon.weekdays[m.group(1)!.toLowerCase()];
        if (wd != null) {
          targetWeekday = wd;
          consume(m);
          break;
        }
      }
    }

    return _TemporalSignals(
      recurrence: recurrence,
      relativeDuration: relativeDuration,
      explicitDayOffset: explicitDayOffset,
      explicitDayOfMonth: explicitDayOfMonth,
      targetWeekday: targetWeekday,
      prayerSignal: prayerSignal,
      clockSignal: clockSignal,
      timeAnchor: timeAnchor,
      consumedSpans: consumed,
    );
  }

  TimeOfDayAnchor? _mapTimeAnchorToken(String token) {
    if (_sokalRegex.hasMatch(token)) return TimeOfDayAnchor.sokal;
    if (_dupurRegex.hasMatch(token)) return TimeOfDayAnchor.dupur;
    if (_bikalRegex.hasMatch(token)) return TimeOfDayAnchor.bikal;
    if (_sondhaRegex.hasMatch(token)) return TimeOfDayAnchor.sondha;
    if (_raatRegex.hasMatch(token)) return TimeOfDayAnchor.raat;
    return null;
  }

  _ResolvedSchedule _resolveDateTime(
    _TemporalSignals signals, {
    required DateTime now,
    required TimeAnchorConfig anchors,
    required PrayerTimesConfig? prayerTimes,
    required DateTime? inheritedDate,
  }) {
    final today = DateTime(now.year, now.month, now.day);

    // Case 1: Relative hour/minute/second duration ("30 minute por", "10 second por").
    if (signals.relativeDuration != null) {
      return _ResolvedSchedule(
        scheduledAt: now.add(signals.relativeDuration!),
        explicitDate: null,
      );
    }

    final hasExplicitCalendarDay =
        signals.explicitDayOffset != null ||
        signals.explicitDayOfMonth != null ||
        signals.targetWeekday != null ||
        signals.recurrence?.frequency == RecurrenceFrequency.monthly;

    final effectiveBaseDate = _computeBaseDate(
      signals,
      now: now,
      today: today,
      inheritedDate: inheritedDate,
    );

    final DateTime? exportedExplicitDate =
        hasExplicitCalendarDay ? effectiveBaseDate : null;

    // Case 2: Prayer-time anchor ("Fajr er por", "Jummar namaj er por").
    if (signals.prayerSignal != null) {
      final prayer = signals.prayerSignal!;
      DateTime buildForDate(DateTime date) {
        final config = prayerTimes ?? PrayerTimesConfig.dhaka(date);
        final baseClock = config.forPrayer(prayer.anchor);
        final offset = switch (prayer.relation) {
          _PrayerRelation.after =>
            prayer.explicitOffsetMinutes ?? config.defaultAfterOffsetMinutes,
          _PrayerRelation.before =>
            -(prayer.explicitOffsetMinutes ?? config.defaultBeforeOffsetMinutes),
          _PrayerRelation.exact => 0,
        };
        return baseClock.addMinutes(offset).onDate(date);
      }

      var scheduled = buildForDate(effectiveBaseDate);
      if (signals.explicitDayOffset == null &&
          inheritedDate == null &&
          !scheduled.isAfter(now)) {
        if (signals.targetWeekday != null) {
          scheduled = buildForDate(effectiveBaseDate.add(const Duration(days: 7)));
        } else if (signals.recurrence?.frequency == RecurrenceFrequency.monthly) {
          final nextMonth = _nextMonthDate(
            effectiveBaseDate,
            signals.recurrence!.dayOfMonth!,
          );
          scheduled = buildForDate(nextMonth);
        } else if (signals.explicitDayOfMonth != null) {
          final nextMonth = _nextMonthDate(
            effectiveBaseDate,
            signals.explicitDayOfMonth!,
          );
          scheduled = buildForDate(nextMonth);
        } else {
          scheduled = buildForDate(effectiveBaseDate.add(const Duration(days: 1)));
        }
      }

      return _ResolvedSchedule(
        scheduledAt: scheduled,
        explicitDate: exportedExplicitDate,
      );
    }

    // Case 3: Clock time (with optional time-of-day anchor or AM/PM).
    if (signals.clockSignal != null) {
      final clock = signals.clockSignal!;

      if (!clock.is24Hour &&
          clock.meridiem == null &&
          signals.timeAnchor == null &&
          !hasExplicitCalendarDay &&
          inheritedDate == null) {
        final next = _nextUpcomingAmbiguousClock(clock.hour, clock.minute, now);
        return _ResolvedSchedule(scheduledAt: next, explicitDate: null);
      }

      final resolvedClock = _resolveClockTime(
        clock,
        timeAnchor: signals.timeAnchor,
      );

      var dateForClock = effectiveBaseDate;
      if (signals.timeAnchor == TimeOfDayAnchor.raat &&
          clock.hour == 12 &&
          clock.meridiem == null) {
        dateForClock = dateForClock.add(const Duration(days: 1));
      }

      var scheduled = resolvedClock.onDate(dateForClock);

      if (signals.explicitDayOffset == null &&
          inheritedDate == null &&
          !scheduled.isAfter(now)) {
        if (signals.targetWeekday != null) {
          scheduled = scheduled.add(const Duration(days: 7));
        } else if (signals.recurrence?.frequency == RecurrenceFrequency.monthly) {
          final nextMonth = _nextMonthDate(
            dateForClock,
            signals.recurrence!.dayOfMonth!,
          );
          scheduled = resolvedClock.onDate(nextMonth);
        } else if (signals.explicitDayOfMonth != null) {
          final nextMonth = _nextMonthDate(
            dateForClock,
            signals.explicitDayOfMonth!,
          );
          scheduled = resolvedClock.onDate(nextMonth);
        } else {
          scheduled = scheduled.add(const Duration(days: 1));
        }
      }

      return _ResolvedSchedule(
        scheduledAt: scheduled,
        explicitDate: exportedExplicitDate,
      );
    }

    // Case 4: Time-of-day anchor only (e.g. "kal sokale", "bikele").
    if (signals.timeAnchor != null) {
      final anchorClock = anchors.forAnchor(signals.timeAnchor!);
      var scheduled = anchorClock.onDate(effectiveBaseDate);

      if (signals.explicitDayOffset == null &&
          inheritedDate == null &&
          !scheduled.isAfter(now)) {
        if (signals.targetWeekday != null) {
          scheduled = scheduled.add(const Duration(days: 7));
        } else if (signals.recurrence?.frequency == RecurrenceFrequency.monthly) {
          final nextMonth = _nextMonthDate(
            effectiveBaseDate,
            signals.recurrence!.dayOfMonth!,
          );
          scheduled = anchorClock.onDate(nextMonth);
        } else if (signals.explicitDayOfMonth != null) {
          final nextMonth = _nextMonthDate(
            effectiveBaseDate,
            signals.explicitDayOfMonth!,
          );
          scheduled = anchorClock.onDate(nextMonth);
        } else {
          scheduled = scheduled.add(const Duration(days: 1));
        }
      }

      return _ResolvedSchedule(
        scheduledAt: scheduled,
        explicitDate: exportedExplicitDate,
      );
    }

    // Case 5: Day, weekday, or recurrence only (no explicit time/anchor).
    if (signals.explicitDayOffset == 0) {
      for (final candidateClock in anchors.orderedTimes) {
        final candidate = candidateClock.onDate(today);
        if (candidate.isAfter(now)) {
          return _ResolvedSchedule(
            scheduledAt: candidate,
            explicitDate: today,
          );
        }
      }
      return _ResolvedSchedule(
        scheduledAt: now.add(const Duration(hours: 1)),
        explicitDate: today,
      );
    }

    final defaultClock = anchors.sokal;
    var scheduled = defaultClock.onDate(effectiveBaseDate);
    if (signals.explicitDayOffset == null && !scheduled.isAfter(now)) {
      if (signals.targetWeekday != null) {
        scheduled = scheduled.add(const Duration(days: 7));
      } else if (signals.recurrence?.frequency == RecurrenceFrequency.monthly) {
        final nextMonth = _nextMonthDate(
          effectiveBaseDate,
          signals.recurrence!.dayOfMonth!,
        );
        scheduled = defaultClock.onDate(nextMonth);
      } else if (signals.explicitDayOfMonth != null) {
        final nextMonth = _nextMonthDate(
          effectiveBaseDate,
          signals.explicitDayOfMonth!,
        );
        scheduled = defaultClock.onDate(nextMonth);
      } else {
        scheduled = scheduled.add(const Duration(days: 1));
      }
    }

    return _ResolvedSchedule(
      scheduledAt: scheduled,
      explicitDate: exportedExplicitDate,
    );
  }

  DateTime _computeBaseDate(
    _TemporalSignals signals, {
    required DateTime now,
    required DateTime today,
    required DateTime? inheritedDate,
  }) {
    if (signals.explicitDayOffset != null) {
      return today.add(Duration(days: signals.explicitDayOffset!));
    }

    if (signals.targetWeekday != null) {
      final delta = (signals.targetWeekday! - today.weekday) % 7;
      final normalizedDelta = delta < 0 ? delta + 7 : delta;
      return today.add(Duration(days: normalizedDelta));
    }

    final targetDom =
        signals.recurrence?.frequency == RecurrenceFrequency.monthly
        ? signals.recurrence!.dayOfMonth!
        : signals.explicitDayOfMonth;

    if (targetDom != null) {
      final thisMonth = _clampedDate(today.year, today.month, targetDom);
      if (thisMonth.isBefore(today)) {
        return _nextMonthDate(today, targetDom);
      }
      return thisMonth;
    }

    if (inheritedDate != null) {
      return inheritedDate;
    }

    return today;
  }

  DateTime _nextMonthDate(DateTime fromDate, int dayOfMonth) {
    final nextMonth = fromDate.month == 12 ? 1 : fromDate.month + 1;
    final nextYear = fromDate.month == 12 ? fromDate.year + 1 : fromDate.year;
    return _clampedDate(nextYear, nextMonth, dayOfMonth);
  }

  DateTime _clampedDate(int year, int month, int day) {
    final lastDayOfMonth = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day.clamp(1, lastDayOfMonth));
  }

  ClockTime _resolveClockTime(
    _ClockSignal clock, {
    required TimeOfDayAnchor? timeAnchor,
  }) {
    if (clock.is24Hour) {
      return ClockTime(clock.hour, clock.minute);
    }

    if (clock.meridiem == 'am') {
      return ClockTime(clock.hour == 12 ? 0 : clock.hour, clock.minute);
    }
    if (clock.meridiem == 'pm') {
      return ClockTime(clock.hour == 12 ? 12 : clock.hour + 12, clock.minute);
    }

    if (timeAnchor != null) {
      final h = clock.hour;
      final resolvedHour = switch (timeAnchor) {
        TimeOfDayAnchor.sokal => h == 12 ? 0 : h,
        TimeOfDayAnchor.dupur => (h >= 1 && h <= 5) ? h + 12 : h,
        TimeOfDayAnchor.bikal => (h >= 1 && h <= 11) ? h + 12 : h,
        TimeOfDayAnchor.sondha => (h >= 1 && h <= 11) ? h + 12 : h,
        TimeOfDayAnchor.raat => h == 12
            ? 0
            : (h >= 1 && h <= 4)
                ? h
                : (h >= 5 && h <= 11 ? h + 12 : h),
      };
      return ClockTime(resolvedHour, clock.minute);
    }

    final h = clock.hour;
    final heuristicHour = (h >= 1 && h <= 6) ? h + 12 : h;
    return ClockTime(heuristicHour, clock.minute);
  }

  DateTime _nextUpcomingAmbiguousClock(int hour12, int minute, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);

    if (hour12 == 12) {
      final noon = DateTime(today.year, today.month, today.day, 12, minute);
      return noon.isAfter(now) ? noon : noon.add(const Duration(days: 1));
    }

    if (hour12 >= 1 && hour12 <= 5) {
      final pmToday =
          DateTime(today.year, today.month, today.day, hour12 + 12, minute);
      return pmToday.isAfter(now)
          ? pmToday
          : pmToday.add(const Duration(days: 1));
    }

    final amToday = DateTime(today.year, today.month, today.day, hour12, minute);
    if (amToday.isAfter(now)) return amToday;

    final pmToday =
        DateTime(today.year, today.month, today.day, hour12 + 12, minute);
    if (pmToday.isAfter(now)) return pmToday;

    return amToday.add(const Duration(days: 1));
  }

  PrayerAnchor? _mapPrayerToken(String token) {
    if (token.startsWith('fajr') ||
        token.startsWith('fajar') ||
        token.startsWith('fojor') ||
        token.startsWith('ফজর')) {
      return PrayerAnchor.fajr;
    }
    if (token.startsWith('johr') ||
        token.startsWith('johor') ||
        token.startsWith('dhuhr') ||
        token.startsWith('zuhr') ||
        token.startsWith('zohr') ||
        token.startsWith('যোহর') ||
        token.startsWith('জোহর')) {
      return PrayerAnchor.dhuhr;
    }
    if (token.startsWith('asr') ||
        token.startsWith('asor') ||
        token.startsWith('আসর')) {
      return PrayerAnchor.asr;
    }
    if (token.startsWith('maghrib') ||
        token.startsWith('magrib') ||
        token.startsWith('মাগরিব')) {
      return PrayerAnchor.maghrib;
    }
    if (token.startsWith('isha') ||
        token.startsWith('esha') ||
        token.startsWith('এশা') ||
        token.startsWith('ইশা')) {
      return PrayerAnchor.isha;
    }
    if (token.startsWith('jum') ||
        token.startsWith('জুমা') ||
        token.startsWith('জুম্মা')) {
      return PrayerAnchor.jumma;
    }
    return null;
  }

  ReminderCategory _detectCategory(String text) {
    final lower = text.toLowerCase();

    bool matchesAny(List<String> keywords) {
      for (final kw in keywords) {
        final pattern = RegExp(_wb(RegExp.escape(kw)), caseSensitive: false);
        if (pattern.hasMatch(lower)) return true;
      }
      return false;
    }

    if (matchesAny(BanglishLexicon.medicineKeywords)) {
      return ReminderCategory.medicine;
    }
    if (matchesAny(BanglishLexicon.billsKeywords)) {
      return ReminderCategory.bills;
    }
    if (matchesAny(BanglishLexicon.callsKeywords)) {
      return ReminderCategory.calls;
    }
    if (matchesAny(BanglishLexicon.bazarKeywords)) {
      return ReminderCategory.bazar;
    }
    return ReminderCategory.general;
  }

  String _extractTitle(String text, List<_Span> spans) {
    if (spans.isEmpty) return BanglaNormalizer.cleanTitle(text);

    final sorted = List<_Span>.from(spans)
      ..sort((a, b) => a.start.compareTo(b.start));

    final merged = <_Span>[];
    for (final span in sorted) {
      if (merged.isEmpty || span.start > merged.last.end) {
        merged.add(span);
      } else if (span.end > merged.last.end) {
        merged[merged.length - 1] = _Span(merged.last.start, span.end);
      }
    }

    final buffer = StringBuffer();
    var cursor = 0;
    for (final span in merged) {
      if (span.start > cursor) {
        buffer.write(text.substring(cursor, span.start));
        buffer.write(' ');
      }
      cursor = span.end;
    }
    if (cursor < text.length) {
      buffer.write(text.substring(cursor));
    }

    return BanglaNormalizer.cleanTitle(buffer.toString());
  }
}

class _Span {
  const _Span(this.start, this.end);
  final int start;
  final int end;
}

enum _PrayerRelation { after, before, exact }

class _PrayerSignal {
  const _PrayerSignal({
    required this.anchor,
    required this.relation,
    this.explicitOffsetMinutes,
  });

  final PrayerAnchor anchor;
  final _PrayerRelation relation;
  final int? explicitOffsetMinutes;
}

class _ClockSignal {
  const _ClockSignal({
    required this.hour,
    required this.minute,
    this.meridiem,
    this.is24Hour = false,
  });

  final int hour;
  final int minute;
  final String? meridiem;
  final bool is24Hour;
}

class _TemporalSignals {
  const _TemporalSignals({
    required this.recurrence,
    required this.relativeDuration,
    required this.explicitDayOffset,
    required this.explicitDayOfMonth,
    required this.targetWeekday,
    required this.prayerSignal,
    required this.clockSignal,
    required this.timeAnchor,
    required this.consumedSpans,
  });

  final RecurrenceRule? recurrence;
  final Duration? relativeDuration;
  final int? explicitDayOffset;
  final int? explicitDayOfMonth;
  final int? targetWeekday;
  final _PrayerSignal? prayerSignal;
  final _ClockSignal? clockSignal;
  final TimeOfDayAnchor? timeAnchor;
  final List<_Span> consumedSpans;

  bool get hasTemporalSignal =>
      recurrence != null ||
      relativeDuration != null ||
      explicitDayOffset != null ||
      explicitDayOfMonth != null ||
      targetWeekday != null ||
      prayerSignal != null ||
      clockSignal != null ||
      timeAnchor != null;
}

class _ResolvedSchedule {
  const _ResolvedSchedule({
    required this.scheduledAt,
    required this.explicitDate,
  });

  final DateTime scheduledAt;
  final DateTime? explicitDate;
}

class _ClauseResult {
  const _ClauseResult({required this.reminder, required this.explicitDate});

  final ParsedReminder reminder;
  final DateTime? explicitDate;
}
