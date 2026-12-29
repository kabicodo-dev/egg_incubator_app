/// Presentation/application models for the SmartHatch Incubator + Brooder
/// operator console.
///
/// These models are deliberately transport-agnostic. Hardware capabilities,
/// lifecycle states and actuator observations are supplied by a future
/// approved controller/protocol adapter; the console never invents a pin,
/// a physical relay state or a lifecycle transition.
library;

/// What the device last reported for an actuator.
///
/// Missing telemetry is [unknown], never [off]. Old telemetry is [stale].
enum ActuatorObservation { on, off, unknown, stale, fault }

extension ActuatorObservationLabel on ActuatorObservation {
  String get label => switch (this) {
    ActuatorObservation.on => 'ON',
    ActuatorObservation.off => 'OFF',
    ActuatorObservation.unknown => 'UNKNOWN',
    ActuatorObservation.stale => 'STALE',
    ActuatorObservation.fault => 'FAULT',
  };
}

/// The last state the operator/app asked for. [automatic] means no manual
/// request is outstanding and the controller owns this actuator.
enum ActuatorRequestedState { automatic, on, off }

extension ActuatorRequestedStateLabel on ActuatorRequestedState {
  String get label => switch (this) {
    ActuatorRequestedState.automatic => 'AUTOMATIC',
    ActuatorRequestedState.on => 'ON',
    ActuatorRequestedState.off => 'OFF',
  };
}

/// Progress of the most recent command for one actuator.
///
/// [acknowledged] means the device accepted the command. It is NOT evidence
/// that a relay, fan or humidifier physically switched.
enum ActuatorCommandPhase { none, pending, acknowledged, rejected, failed }

extension ActuatorCommandPhaseLabel on ActuatorCommandPhase {
  String get label => switch (this) {
    ActuatorCommandPhase.none => 'No request',
    ActuatorCommandPhase.pending => 'Awaiting acknowledgement',
    ActuatorCommandPhase.acknowledged => 'Acknowledged — physical state not verified',
    ActuatorCommandPhase.rejected => 'Rejected by device',
    ActuatorCommandPhase.failed => 'Command failed',
  };
}

/// One actuator's observed state, requested state and command result.
class ActuatorStatus {
  const ActuatorStatus({
    required this.id,
    required this.label,
    required this.observed,
    this.requested = ActuatorRequestedState.automatic,
    this.commandPhase = ActuatorCommandPhase.none,
    this.detail,
    this.commandMessage,
    this.manualOverrideActive = false,
  });

  /// Stable contract id, e.g. `incubatorBulb`. Not a pin mapping.
  final String id;
  final String label;

  /// Device-reported or safely inferred observed state. Never defaulted to OFF.
  final ActuatorObservation observed;

  /// Last requested state. Kept separate from [observed] on purpose.
  final ActuatorRequestedState requested;
  final ActuatorCommandPhase commandPhase;

  /// Optional context such as an egg-turning schedule note.
  final String? detail;
  final String? commandMessage;
  final bool manualOverrideActive;

  bool get hasRequest => requested != ActuatorRequestedState.automatic;

  bool get requestedDiffersFromObserved {
    if (!hasRequest) return false;
    if (observed != ActuatorObservation.on &&
        observed != ActuatorObservation.off) {
      return false;
    }
    return (requested == ActuatorRequestedState.on) !=
        (observed == ActuatorObservation.on);
  }

  static const Object _unset = Object();

  ActuatorStatus copyWith({
    ActuatorObservation? observed,
    ActuatorRequestedState? requested,
    ActuatorCommandPhase? commandPhase,
    Object? detail = _unset,
    Object? commandMessage = _unset,
    bool? manualOverrideActive,
  }) {
    return ActuatorStatus(
      id: id,
      label: label,
      observed: observed ?? this.observed,
      requested: requested ?? this.requested,
      commandPhase: commandPhase ?? this.commandPhase,
      detail: identical(detail, _unset) ? this.detail : detail as String?,
      commandMessage: identical(commandMessage, _unset)
          ? this.commandMessage
          : commandMessage as String?,
      manualOverrideActive:
          manualOverrideActive ?? this.manualOverrideActive,
    );
  }
}

/// State of a sensor reading. [stale] may still carry the last reported value,
/// which must be clearly labelled as non-current.
enum ReadingStatus { current, unknown, stale, fault }

extension ReadingStatusLabel on ReadingStatus {
  String get label => switch (this) {
    ReadingStatus.current => 'CURRENT',
    ReadingStatus.unknown => 'UNKNOWN',
    ReadingStatus.stale => 'STALE',
    ReadingStatus.fault => 'FAULT',
  };
}

