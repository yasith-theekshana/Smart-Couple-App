import 'package:flutter_test/flutter_test.dart';
import 'package:smart_couple/features/household/finance_data.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

PostgrestException _postgrest(String code, [String message = 'failed']) =>
    PostgrestException(message: message, code: code);

void main() {
  group('financeError', () {
    test('missing functions, tables and columns are a missing backend', () {
      // What production answers while the Finance migrations are undeployed.
      for (final code in [
        'PGRST202',
        'PGRST204',
        'PGRST205',
        '42883',
        '42P01',
        '42703',
      ]) {
        expect(
          financeError(_postgrest(code)),
          FinanceError.missingBackend,
          reason: code,
        );
      }
    });

    test('a code wrapped in an HTTP 400 body is unwrapped', () {
      // Exactly what Android received for the Debts introduction flag.
      const wrapped = PostgrestException(
        message:
            '{"code":"42703","details":null,"hint":null,"message":"column '
            'profiles.finance_debts_intro_hidden does not exist"}',
        code: '400',
      );
      expect(postgrestCode(wrapped), '42703');
      expect(financeError(wrapped), FinanceError.missingBackend);
      expect(
        postgrestCode(const PostgrestException(message: 'Bad', code: '400')),
        '400',
      );
    });

    test('authorization, authentication and validation stay distinct', () {
      expect(financeError(_postgrest('42501')), FinanceError.denied);
      expect(financeError(_postgrest('PGRST301')), FinanceError.auth);
      expect(
        financeError(const AuthException('expired', statusCode: '401')),
        FinanceError.auth,
      );
      expect(financeError(_postgrest('22023')), FinanceError.invalid);
      expect(financeError(_postgrest('23505')), FinanceError.duplicate);
      expect(
        financeError(
          _postgrest('P0001', 'Settlement exceeds the outstanding balance'),
        ),
        FinanceError.overpayment,
      );
    });

    test('network and undecodable responses are recognised', () {
      expect(
        financeError(Exception('ClientException: Connection refused')),
        FinanceError.network,
      );
      expect(
        financeError(const FormatException('bad json')),
        FinanceError.invalidResponse,
      );
      Object? typeError;
      try {
        final Object? missing = null;
        (missing as Map<String, dynamic>).isEmpty;
      } catch (error) {
        typeError = error;
      }
      expect(financeError(typeError!), FinanceError.invalidResponse);
    });
  });

  group('financeDiagnostic', () {
    test('names the category, code and missing function', () {
      final line = financeDiagnostic(
        _postgrest(
          'PGRST202',
          'Could not find the function public.finance_overview(month, '
              'workspace_id) in the schema cache',
        ),
      );
      expect(line, startsWith('missingBackend code=PGRST202'));
      expect(line, contains('finance_overview'));
    });

    test('removes anything resembling a credential', () {
      final line = financeDiagnostic(
        Exception(
          'failed with Bearer abc.def.ghi and key sb_publishable_XYZ123 '
          'token eyJhbGciOi.eyJzdWIiOi.c2lnbmF0dXJl',
        ),
      );
      expect(line, isNot(contains('abc.def.ghi')));
      expect(line, isNot(contains('sb_publishable_XYZ123')));
      expect(line, isNot(contains('eyJhbGciOi')));
      expect(line, contains('<redacted>'));
    });
  });
}
