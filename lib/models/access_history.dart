import 'shared_session_id.dart';

class AccessHistoryEvent {
  const AccessHistoryEvent({
    required this.id,
    required this.action,
    required this.createdAt,
    required this.actorId,
    required this.targetId,
  });
  final String id;
  final String action;
  final DateTime createdAt;
  final String? actorId;
  final String? targetId;

  String get description => switch (action) {
    'invite' => 'Monitor invitation recorded',
    'accept' => 'Invitation acceptance recorded',
    'revoke' => 'Monitor access removal recorded',
    'submit' => 'Hatch result submission recorded',
    'approve' => 'Result approval recorded',
    'return' => 'Result returned for correction',
    'invitation_expired' => 'Invitation expiry recorded',
    'batch_settings_saved' => 'Batch settings save recorded',
    _ => 'Other access activity recorded',
  };
}

/// Privacy projection only; never accepts extra audit/detail/account fields.
List<AccessHistoryEvent> parseAccessHistory(Object? raw, SharedSessionId id) {
  Map<String, dynamic> object(Object? value, Set<String> keys) {
    if (value is! Map ||
        value.keys.toSet().difference(keys).isNotEmpty ||
        keys.difference(value.keys.toSet()).isNotEmpty) {
      throw const FormatException('Invalid access history shape.');
    }
    return Map<String, dynamic>.from(value);
  }

  String signedId(Object? value) {
    if (value is! String ||
        RegExp(r'^(0|[1-9][0-9]*|-[1-9][0-9]*)$').stringMatch(value) != value) {
      throw const FormatException('Invalid audit identity.');
    }
    final number = BigInt.parse(value);
    if (number < BigInt.parse('-9223372036854775808') ||
        number > BigInt.parse('9223372036854775807')) {
      throw const FormatException('Audit identity out of bounds.');
    }
    return value;
  }

  String? uuid(Object? value) {
    if (value == null) return null;
    if (value is! String ||
        !RegExp(
          r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
        ).hasMatch(value)) {
      throw const FormatException('Invalid attribution.');
    }
    return value;
  }

  const actions = {
    'invite',
    'accept',
    'revoke',
    'submit',
    'approve',
    'return',
    'invitation_expired',
    'batch_settings_saved',
    'other',
  };
  final data = object(raw, {'api_version', 'session_id', 'events'});
  if (data['api_version'] is! int ||
      data['api_version'] != 1 ||
      signedId(data['session_id']) != id.value ||
      data['events'] is! List) {
    throw const FormatException('Invalid history envelope.');
  }
  final events = <AccessHistoryEvent>[];
  final identities = <String>{};
  for (final rawEvent in data['events'] as List) {
    final event = object(rawEvent, {
      'id',
      'session_id',
      'actor_user_id',
      'target_user_id',
      'action',
      'created_at',
    });
    final timestamp = event['created_at'];
    final time =
        timestamp is String &&
            RegExp(r'(Z|[+-][0-9]{2}:[0-9]{2})$').hasMatch(timestamp)
        ? DateTime.tryParse(timestamp)
        : null;
    if (signedId(event['session_id']) != id.value ||
        !actions.contains(event['action']) ||
        time == null) {
      throw const FormatException('Invalid history event.');
    }
    final next = AccessHistoryEvent(
      id: signedId(event['id']),
      action: event['action'] as String,
      createdAt: time,
      actorId: uuid(event['actor_user_id']),
      targetId: uuid(event['target_user_id']),
    );
    if (events.isNotEmpty) {
      final previous = events.last;
      if (next.createdAt.isBefore(previous.createdAt) ||
          (next.createdAt == previous.createdAt &&
              BigInt.parse(next.id) <= BigInt.parse(previous.id))) {
        throw const FormatException('Invalid history ordering.');
      }
    }
    if (!identities.add(next.id)) {
      throw const FormatException('Duplicate history identity.');
    }
    events.add(next);
  }
  return List.unmodifiable(events);
}