class ChamberReading {
  const ChamberReading.current(this.value, {this.timestamp})
    : status = ReadingStatus.current,
      assert(value != null);

  const ChamberReading.unknown()
    : value = null,
      status = ReadingStatus.unknown,
      timestamp = null;

  const ChamberReading.stale(this.value, {this.timestamp})
    : status = ReadingStatus.stale;

  const ChamberReading.fault()
    : value = null,
      status = ReadingStatus.fault,
      timestamp = null;

  final double? value;
  final ReadingStatus status;
  final DateTime? timestamp;

  bool get isAvailable => status == ReadingStatus.current && value != null;
  bool get isStale => status == ReadingStatus.stale;

  static const Object _unset = Object();

  ChamberReading copyWith({
    ReadingStatus? status,
    Object? value = _unset,
    Object? timestamp = _unset,
  }) {
    final nextValue = identical(value, _unset) ? this.value : value as double?;
    final nextTimestamp = identical(timestamp, _unset)
        ? this.timestamp
        : timestamp as DateTime?;
    switch (status ?? this.status) {
      case ReadingStatus.current:
        return ChamberReading.current(nextValue, timestamp: nextTimestamp);
      case ReadingStatus.unknown:
        return ChamberReading.unknown();
      case ReadingStatus.stale:
        return ChamberReading.stale(nextValue, timestamp: nextTimestamp);
      case ReadingStatus.fault:
        return ChamberReading.fault();
    }
  }
}

/// Explicit brooder lifecycle states from the operator-interface contract.
///
/// The brooder is an independent chamber. These states do not depend on the
/// incubation countdown and nothing starts automatically.
enum BrooderLifecycleState {
  idle,
  starting,
  brooding,
  stopping,
  stopped,
  fault,
  unknown,
}

extension BrooderLifecycleInfo on BrooderLifecycleState {
  String get label => switch (this) {
    BrooderLifecycleState.idle => 'IDLE',
    BrooderLifecycleState.starting => 'STARTING',
    BrooderLifecycleState.brooding => 'BROODING',
    BrooderLifecycleState.stopping => 'STOPPING',
    BrooderLifecycleState.stopped => 'STOPPED',
    BrooderLifecycleState.fault => 'FAULT',
    BrooderLifecycleState.unknown => 'UNKNOWN',
  };

  String get description => switch (this) {
    BrooderLifecycleState.idle => 'Brooder has not started.',
    BrooderLifecycleState.starting => 'Start request is being processed.',
    BrooderLifecycleState.brooding =>
      'Device has acknowledged the lifecycle transition.',
    BrooderLifecycleState.stopping => 'Stop request is being processed.',
    BrooderLifecycleState.stopped => 'Brooder has stopped.',
    BrooderLifecycleState.fault => 'A brooder-related fault exists.',
    BrooderLifecycleState.unknown => 'Device state cannot be established.',
  };

  bool get isBusy =>
      this == BrooderLifecycleState.starting ||
      this == BrooderLifecycleState.stopping;

  bool get canRequestStart =>
      this == BrooderLifecycleState.idle ||
      this == BrooderLifecycleState.stopped;

  /// Stopping is also offered in FAULT because it is the safe-direction
  /// request. It still goes through the same acknowledged command path.
  bool get canRequestStop =>
      this == BrooderLifecycleState.brooding ||
      this == BrooderLifecycleState.fault;
}

/// Incubator lifecycle shown in the incubator section.
enum IncubationLifecycleState { notStarted, incubating, lockdown, completed, unknown }

extension IncubationLifecycleLabel on IncubationLifecycleState {
  String get label => switch (this) {
    IncubationLifecycleState.notStarted => 'NOT STARTED',
    IncubationLifecycleState.incubating => 'INCUBATING',
    IncubationLifecycleState.lockdown => 'LOCKDOWN',
    IncubationLifecycleState.completed => 'COMPLETED',
    IncubationLifecycleState.unknown => 'UNKNOWN',
  };
}

enum ConsoleConnectionState { loading, connected, disconnected, stale, fault, preview }

enum ChamberId { incubator, brooder, system }

extension ChamberIdLabel on ChamberId {
  String get label => switch (this) {
    ChamberId.incubator => 'INCUBATOR',
    ChamberId.brooder => 'BROODER',
    ChamberId.system => 'SYSTEM',
  };
}

enum ChamberFaultSeverity { warning, fault }

