import 'package:egg_incubator_app/config/shared_account_target.dart';
import 'package:flutter_test/flutter_test.dart';

// Project references are public identifiers, not secrets. No key material is
// used or printed here.
const _mainUrl = 'https://suopuhgtwyqkpupzvdng.supabase.co';
const _testUrl = 'https://zbwntspdecngnicllwlw.supabase.co';

void main() {
  group('startup target acceptance', () {
    test('MAIN is accepted with the test-target flag off', () {
      expect(isAllowedAccountProject(_mainUrl, allowTestTarget: false), isTrue);
    });

    test('TEST is rejected with the test-target flag off', () {
      expect(isAllowedAccountProject(_testUrl, allowTestTarget: false), isFalse);
    });

    test('TEST is accepted with the test-target flag on', () {
      expect(isAllowedAccountProject(_testUrl, allowTestTarget: true), isTrue);
    });

    test('a foreign project is rejected with the flag off and on', () {
      for (final url in [
        'https://another-project.supabase.co',
        'https://zbwntspdecngnicllwlw.supabase.co.evil.example',
        'https://zbwntspdecngnicllwlw.supabase.co/auth/v1',
      ]) {
        expect(
          isAllowedAccountProject(url, allowTestTarget: false),
          isFalse,
          reason: url,
        );
        expect(
          isAllowedAccountProject(url, allowTestTarget: true),
          isFalse,
          reason: url,
        );
      }
    });
  });

  group('isMainAccountProject', () {
    test('accepts only the exact MAIN project URL', () {
      expect(isMainAccountProject(_mainUrl), isTrue);
      expect(isMainAccountProject('$_mainUrl/'), isTrue);
      expect(isMainAccountProject('  $_mainUrl  '), isTrue);
      expect(isMainAccountProject(_testUrl), isFalse);
    });

    test('rejects scheme, credential, port, path and query variants', () {
      for (final url in [
        'http://suopuhgtwyqkpupzvdng.supabase.co',
        'https://person@suopuhgtwyqkpupzvdng.supabase.co',
        'https://user:secret@suopuhgtwyqkpupzvdng.supabase.co',
        // A non-default port is retained by Uri; explicit ':443' is elided by
        // Uri and is therefore indistinguishable from the plain URL.
        'https://suopuhgtwyqkpupzvdng.supabase.co:444',
        'https://suopuhgtwyqkpupzvdng.supabase.co/rest/v1',
        'https://suopuhgtwyqkpupzvdng.supabase.co?x=1',
        'https://suopuhgtwyqkpupzvdng.supabase.co#fragment',
        'suopuhgtwyqkpupzvdng.supabase.co',
        '',
      ]) {
        expect(isMainAccountProject(url), isFalse, reason: url);
      }
    });
  });

  group('isTestAccountProject', () {
    test('accepts only the exact TEST project URL', () {
      expect(isTestAccountProject(_testUrl), isTrue);
      expect(isTestAccountProject('$_testUrl/'), isTrue);
      expect(isTestAccountProject('  $_testUrl  '), isTrue);
      expect(isTestAccountProject(_mainUrl), isFalse);
    });

    test('rejects scheme, credential, port, path and query variants', () {
      for (final url in [
        'http://zbwntspdecngnicllwlw.supabase.co',
        'https://person@zbwntspdecngnicllwlw.supabase.co',
        'https://user:secret@zbwntspdecngnicllwlw.supabase.co',
        'https://zbwntspdecngnicllwlw.supabase.co:444',
        'https://zbwntspdecngnicllwlw.supabase.co/rest/v1',
        'https://zbwntspdecngnicllwlw.supabase.co?x=1',
        'https://zbwntspdecngnicllwlw.supabase.co#fragment',
        'zbwntspdecngnicllwlw.supabase.co',
        '',
      ]) {
        expect(isTestAccountProject(url), isFalse, reason: url);
      }
    });
  });

  group('define name', () {
    test('the opt-in define is named for reviewable build commands', () {
      expect(allowTestAccountTargetDefine, 'SMARTHATCH_ALLOW_TEST_TARGET');
    });
  });
}
