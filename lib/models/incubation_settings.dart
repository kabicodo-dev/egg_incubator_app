/// The five saved incubation targets for one species preset or one batch.
///
/// These are saved targets, never live sensor readings and never a claim that
/// the incubator is operating at these values. [validate] returns
/// farmer-friendly wording so a screen can show the message as-is.
class IncubationSettings {
  const IncubationSettings({
    required this.targetTemperature,
    required this.targetHumidity,
    required this.incubationDays,
    required this.turningIntervalHours,
    required this.lockdownDay,
  });

  /// Inclusive allowed range for the target temperature in degrees Celsius.
  static const double minTemperature = 30.0;
  static const double maxTemperature = 45.0;

  /// Inclusive allowed range for the target relative humidity, in percent.
  static const double minHumidity = 0;
  static const double maxHumidity = 100;

  /// Inclusive allowed range for the planned incubation length.
  static const int minDays = 1;
  static const int maxDays = 60;

  /// Inclusive allowed range for the egg-turning interval, in whole hours.
  static const int minTurningHours = 1;
  static const int maxTurningHours = 24;

  /// Audit reasons are mandatory for settings writes and are stored with them.
  /// The backend enforces the same 10-500 character range.
  static const int minReasonLength = 10;
  static const int maxReasonLength = 500;

  final double targetTemperature;
  final double targetHumidity;
  final int incubationDays;
  final int turningIntervalHours;

  /// The incubation day lockdown starts on, counted from 1.
  final int lockdownDay;

  static const List<String> _mapKeys = [
    'target_temperature',
    'target_humidity',
    'incubation_days',
    'turning_interval_hours',
    'lockdown_day',
  ];

  /// Parses a stored settings row or an RPC response object.
  ///
  /// Accepts JSON numbers and numeric strings. Missing, blank, non-numeric,
  /// NaN and infinity values are rejected instead of being replaced with a
  /// made-up default.
  factory IncubationSettings.fromMap(Map<String, dynamic> map) {
    return IncubationSettings(
      targetTemperature: _decimal(map['target_temperature'], _mapKeys[0]),
      targetHumidity: _decimal(map['target_humidity'], _mapKeys[1]),
      incubationDays: _whole(map['incubation_days'], _mapKeys[2]),
      turningIntervalHours: _whole(map['turning_interval_hours'], _mapKeys[3]),
      lockdownDay: _whole(map['lockdown_day'], _mapKeys[4]),
    );
  }

  /// Parses the five text fields of an editor form.
  ///
  /// Throws a [FormatException] whose message is farmer-friendly when a field
  /// is blank or is not a usable number.
  factory IncubationSettings.fromText({
    required String temperature,
    required String humidity,
    required String days,
    required String turning,
    required String lockdown,
  }) {
    return IncubationSettings(
      targetTemperature: _decimalFromText(
        temperature,
        'Enter a target temperature in °C.',
      ),
      targetHumidity: _decimalFromText(
        humidity,
        'Enter a target humidity in %.',
      ),
      incubationDays: _wholeFromText(days, 'Enter the incubation days.'),
      turningIntervalHours: _wholeFromText(
        turning,
        'Enter the egg-turning interval in hours.',
      ),
      lockdownDay: _wholeFromText(lockdown, 'Enter the lockdown day.'),
    );
  }

