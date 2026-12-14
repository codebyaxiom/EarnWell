import 'package:earnwell/domain/engine/quick_entry_parser.dart';
import 'package:earnwell/domain/models/budget_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const now = '2026-12-14T10:00:00.000+08:00';

  final rules = <KeywordRuleModel>[
    const KeywordRuleModel(
      id: 'r1',
      userId: 'local_owner',
      keyword: 'jollibee',
      bucket: ExpenseBucket.needs,
      category: 'Food',
      hitCount: 5,
      updatedAt: now,
    ),
    const KeywordRuleModel(
      id: 'r2',
      userId: 'local_owner',
      keyword: 'lunch',
      bucket: ExpenseBucket.needs,
      category: 'Food',
      hitCount: 3,
      updatedAt: now,
    ),
    const KeywordRuleModel(
      id: 'r3',
      userId: 'local_owner',
      keyword: 'grab',
      bucket: ExpenseBucket.needs,
      category: 'Transport',
      hitCount: 4,
      updatedAt: now,
    ),
    const KeywordRuleModel(
      id: 'r4',
      userId: 'local_owner',
      keyword: 'groceries',
      bucket: ExpenseBucket.needs,
      category: 'Groceries',
      hitCount: 2,
      updatedAt: now,
    ),
    const KeywordRuleModel(
      id: 'r5',
      userId: 'local_owner',
      keyword: 'coffee',
      bucket: ExpenseBucket.funMoney,
      category: 'Treats',
      hitCount: 3,
      updatedAt: now,
    ),
    const KeywordRuleModel(
      id: 'r6',
      userId: 'local_owner',
      keyword: 'cinema',
      bucket: ExpenseBucket.funMoney,
      category: 'Entertainment',
      hitCount: 1,
      updatedAt: now,
    ),
  ];

  group('QuickEntryParser', () {
    test('parses common keyword + integer/decimal/comma/k formats accurately', () {
      final p1 = QuickEntryParser.parse('jollibee 180', rules: rules);
      expect(p1.isValid, isTrue);
      expect(p1.amountCentavos, 18000);
      expect(p1.bucket, ExpenseBucket.needs);
      expect(p1.category, 'Food');
      expect(p1.note, 'Jollibee');
      expect(p1.matchedKeyword, 'jollibee');

      final p2 = QuickEntryParser.parse('180 lunch', rules: rules);
      expect(p2.isValid, isTrue);
      expect(p2.amountCentavos, 18000);
      expect(p2.category, 'Food');
      expect(p2.note, 'Lunch');

      final p3 = QuickEntryParser.parse('grab 250.50', rules: rules);
      expect(p3.isValid, isTrue);
      expect(p3.amountCentavos, 25050);
      expect(p3.category, 'Transport');

      final p4 = QuickEntryParser.parse('₱1,250 groceries', rules: rules);
      expect(p4.isValid, isTrue);
      expect(p4.amountCentavos, 125000);
      expect(p4.category, 'Groceries');

      final p5 = QuickEntryParser.parse('1.2k groceries', rules: rules);
      expect(p5.isValid, isTrue);
      expect(p5.amountCentavos, 120000);
      expect(p5.category, 'Groceries');

      final p6 = QuickEntryParser.parse('cinema 350', rules: rules);
      expect(p6.isValid, isTrue);
      expect(p6.amountCentavos, 35000);
      expect(p6.bucket, ExpenseBucket.funMoney);
      expect(p6.category, 'Entertainment');

      final p7 = QuickEntryParser.parse('7eleven 55', rules: rules);
      expect(p7.isValid, isTrue);
      expect(p7.amountCentavos, 5500);
      expect(p7.note, '7eleven');
    });

    test('honors explicit bucket hints and suggests keyword learning when unmatched', () {
      final overridden = QuickEntryParser.parse(
        'jollibee 180 want',
        rules: rules,
      );
      expect(overridden.isValid, isTrue);
      expect(overridden.amountCentavos, 18000);
      expect(overridden.bucket, ExpenseBucket.funMoney);
      expect(overridden.category, 'Food');
      expect(overridden.note, 'Jollibee');

      final funHint = QuickEntryParser.parse('coffee 95 fun', rules: rules);
      expect(funHint.isValid, isTrue);
      expect(funHint.bucket, ExpenseBucket.funMoney);
      expect(funHint.category, 'Treats');
      expect(funHint.note, 'Coffee');

      final unknown = QuickEntryParser.parse('unknownshop 220', rules: rules);
      expect(unknown.isValid, isTrue);
      expect(unknown.amountCentavos, 22000);
      expect(unknown.bucket, ExpenseBucket.needs);
      expect(unknown.category, 'Other');
      expect(unknown.matchedKeyword, isNull);
      expect(unknown.suggestedLearnKeyword, 'unknownshop');
    });

    test('rejects blank, missing amount, or zero amount inputs cleanly', () {
      expect(QuickEntryParser.parse('', rules: rules).isValid, isFalse);
      expect(QuickEntryParser.parse('coffee', rules: rules).isValid, isFalse);
      expect(QuickEntryParser.parse('0 lunch', rules: rules).isValid, isFalse);
    });
  });
}