/// A reported fault/interlock. [blocksManualOverride] comes from the controller
/// contract; the UI never decides that a fault is harmless.
class ChamberFault {
  const ChamberFault({
    required this.id,
    required this.chamber,
    required this.title,
    required this.message,
    this.severity = ChamberFaultSeverity.fault,
    this.blocksManualOverride = false,
  });

  final String id;
  final ChamberId chamber;
  final String title;
  final String message;
  final ChamberFaultSeverity severity;
  final bool blocksManualOverride;
}

/// Hardware capabilities from the future approved hardware map.
///
/// Optional items stay hidden until their map entry is confirmed. Manual
/// override is allow-listed per actuator and is empty by default because no
/// manual-control command contract is approved yet.
class ChamberHardwareCapabilities {
  const ChamberHardwareCapabilities({
    this.exhaustFan = false,
    this.brooderFan = false,
    this.brooderHumidifier = false,
    this.brooderTargetConfiguration = false,
    this.manualOverrideActuators = const <String>{},
  });

  final bool exhaustFan;
  final bool brooderFan;
  final bool brooderHumidifier;
  final bool brooderTargetConfiguration;
  final Set<String> manualOverrideActuators;

  bool supportsManualOverride(String actuatorId) =>
      manualOverrideActuators.contains(actuatorId);

  static const Object _unset = Object();

  ChamberHardwareCapabilities copyWith({
    bool? exhaustFan,
    bool? brooderFan,
    bool? brooderHumidifier,
    bool? brooderTargetConfiguration,
    Object? manualOverrideActuators = _unset,
  }) {
    return ChamberHardwareCapabilities(
      exhaustFan: exhaustFan ?? this.exhaustFan,
      brooderFan: brooderFan ?? this.brooderFan,
      brooderHumidifier: brooderHumidifier ?? this.brooderHumidifier,
      brooderTargetConfiguration:
          brooderTargetConfiguration ?? this.brooderTargetConfiguration,
      manualOverrideActuators: identical(manualOverrideActuators, _unset)
          ? this.manualOverrideActuators
          : manualOverrideActuators as Set<String>,
    );
  }
}

class IncubatorChamberState {
  const IncubatorChamberState({
    required this.temperature,
    required this.humidity,
    required this.targetTemperature,
    required this.targetHumidityLow,
    required this.targetHumidityHigh,
    required this.lifecycle,
    required this.bulb,
    required this.circulationFan,
    required this.exhaustFan,
    required this.humidifier,
    required this.eggTurning,
  });

  final ChamberReading temperature;
  final ChamberReading humidity;
  final double? targetTemperature;
  final double? targetHumidityLow;
  final double? targetHumidityHigh;
  final IncubationLifecycleState lifecycle;
  final ActuatorStatus bulb;
  final ActuatorStatus circulationFan;
  final ActuatorStatus exhaustFan;
  final ActuatorStatus humidifier;
  final ActuatorStatus eggTurning;

  List<ActuatorStatus> get actuators => [
    bulb,
    circulationFan,
    exhaustFan,
    humidifier,
    eggTurning,
  ];

  bool get hasManualOverride =>
      actuators.any((actuator) => actuator.manualOverrideActive);

  bool get hasSensorFault =>
      temperature.status == ReadingStatus.fault ||
      humidity.status == ReadingStatus.fault;

  static const Object _unset = Object();

  IncubatorChamberState copyWith({
    ChamberReading? temperature,
    ChamberReading? humidity,
    Object? targetTemperature = _unset,
    Object? targetHumidityLow = _unset,
    Object? targetHumidityHigh = _unset,
    IncubationLifecycleState? lifecycle,
    ActuatorStatus? bulb,
    ActuatorStatus? circulationFan,
    ActuatorStatus? exhaustFan,
    ActuatorStatus? humidifier,
    ActuatorStatus? eggTurning,
  }) {
    return IncubatorChamberState(
      temperature: temperature ?? this.temperature,
      humidity: humidity ?? this.humidity,
      targetTemperature: identical(targetTemperature, _unset)
          ? this.targetTemperature
          : targetTemperature as double?,
      targetHumidityLow: identical(targetHumidityLow, _unset)
          ? this.targetHumidityLow
          : targetHumidityLow as double?,
      targetHumidityHigh: identical(targetHumidityHigh, _unset)
          ? this.targetHumidityHigh
          : targetHumidityHigh as double?,
      lifecycle: lifecycle ?? this.lifecycle,
      bulb: bulb ?? this.bulb,
      circulationFan: circulationFan ?? this.circulationFan,
      exhaustFan: exhaustFan ?? this.exhaustFan,
      humidifier: humidifier ?? this.humidifier,
      eggTurning: eggTurning ?? this.eggTurning,
    );
  }
}

