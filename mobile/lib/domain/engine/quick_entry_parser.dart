import '../models/budget_models.dart';

class QuickEntryParseResult {
  const QuickEntryParseResult({
    required this.isValid,
    this.errorMessage,
    this.amountCentavos = 0,
    this.bucket = ExpenseBucket.needs,
    this.category = 'Other',
    this.note = '',
    this.matchedKeyword,
    this.suggestedLearnKeyword,
  });

  final bool isValid;
  final String? errorMessage;
  final int amountCentavos;
  final ExpenseBucket bucket;
  final String category;
  final String note;
  final String? matchedKeyword;
  final String? suggestedLearnKeyword;
}

/// Deterministic offline rules-based parser for fast expense capture (`< 5 ms`).
///
/// Parses currency/decimal/`k` amounts via pure string integer arithmetic
/// without floating-point drift, honors explicit bucket hints (`want`/`fun`/
/// `need`), and matches against active [KeywordRuleModel] entries.
abstract final class QuickEntryParser {
  static final RegExp _amountRegex = RegExp(
    r'(?:^|\s)(?:(?:₱|php|\$|€|£|¥)\s*)?((?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?|\.\d+)([kK])?(?=\s|$)',
    caseSensitive: false,
  );

  static const Set<String> _funHintTokens = <String>{'want', 'wants', 'fun'};
  static const Set<String> _needHintTokens = <String>{'need', 'needs'};

  static QuickEntryParseResult parse(
    String rawInput, {
    required List<KeywordRuleModel> rules,
  }) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      return const QuickEntryParseResult(
        isValid: false,
        errorMessage: 'Enter an amount and short label (e.g. "jollibee 180").',
      );
    }

    final amountMatch = _amountRegex.firstMatch(trimmed);
    if (amountMatch == null) {
      return const QuickEntryParseResult(
        isValid: false,
        errorMessage: 'Include a valid amount (e.g. "180" or "1.2k").',
      );
    }

    final numericToken = amountMatch.group(1)!;
    final hasKSuffix = amountMatch.group(2) != null;
    final amountCentavos = _parseCentavosPureInt(
      numericToken,
      hasKSuffix: hasKSuffix,
    );

    if (amountCentavos <= 0) {
      return const QuickEntryParseResult(
        isValid: false,
        errorMessage: 'Amount must be greater than zero.',
      );
    }

    final withoutAmount =
        '${trimmed.substring(0, amountMatch.start)} ${trimmed.substring(amountMatch.end)}'
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();

    final tokens = withoutAmount.isEmpty
        ? const <String>[]
        : withoutAmount.split(' ');

    ExpenseBucket? bucketOverride;
    final keptTokens = <String>[];
    for (final token in tokens) {
      final clean = token.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
      if (_funHintTokens.contains(clean)) {
        bucketOverride = ExpenseBucket.funMoney;
      } else if (_needHintTokens.contains(clean)) {
        bucketOverride = ExpenseBucket.needs;
      } else {
        keptTokens.add(token);
      }
    }

    final cleanedDescription = keptTokens.isNotEmpty
        ? keptTokens.join(' ')
        : withoutAmount;

    final activeRules = rules
        .where((r) => r.deletedAt == null && r.keyword.trim().isNotEmpty)
        .toList()
      ..sort((a, b) {
        final lenCmp = b.keyword.trim().length.compareTo(a.keyword.trim().length);
        if (lenCmp != 0) return lenCmp;
        final hitCmp = b.hitCount.compareTo(a.hitCount);
        if (hitCmp != 0) return hitCmp;
        return a.keyword.compareTo(b.keyword);
      });

    KeywordRuleModel? matchedRule;
    if (cleanedDescription.isNotEmpty) {
      final lowerDesc = cleanedDescription.toLowerCase();
      for (final rule in activeRules) {
        final kw = rule.keyword.trim().toLowerCase();
        final boundary = RegExp('\\b${RegExp.escape(kw)}\\b');
        if (boundary.hasMatch(lowerDesc)) {
          matchedRule = rule;
          break;
        }
      }
      if (matchedRule == null) {
        for (final rule in activeRules) {
          final kw = rule.keyword.trim().toLowerCase();
          if (lowerDesc.contains(kw)) {
            matchedRule = rule;
            break;
          }
        }
      }
    }

    final resolvedBucket =
        bucketOverride ?? matchedRule?.bucket ?? ExpenseBucket.needs;
    final resolvedCategory = matchedRule?.category ?? 'Other';
    final resolvedNote = cleanedDescription.isEmpty
        ? 'Expense'
        : _toTitleCase(cleanedDescription);

    String? suggestedLearn;
    if (matchedRule == null && keptTokens.isNotEmpty) {
      for (final token in keptTokens) {
        final alphaNum =
            token.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
        if (alphaNum.length >= 2) {
          suggestedLearn = alphaNum;
          break;
        }
      }
    }

    return QuickEntryParseResult(
      isValid: true,
      amountCentavos: amountCentavos,
      bucket: resolvedBucket,
      category: resolvedCategory,
      note: resolvedNote,
      matchedKeyword: matchedRule?.keyword,
      suggestedLearnKeyword: suggestedLearn,
    );
  }

  static int _parseCentavosPureInt(
    String numericToken, {
    required bool hasKSuffix,
  }) {
    final normalized = numericToken.replaceAll(',', '');
    final parts = normalized.split('.');
    final wholeStr = parts[0];
    final fracStr = parts.length > 1 ? parts[1] : '';
    final whole = wholeStr.isEmpty ? 0 : int.parse(wholeStr);

    if (hasKSuffix) {
      // 1k = 1000 units = 100,000 centavos.
      final scale = 100000;
      final paddedFrac = fracStr.padRight(5, '0');
      final fracCentavos = int.parse(paddedFrac.substring(0, 5));
      return whole * scale + fracCentavos;
    }

    final paddedCentavos = fracStr.padRight(2, '0');
    final fracCentavos = int.parse(paddedCentavos.substring(0, 2));
    return whole * 100 + fracCentavos;
  }

  static String _toTitleCase(String input) {
    return input
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((word) {
          if (word.length == 1) return word.toUpperCase();
          return '${word[0].toUpperCase()}${word.substring(1)}';
        })
        .join(' ');
  }
}
