import 'package:flutter_test/flutter_test.dart';
import 'package:egg_incubator_app/models/incubation_settings.dart';

const _valid = IncubationSettings(
  targetTemperature: 37.5,
  targetHumidity: 55,
  incubationDays: 21,
  turningIntervalHours: 4,
  lockdownDay: 18,
);

void main() {
  test('fromMap accepts JSON numbers and numeric strings', () {
    final parsed = IncubationSettings.fromMap({
      'target_temperature': 37.5,
      'target_humidity': '55',
      'incubation_days': 21.0,
      'turning_interval_hours': '4',
      'lockdown_day': '18',
      'session_id': 13,
    });
    expect(parsed.targetTemperature, 37.5);
    expect(parsed.targetHumidity, 55);
    expect(parsed.incubationDays, 21);
    expect(parsed.turningIntervalHours, 4);
    expect(parsed.lockdownDay, 18);
    expect(parsed.validate(), isNull);
  });

  test('fromMap rejects missing, blank and non-numeric values', () {
    for (final map in <Map<String, dynamic>>[
      {'target_temperature': null},
      {
        'target_temperature': '',
        'target_humidity': 55,
        'incubation_days': 21,
        'turning_interval_hours': 4,
        'lockdown_day': 18,
      },
      {
        'target_temperature': 37.5,
        'target_humidity': 55,
        'incubation_days': 21.5,
        'turning_interval_hours': 4,
        'lockdown_day': 18,
      },
      {
        'target_temperature': 37.5,
        'target_humidity': 55,
        'incubation_days': 21,
        'turning_interval_hours': double.nan,
        'lockdown_day': 18,
      },
    ]) {
      expect(
        () => IncubationSettings.fromMap(map),
        throwsFormatException,
        reason: '$map must not be accepted',
      );
    }
  });

  test('toSaveParams uses the exact shared RPC parameter names', () {
    expect(_valid.toSaveParams(), {
      'p_target_temperature': 37.5,
      'p_target_humidity': 55.0,
      'p_incubation_days': 21,
      'p_turning_interval_hours': 4,
      'p_lockdown_day': 18,
    });
  });

  test('toMap round-trips through fromMap', () {
    final parsed = IncubationSettings.fromMap(_valid.toMap());
    expect(parsed.sameValues(_valid), isTrue);
  });

  test('validate reports a farmer-friendly message for each bound', () {
    expect(
      _valid.copyWith(targetTemperature: 29.9).validate(),
      'Enter a target temperature from 30.0 to 45.0 °C.',
    );
    expect(
      _valid.copyWith(targetTemperature: 45.1).validate(),
      contains('30.0 to 45.0'),
    );
    expect(
      _valid.copyWith(targetHumidity: -1).validate(),
      'Enter a target humidity from 0 to 100%.',
    );
    expect(
      _valid.copyWith(targetHumidity: 101).validate(),
      contains('0 to 100%'),
    );
    expect(
      _valid.copyWith(incubationDays: 0).validate(),
      'Enter incubation days from 1 to 60.',
    );
    expect(_valid.copyWith(incubationDays: 61).validate(), contains('1 to 60'));
    expect(
      _valid.copyWith(turningIntervalHours: 0).validate(),
      'Enter an egg-turning interval from 1 to 24 hours.',
    );
    expect(
      _valid.copyWith(turningIntervalHours: 25).validate(),
      contains('1 to 24 hours'),
    );
  });

  test('lockdown day must be at least one day before hatch', () {
    expect(_valid.copyWith(lockdownDay: 21).validate(), contains('1 to 20'));
    expect(_valid.copyWith(lockdownDay: 0).validate(), contains('1 to 20'));
    expect(
      _valid.copyWith(incubationDays: 1, lockdownDay: 1).validate(),
      isNotNull,
    );
    expect(_valid.copyWith(lockdownDay: 20).validate(), isNull);
  });

  test('NaN and infinity are rejected even when constructed directly', () {
    expect(
      _valid.copyWith(targetTemperature: double.nan).validate(),
      isNotNull,
    );
    expect(
      _valid.copyWith(targetHumidity: double.infinity).validate(),
      isNotNull,
    );
  });

  test('fromText rejects blank fields with a friendly message', () {
    for (final call in <IncubationSettings Function()>[
      () => IncubationSettings.fromText(
        temperature: ' ',
        humidity: '55',
        days: '21',
        turning: '4',
        lockdown: '18',
      ),
      () => IncubationSettings.fromText(
        temperature: '37.5',
        humidity: '',
        days: '21',
        turning: '4',
        lockdown: '18',
      ),
      () => IncubationSettings.fromText(
        temperature: '37.5',
        humidity: '55',
        days: '',
        turning: '4',
        lockdown: '18',
      ),
      () => IncubationSettings.fromText(
        temperature: '37.5',
        humidity: '55',
        days: '21',
        turning: '',
        lockdown: '18',
      ),
      () => IncubationSettings.fromText(
        temperature: '37.5',
        humidity: '55',
        days: '21',
        turning: '4',
        lockdown: '',
      ),
      () => IncubationSettings.fromText(
        temperature: 'warm',
        humidity: '55',
        days: '21',
        turning: '4',
        lockdown: '18',
      ),
    ]) {
      expect(call, throwsA(isA<FormatException>()));
    }
    final parsed = IncubationSettings.fromText(
      temperature: ' 37.5 ',
      humidity: '55',
      days: '21',
      turning: '4',
      lockdown: '18',
    );
    expect(parsed.sameValues(_valid), isTrue);
  });

  test('formatDecimal keeps at most one decimal without a trailing zero', () {
    expect(IncubationSettings.formatDecimal(37.5), '37.5');
    expect(IncubationSettings.formatDecimal(38), '38');
    expect(IncubationSettings.formatDecimal(2.25), '2.3');
    expect(IncubationSettings.formatDecimal(double.nan), '—');
  });

  test('labels state saved targets and whole numbers plainly', () {
    expect(_valid.temperatureLabel, '37.5 °C');
    expect(_valid.humidityLabel, '55%');
    expect(_valid.daysLabel, '21 days');
    expect(_valid.turningLabel, '4 h');
    expect(_valid.lockdownLabel, 'Day 18 of 21');
  });

  test('sameValues compares all five targets', () {
    expect(_valid.sameValues(_valid.copyWith()), isTrue);
    for (final other in [
      _valid.copyWith(targetTemperature: 37.6),
      _valid.copyWith(targetHumidity: 56),
      _valid.copyWith(incubationDays: 22),
      _valid.copyWith(turningIntervalHours: 5),
      _valid.copyWith(lockdownDay: 17),
    ]) {
      expect(_valid.sameValues(other), isFalse);
    }
  });
}