class BrooderChamberState {
  const BrooderChamberState({
    required this.temperature,
    required this.humidity,
    required this.targetTemperature,
    required this.lifecycle,
    required this.day,
    required this.bulb,
    required this.fan,
    required this.humidifier,
  });

  final ChamberReading temperature;
  final ChamberReading humidity;
  final double? targetTemperature;
  final BrooderLifecycleState lifecycle;

  /// Null means the device has not established a brooder day (for example
  /// while IDLE/UNKNOWN). The UI shows a dash, never Day 1.
  final int? day;
  final ActuatorStatus bulb;

  /// Stored even when the map is unconfirmed; the UI only renders it when
  /// [ChamberHardwareCapabilities.brooderFan] is true.
  final ActuatorStatus fan;
  final ActuatorStatus humidifier;

  List<ActuatorStatus> get actuators => [bulb, fan, humidifier];

  bool get hasManualOverride =>
      actuators.any((actuator) => actuator.manualOverrideActive);

  bool get hasSensorFault =>
      temperature.status == ReadingStatus.fault ||
      humidity.status == ReadingStatus.fault;

  static const Object _unset = Object();

  BrooderChamberState copyWith({
    ChamberReading? temperature,
    ChamberReading? humidity,
    Object? targetTemperature = _unset,
    BrooderLifecycleState? lifecycle,
    Object? day = _unset,
    ActuatorStatus? bulb,
    ActuatorStatus? fan,
    ActuatorStatus? humidifier,
  }) {
    return BrooderChamberState(
      temperature: temperature ?? this.temperature,
      humidity: humidity ?? this.humidity,
      targetTemperature: identical(targetTemperature, _unset)
          ? this.targetTemperature
          : targetTemperature as double?,
      lifecycle: lifecycle ?? this.lifecycle,
      day: identical(day, _unset) ? this.day : day as int?,
      bulb: bulb ?? this.bulb,
      fan: fan ?? this.fan,
      humidifier: humidifier ?? this.humidifier,
    );
  }
}

class HardwareConsoleSnapshot {
  const HardwareConsoleSnapshot({
    required this.connection,
    required this.previewData,
    required this.incubator,
    required this.brooder,
    required this.capabilities,
    this.connectionMessage,
    this.lastUpdated,
    this.faults = const <ChamberFault>[],
  });

  final ConsoleConnectionState connection;
  final String? connectionMessage;
  final DateTime? lastUpdated;

  /// True only for the explicitly labelled local preview/simulation fixture.
  final bool previewData;
  final IncubatorChamberState incubator;
  final BrooderChamberState brooder;
  final ChamberHardwareCapabilities capabilities;
  final List<ChamberFault> faults;

  bool get commandsAllowed =>
      connection == ConsoleConnectionState.connected ||
      (connection == ConsoleConnectionState.preview && previewData);

  bool get hasBlockingSafetyCondition =>
      incubator.hasSensorFault ||
      brooder.hasSensorFault ||
      faults.any((fault) => fault.blocksManualOverride);

  static const Object _unset = Object();

  HardwareConsoleSnapshot copyWith({
    ConsoleConnectionState? connection,
    Object? connectionMessage = _unset,
    Object? lastUpdated = _unset,
    bool? previewData,
    IncubatorChamberState? incubator,
    BrooderChamberState? brooder,
    ChamberHardwareCapabilities? capabilities,
    List<ChamberFault>? faults,
  }) {
    return HardwareConsoleSnapshot(
      connection: connection ?? this.connection,
      connectionMessage: identical(connectionMessage, _unset)
          ? this.connectionMessage
          : connectionMessage as String?,
      lastUpdated: identical(lastUpdated, _unset)
          ? this.lastUpdated
          : lastUpdated as DateTime?,
      previewData: previewData ?? this.previewData,
      incubator: incubator ?? this.incubator,
      brooder: brooder ?? this.brooder,
      capabilities: capabilities ?? this.capabilities,
      faults: faults ?? this.faults,
    );
  }

