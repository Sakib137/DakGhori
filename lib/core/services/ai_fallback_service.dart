import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../features/parser/models/parsed_reminder.dart';

/// Lightweight REST client for optional online AI fallback via Gemini Flash-Lite.
///
/// Invoked **only** when the offline `BanglishParser` flags
/// `needsAiFallback == true` AND the user has explicitly enabled AI Fallback
/// with a Gemini API key in Settings.
class AiFallbackService {
  AiFallbackService({http.Client? client}) : _client = client ?? http.Client();

  static const String modelName = 'gemini-2.5-flash-lite';
  static final Uri _endpoint = Uri.parse(
    'https://generativelanguage.googleapis.com/v1beta/models/$modelName:generateContent',
  );

  final http.Client _client;

  /// Sends [input] to Gemini Flash-Lite with a strict JSON schema prompt and a
  /// hard 4-second timeout.
  ///
  /// Returns `null` cleanly on empty key, timeout, offline error, or malformed
  /// response so the UI falls back smoothly to the manual Edit Reminder Sheet.
  Future<List<ParsedReminder>?> parseWithAi({
    required String input,
    required DateTime now,
    required String apiKey,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final trimmedInput = input.trim();
    final trimmedKey = apiKey.trim();
    if (trimmedInput.isEmpty || trimmedKey.isEmpty) {
      return null;
    }

    final prompt = '''
You are a Bangla and Banglish reminder parser for DakGhori.
Current local date and time: ${now.toIso8601String()} (Asia/Dhaka).
Extract reminder task(s) from the user text below.
Return ONLY valid JSON matching this exact schema:
{
  "tasks": [
    {
      "title": "short clean task description in user's language",
      "iso_datetime": "YYYY-MM-DDTHH:MM:SS",
      "recurrence": "none|daily|weekly|monthly",
      "category": "bills|medicine|bazar|calls|general"
    }
  ]
}
If no date/time can be inferred at all, return {"tasks": []}.

User text: "$trimmedInput"
''';

    final payload = {
      'contents': [
        {
          'parts': [
            {'text': prompt},
          ],
        },
      ],
      'generationConfig': {
        'temperature': 0.1,
        'responseMimeType': 'application/json',
      },
    };

    try {
      final response = await _client
          .post(
            _endpoint,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': trimmedKey,
            },
            body: jsonEncode(payload),
          )
          .timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        debugPrint('AiFallbackService: HTTP ${response.statusCode}');
        return null;
      }

      final parsed = parseGeminiApiResponse(
        response.body,
        originalInput: trimmedInput,
      );
      return parsed.isEmpty ? null : parsed;
    } on TimeoutException {
      debugPrint('AiFallbackService: timed out after ${timeout.inSeconds}s');
      return null;
    } catch (e) {
      debugPrint('AiFallbackService: fallback skipped ($e)');
      return null;
    }
  }

  /// Extracts and validates [ParsedReminder] tasks from a raw Gemini REST API
  /// response body.
  List<ParsedReminder> parseGeminiApiResponse(
    String responseBody, {
    required String originalInput,
  }) {
    try {
      final decoded = jsonDecode(responseBody);
      if (decoded is! Map<String, dynamic>) return const [];

      // Support both full Gemini envelope (`candidates[0].content.parts[0].text`)
      // and direct `{ "tasks": [...] }` JSON payloads.
      Map<String, dynamic>? taskContainer;
      if (decoded.containsKey('tasks')) {
        taskContainer = decoded;
      } else {
        final candidates = decoded['candidates'];
        if (candidates is List && candidates.isNotEmpty) {
          final first = candidates.first;
          final content = first is Map ? first['content'] : null;
          final parts = content is Map ? content['parts'] : null;
          if (parts is List && parts.isNotEmpty) {
            final textPart = parts.first is Map ? parts.first['text'] : null;
            if (textPart is String) {
              final cleaned = _stripMarkdownCodeFence(textPart);
              final inner = jsonDecode(cleaned);
              if (inner is Map<String, dynamic>) {
                taskContainer = inner;
              }
            }
          }
        }
      }

      if (taskContainer == null) return const [];
      final tasks = taskContainer['tasks'];
      if (tasks is! List) return const [];

      final results = <ParsedReminder>[];
      for (final item in tasks) {
        if (item is! Map) continue;
        final title = (item['title'] as String?)?.trim() ?? '';
        final isoRaw = (item['iso_datetime'] as String?)?.trim() ?? '';
        final scheduledAt = DateTime.tryParse(isoRaw);
        if (title.isEmpty || scheduledAt == null) continue;

        final category = _parseCategory(item['category'] as String?);
        final recurrence = _parseRecurrence(
          item['recurrence'] as String?,
          scheduledAt,
        );

        results.add(
          ParsedReminder(
            title: title,
            rawInput: originalInput,
            scheduledAt: scheduledAt,
            category: category,
            recurrence: recurrence,
            needsAiFallback: false,
          ),
        );
      }

      return results;
    } catch (_) {
      return const [];
    }
  }

  String _stripMarkdownCodeFence(String text) {
    final trimmed = text.trim();
    if (!trimmed.startsWith('```')) return trimmed;
    final lines = trimmed.split('\n');
    if (lines.length <= 2) return trimmed;
    return lines.sublist(1, lines.length - 1).join('\n').trim();
  }

  ReminderCategory _parseCategory(String? raw) {
    return switch (raw?.toLowerCase().trim()) {
      'bills' => ReminderCategory.bills,
      'medicine' => ReminderCategory.medicine,
      'bazar' => ReminderCategory.bazar,
      'calls' => ReminderCategory.calls,
      _ => ReminderCategory.general,
    };
  }

  RecurrenceRule? _parseRecurrence(String? raw, DateTime scheduledAt) {
    return switch (raw?.toLowerCase().trim()) {
      'daily' => const RecurrenceRule.daily(),
      'weekly' => RecurrenceRule.weekly(weekday: scheduledAt.weekday),
      'monthly' => RecurrenceRule.monthly(dayOfMonth: scheduledAt.day),
      _ => null,
    };
  }

  void dispose() {
    _client.close();
  }
}
