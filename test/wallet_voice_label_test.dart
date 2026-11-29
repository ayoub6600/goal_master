import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goal_master/features/balance/data/model/transactions_response.dart';
import 'package:goal_master/features/card/presentation/view/transaction_item.dart';

void main() {
  test('a `voice:` debit is a call with Captain Ayoub', () {
    expect(isVoiceCallTransaction('voice:9b1c-uuid'), isTrue);
    expect(isVoiceCallTransaction(' voice:1'), isTrue);
    expect(isVoiceCallTransaction('دفعة حجز'), isFalse);
    expect(isVoiceCallTransaction(null), isFalse);
  });

  testWidgets('the wallet row reads «📞 مكالمة مع كابتن أيوب», never the session id', (tester) async {
    final tx = Transaction.fromJson({
      'id': 1,
      'amount': 0.5,
      'balance_type': 0,
      'type': 'balance',
      'description': 'voice:9b1c-uuid',
      'status': 1,
      'created_at': '2026-11-29T18:00:00Z',
    });
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: TransactionItem(transaction: tx))));
    expect(find.text(voiceCallWalletLabel), findsOneWidget);
    expect(find.textContaining('9b1c'), findsNothing);
  });
}
