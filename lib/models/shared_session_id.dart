/// Exact PostgreSQL bigint identity at the shared website/Android boundary.
///
/// JSON numbers are deliberately rejected: precision may already have been lost
/// before Dart receives them. This does not migrate legacy UI identifiers.
final class SharedSessionId {
  SharedSessionId._(this.value);

  final String value;

  static final _canonical = RegExp(r'^[1-9][0-9]*$');
  static final _maximum = BigInt.parse('9223372036854775807');
  static final _maximumExactUiInteger = BigInt.parse('9007199254740991');

  factory SharedSessionId.parse(Object? value) {
    if (value is! String ||
        _canonical.stringMatch(value) != value ||
        BigInt.parse(value) > _maximum) {
      throw const FormatException('Invalid shared session identity.');
    }
    return SharedSessionId._(value);
  }

  /// Compatibility seam only. A large identity must remain unavailable in the
  /// old int-based UI rather than rounding or opening a different batch.
  int? get exactLegacyInt {
    final parsed = BigInt.parse(value);
    return parsed <= _maximumExactUiInteger ? parsed.toInt() : null;
  }

  @override
  bool operator ==(Object other) =>
      other is SharedSessionId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}