  /// True only when every stored value can be read as a usable number.
  static bool canParse(Object? map) {
    if (map is! Map) return false;
    try {
      IncubationSettings.fromMap(Map<String, dynamic>.from(map));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The five RPC parameters shared by the settings write functions.
  Map<String, dynamic> toSaveParams() => {
    'p_target_temperature': targetTemperature,
    'p_target_humidity': targetHumidity,
    'p_incubation_days': incubationDays,
    'p_turning_interval_hours': turningIntervalHours,
    'p_lockdown_day': lockdownDay,
  };

  /// The same values under their stored column names, for readback checks.
  Map<String, dynamic> toMap() => {
    'target_temperature': targetTemperature,
    'target_humidity': targetHumidity,
    'incubation_days': incubationDays,
    'turning_interval_hours': turningIntervalHours,
    'lockdown_day': lockdownDay,
  };

  IncubationSettings copyWith({
    double? targetTemperature,
    double? targetHumidity,
    int? incubationDays,
    int? turningIntervalHours,
    int? lockdownDay,
  }) => IncubationSettings(
    targetTemperature: targetTemperature ?? this.targetTemperature,
    targetHumidity: targetHumidity ?? this.targetHumidity,
    incubationDays: incubationDays ?? this.incubationDays,
    turningIntervalHours: turningIntervalHours ?? this.turningIntervalHours,
    lockdownDay: lockdownDay ?? this.lockdownDay,
  );

  /// Returns a farmer-friendly problem description, or `null` when usable.
  ///
  /// NaN/infinity are rejected even though the comparison checks would let
  /// them through, and the lockdown day must stay before the hatch day.
  String? validate() {
    if (!targetTemperature.isFinite ||
        targetTemperature < minTemperature ||
        targetTemperature > maxTemperature) {
      return 'Enter a target temperature from 30.0 to 45.0 °C.';
    }
    if (!targetHumidity.isFinite ||
        targetHumidity < minHumidity ||
        targetHumidity > maxHumidity) {
      return 'Enter a target humidity from 0 to 100%.';
    }
    if (incubationDays < minDays || incubationDays > maxDays) {
      return 'Enter incubation days from 1 to 60.';
    }
    if (turningIntervalHours < minTurningHours ||
        turningIntervalHours > maxTurningHours) {
      return 'Enter an egg-turning interval from 1 to 24 hours.';
    }
    if (lockdownDay < 1 || lockdownDay >= incubationDays) {
      return 'Enter a lockdown day from 1 to ${incubationDays - 1}. '
          'Lockdown must start before hatch day.';
    }
    return null;
  }

  /// `37.5 °C`, or the same style for another saved temperature.
  String get temperatureLabel => '${formatDecimal(targetTemperature)} °C';

  /// `55%`, without a pointless trailing decimal.
  String get humidityLabel => '${formatDecimal(targetHumidity)}%';

  String get daysLabel => '$incubationDays days';

  /// `4 h`.
  String get turningLabel => '$turningIntervalHours h';

  /// `Day 18 of 21`.
  String get lockdownLabel => 'Day $lockdownDay of $incubationDays';

  /// One decimal at most, with a dot as the decimal separator.
  static String formatDecimal(double value) {
    if (!value.isFinite) return '—';
    final text = value.toStringAsFixed(1);
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }

  /// True when both objects describe exactly the same saved targets.
  bool sameValues(IncubationSettings other) =>
      targetTemperature == other.targetTemperature &&
      targetHumidity == other.targetHumidity &&
      incubationDays == other.incubationDays &&
      turningIntervalHours == other.turningIntervalHours &&
      lockdownDay == other.lockdownDay;

  static double _decimal(Object? value, String key) {
    final parsed = switch (value) {
      num number when number.isFinite => number.toDouble(),
      String text when text.trim().isNotEmpty => double.tryParse(text.trim()),
      _ => null,
    };
    if (parsed == null || !parsed.isFinite) {
      throw FormatException('Invalid $key.');
    }
    return parsed;
  }

  static int _whole(Object? value, String key) {
    final parsed = switch (value) {
      int number => number,
      double number when number.isFinite && number == number.roundToDouble() =>
        number.toInt(),
      String text when text.trim().isNotEmpty => int.tryParse(text.trim()),
      _ => null,
    };
    if (parsed == null) throw FormatException('Invalid $key.');
    return parsed;
  }

  static double _decimalFromText(String text, String message) {
    final trimmed = text.trim();
    final parsed = trimmed.isEmpty ? null : double.tryParse(trimmed);
    if (parsed == null || !parsed.isFinite) throw FormatException(message);
    return parsed;
  }

  static int _wholeFromText(String text, String message) {
    final trimmed = text.trim();
    final parsed = trimmed.isEmpty ? null : int.tryParse(trimmed);
    if (parsed == null) throw FormatException(message);
    return parsed;
  }
}
