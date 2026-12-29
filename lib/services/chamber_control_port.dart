/// Command seam between the operator console and the future approved
/// controller/protocol adapter.
///
/// No production implementation is bound here. The approved hardware map,
/// brooder lifecycle contract and protocol specification must be agreed before
/// a serial/ESP32 command adapter is written. Widgets and the console
/// controller only depend on this port, never on serial APIs.
library;

class ChamberCommandResult {
  const ChamberCommandResult.acknowledged({this.brooderDay})
    : acknowledged = true,
      error = null;

  const ChamberCommandResult.failed(String message)
    : acknowledged = false,
      error = message,
      brooderDay = null;

  /// True only when the device accepted the command. It does not prove a
  /// physical relay/fan changed state.
  final bool acknowledged;
  final String? error;

  /// Optional device-reported brooder day accompanying an acknowledged start.
  final int? brooderDay;

  bool get isSuccess => acknowledged;
}

/// Port consumed by `ChamberConsoleController`.
///
/// The future production adapter implements this interface over the approved
/// protocol. Until then only the explicit preview/in-memory implementation is
/// provided; it must stay clearly labelled as preview data.
abstract class ChamberControlPort {
  Future<ChamberCommandResult> startBrooder();

  Future<ChamberCommandResult> stopBrooder();

  Future<ChamberCommandResult> setBrooderTargetTemperature(double celsius);

  Future<ChamberCommandResult> setManualOverride(
    String actuatorId,
    bool enabled,
  );

  Future<ChamberCommandResult> requestActuatorState(
    String actuatorId,
    bool on,
  );
}

/// In-memory preview port used by the explicitly labelled preview console and
/// widget tests. It never opens a port or writes to hardware. Failure knobs
/// allow command-failure presentation to be exercised locally.
class PreviewChamberControlPort implements ChamberControlPort {
  PreviewChamberControlPort({
    this.failStart = false,
    this.failStop = false,
    this.failTarget = false,
    this.failManualOverride = false,
    this.failActuatorCommand = false,
    this.failureMessage = 'Preview: the command was not acknowledged.',
    this.startDay = 1,
  });

  bool failStart;
  bool failStop;
  bool failTarget;
  bool failManualOverride;
  bool failActuatorCommand;
  String failureMessage;
  int startDay;

  /// Recorded in-memory calls, useful for local verification only.
  final List<String> calls = <String>[];

  Future<ChamberCommandResult> _result(bool fail, {int? brooderDay}) async {
    // Yield once so callers can observe pending/STARTING/STOPPING states.
    await Future<void>.delayed(Duration.zero);
    if (fail) return ChamberCommandResult.failed(failureMessage);
    return ChamberCommandResult.acknowledged(brooderDay: brooderDay);
  }

  @override
  Future<ChamberCommandResult> startBrooder() {
    calls.add('startBrooder');
    return _result(failStart, brooderDay: startDay);
  }

  @override
  Future<ChamberCommandResult> stopBrooder() {
    calls.add('stopBrooder');
    return _result(failStop);
  }

  @override
  Future<ChamberCommandResult> setBrooderTargetTemperature(double celsius) {
    calls.add('setBrooderTargetTemperature:$celsius');
    return _result(failTarget);
  }

  @override
  Future<ChamberCommandResult> setManualOverride(
    String actuatorId,
    bool enabled,
  ) {
    calls.add('setManualOverride:$actuatorId:$enabled');
    return _result(failManualOverride);
  }

  @override
  Future<ChamberCommandResult> requestActuatorState(String actuatorId, bool on) {
    calls.add('requestActuatorState:$actuatorId:$on');
    return _result(failActuatorCommand);
  }
}