  /// Illustrative sample values only. Never presented as a device connection.
  factory HardwareConsoleSnapshot.preview() {
    return const HardwareConsoleSnapshot(
      connection: ConsoleConnectionState.preview,
      previewData: true,
      connectionMessage:
          'Preview data only — sample values, not connected to hardware.',
      incubator: IncubatorChamberState(
        temperature: ChamberReading.current(37.5),
        humidity: ChamberReading.current(52),
        targetTemperature: 37.5,
        targetHumidityLow: 45,
        targetHumidityHigh: 55,
        lifecycle: IncubationLifecycleState.incubating,
        bulb: ActuatorStatus(
          id: 'incubatorBulb',
          label: 'Incubator bulb',
          observed: ActuatorObservation.on,
        ),
        circulationFan: ActuatorStatus(
          id: 'incubatorFan',
          label: 'Circulation fan',
          observed: ActuatorObservation.on,
        ),
        exhaustFan: ActuatorStatus(
          id: 'exhaustFan',
          label: 'Exhaust fan',
          observed: ActuatorObservation.off,
        ),
        humidifier: ActuatorStatus(
          id: 'incubatorHumidifier',
          label: 'Humidifier',
          observed: ActuatorObservation.off,
        ),
        eggTurning: ActuatorStatus(
          id: 'eggTurningServo',
          label: 'Egg turning',
          observed: ActuatorObservation.on,
          detail: 'Scheduled — every 4 hours',
        ),
      ),
      brooder: BrooderChamberState(
        temperature: ChamberReading.current(32.0),
        humidity: ChamberReading.current(50),
        targetTemperature: 32.0,
        lifecycle: BrooderLifecycleState.idle,
        day: null,
        bulb: ActuatorStatus(
          id: 'brooderBulb',
          label: 'Brooder bulb',
          observed: ActuatorObservation.off,
        ),
        fan: ActuatorStatus(
          id: 'brooderFan',
          label: 'Brooder fan',
          observed: ActuatorObservation.unknown,
        ),
        humidifier: ActuatorStatus(
          id: 'brooderHumidifier',
          label: 'Brooder humidifier',
          observed: ActuatorObservation.off,
        ),
      ),
      capabilities: ChamberHardwareCapabilities(
        exhaustFan: true,
        brooderFan: false,
        brooderHumidifier: true,
        brooderTargetConfiguration: true,
      ),
    );
  }
}

/// Result of checking whether a manual override may be enabled/changed.
class ManualOverrideAvailability {
  const ManualOverrideAvailability({
    required this.supported,
    required this.canEnableOrChange,
    required this.canReturnToAutomatic,
    this.blockedReason,
  });

  final bool supported;
  final bool canEnableOrChange;
  final bool canReturnToAutomatic;
  final String? blockedReason;
}

/// Pure policy for manual override. Manual controls never bypass sensor fault
/// protection, blocking safety interlocks or a missing approved capability.
abstract final class ManualOverridePolicy {
  static ManualOverrideAvailability evaluate({
    required HardwareConsoleSnapshot snapshot,
    required ActuatorStatus actuator,
  }) {
    final supported = snapshot.capabilities.supportsManualOverride(
      actuator.id,
    );
    if (!supported) {
      return const ManualOverrideAvailability(
        supported: false,
        canEnableOrChange: false,
        canReturnToAutomatic: false,
        blockedReason:
            'Manual override is not supported by the approved firmware contract.',
      );
    }
    if (!snapshot.commandsAllowed) {
      const reason = 'Manual override is unavailable while device state is not connected.';
      return const ManualOverrideAvailability(
        supported: true,
        canEnableOrChange: false,
        canReturnToAutomatic: false,
        blockedReason: reason,
      );
    }
    final canReturn = true;
    if (snapshot.incubator.hasSensorFault || snapshot.brooder.hasSensorFault) {
      return ManualOverrideAvailability(
        supported: true,
        canEnableOrChange: false,
        canReturnToAutomatic: canReturn,
        blockedReason:
            'Blocked: sensor fault protection is active. Manual control cannot bypass it.',
      );
    }
    for (final fault in snapshot.faults) {
      if (fault.blocksManualOverride) {
        return ManualOverrideAvailability(
          supported: true,
          canEnableOrChange: false,
          canReturnToAutomatic: canReturn,
          blockedReason: 'Blocked by safety interlock: ${fault.title}.',
        );
      }
    }
    if (actuator.observed == ActuatorObservation.fault) {
      return ManualOverrideAvailability(
        supported: true,
        canEnableOrChange: false,
        canReturnToAutomatic: canReturn,
        blockedReason:
            'Blocked: this actuator reports a fault. Manual control stays disabled.',
      );
    }
    return const ManualOverrideAvailability(
      supported: true,
      canEnableOrChange: true,
      canReturnToAutomatic: true,
    );
  }
}
