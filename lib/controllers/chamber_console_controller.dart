import 'package:flutter/foundation.dart';

import '../models/chamber_console_models.dart';
import '../models/farmer_notice.dart';
import '../services/chamber_control_port.dart';

/// Application state for the Incubator + Brooder operator console.
///
/// Presentation widgets read the immutable [snapshot] and call these intent
/// methods. All device communication goes through [ChamberControlPort]; this
/// controller never imports a serial transport or protocol implementation.
///
/// A command acknowledgement updates the requested/command state only. The
/// observed actuator state is changed only by a new device snapshot, so an ACK
/// can never be mistaken for physical relay verification.
class ChamberConsoleController extends ChangeNotifier {
  ChamberConsoleController({
    required HardwareConsoleSnapshot snapshot,
    required ChamberControlPort port,
  }) : _snapshot = snapshot,
       _port = port;

  /// Preview-only controller used by the diagnostics page until the approved
  /// hardware/controller contracts are bound. Clearly marked as preview data.
  factory ChamberConsoleController.preview() {
    return ChamberConsoleController(
      snapshot: HardwareConsoleSnapshot.preview(),
      port: PreviewChamberControlPort(),
    );
  }

  final ChamberControlPort _port;
  HardwareConsoleSnapshot _snapshot;
  FarmerNotice? _notice;
  int _noticeRevision = 0;
  bool _targetCommandPending = false;
  bool _disposed = false;

  HardwareConsoleSnapshot get snapshot => _snapshot;
  FarmerNotice? get notice => _notice;
  int get noticeRevision => _noticeRevision;
  bool get targetCommandPending => _targetCommandPending;

  bool get isBrooderCommandPending => _snapshot.brooder.lifecycle.isBusy;

  /// Why device commands are unavailable for the current connection state.
  String? get commandBlockReason {
    switch (_snapshot.connection) {
      case ConsoleConnectionState.loading:
        return 'Device state is still loading.';
      case ConsoleConnectionState.disconnected:
        return _snapshot.connectionMessage ??
            'Disconnected. Controls are disabled until a device connection is established.';
      case ConsoleConnectionState.stale:
        return _snapshot.connectionMessage ??
            'Data is stale. Controls are disabled until fresh device state arrives.';
      case ConsoleConnectionState.fault:
        return _snapshot.connectionMessage ??
            'Connection fault. Controls are disabled.';
      case ConsoleConnectionState.connected:
      case ConsoleConnectionState.preview:
        if (_snapshot.commandsAllowed) return null;
        return 'Controls are unavailable because the device connection is not verified.';
    }
  }

  ActuatorStatus? actuatorById(String actuatorId) {
    for (final actuator in [
      ..._snapshot.incubator.actuators,
      ..._snapshot.brooder.actuators,
    ]) {
      if (actuator.id == actuatorId) return actuator;
    }
    return null;
  }

  ManualOverrideAvailability manualOverrideAvailability(String actuatorId) {
    final actuator = actuatorById(actuatorId);
    if (actuator == null) {
      return const ManualOverrideAvailability(
        supported: false,
        canEnableOrChange: false,
        canReturnToAutomatic: false,
        blockedReason: 'Unknown actuator.',
      );
    }
    return ManualOverridePolicy.evaluate(
      snapshot: _snapshot,
      actuator: actuator,
    );
  }

  /// Replaces the snapshot from a future telemetry/controller adapter.
  ///
  /// No production adapter calls this yet; tests and preview fixtures use it.
  void applySnapshot(HardwareConsoleSnapshot next) {
    _snapshot = next;
    _notify();
  }

  // ── Brooder lifecycle ────────────────────────────────────────────────────

  /// Starts brooding only after the operator explicitly confirms physical
  /// transfer of hatchlings. There is no automatic start from incubation time.
  Future<bool> startBrooder({required bool transferConfirmed}) async {
    if (!transferConfirmed) {
      _setNotice(
        const FarmerNotice(
          title: 'Physical transfer not confirmed',
          message:
              'Confirm that the hatchlings are physically in the brooder before starting.',
          tone: FarmerNoticeTone.error,
        ),
      );
      return false;
    }
    if (!_snapshot.brooder.lifecycle.canRequestStart) {
      return false;
    }
    final blocked = commandBlockReason;
    if (blocked != null) {
      _setNotice(
        FarmerNotice(
          title: 'Brooder start unavailable',
          message: blocked,
          tone: FarmerNoticeTone.error,
        ),
      );
      return false;
    }

    _setNotice(null);
    _snapshot = _snapshot.copyWith(
      brooder: _snapshot.brooder.copyWith(
        lifecycle: BrooderLifecycleState.starting,
      ),
    );
    _notify();

    final result = await _runCommand(_port.startBrooder);
    if (_disposed) return false;

    if (result.isSuccess) {
      _snapshot = _snapshot.copyWith(
        brooder: _snapshot.brooder.copyWith(
          lifecycle: BrooderLifecycleState.brooding,
          day: result.brooderDay ?? _snapshot.brooder.day,
        ),
      );
      _setNotice(
        const FarmerNotice(
          title: 'Brooder start acknowledged',
          message:
              'Device acknowledged the transition to BROODING. This confirms the lifecycle request, not physical heating.',
          tone: FarmerNoticeTone.information,
        ),
      );
      _notify();
      return true;
    }

    _snapshot = _snapshot.copyWith(
      brooder: _snapshot.brooder.copyWith(lifecycle: BrooderLifecycleState.fault),
    );
    _setNotice(
      FarmerNotice(
        title: 'Brooder start failed',
        message: result.error ?? 'The start request was not acknowledged.',
        tone: FarmerNoticeTone.error,
      ),
    );
    _notify();
    return false;
  }

  Future<bool> stopBrooder() async {
    if (!_snapshot.brooder.lifecycle.canRequestStop) {
      return false;
    }
    final blocked = commandBlockReason;
    if (blocked != null) {
      _setNotice(
        FarmerNotice(
          title: 'Brooder stop unavailable',
          message: blocked,
          tone: FarmerNoticeTone.error,
        ),
      );
      return false;
    }

    _setNotice(null);
    _snapshot = _snapshot.copyWith(
      brooder: _snapshot.brooder.copyWith(
        lifecycle: BrooderLifecycleState.stopping,
      ),
    );
    _notify();

    final result = await _runCommand(_port.stopBrooder);
    if (_disposed) return false;

    if (result.isSuccess) {
      _snapshot = _snapshot.copyWith(
        brooder: _snapshot.brooder.copyWith(
          lifecycle: BrooderLifecycleState.stopped,
        ),
      );
      _setNotice(
        const FarmerNotice(
          title: 'Brooder stop acknowledged',
          message:
              'Device acknowledged the transition to STOPPED. Check the brooder before relying on it.',
          tone: FarmerNoticeTone.information,
        ),
      );
      _notify();
      return true;
    }

    _snapshot = _snapshot.copyWith(
      brooder: _snapshot.brooder.copyWith(lifecycle: BrooderLifecycleState.fault),
    );
    _setNotice(
      FarmerNotice(
        title: 'Brooder stop failed',
        message: result.error ?? 'The stop request was not acknowledged.',
        tone: FarmerNoticeTone.error,
      ),
    );
    _notify();
    return false;
  }

  // ── Brooder target temperature ───────────────────────────────────────────

  Future<bool> setBrooderTargetTemperature(double celsius) async {
    if (!celsius.isFinite || celsius <= 0 || celsius >= 100) {
      _setNotice(
        const FarmerNotice(
          title: 'Invalid brooder target',
          message: 'Enter a valid temperature in °C.',
          tone: FarmerNoticeTone.error,
        ),
      );
      return false;
    }
    if (!_snapshot.capabilities.brooderTargetConfiguration) {
      _setNotice(
        const FarmerNotice(
          title: 'Target editing unavailable',
          message:
              'Brooder target editing is not enabled by the approved firmware contract.',
          tone: FarmerNoticeTone.error,
        ),
      );
      return false;
    }
    final blocked = commandBlockReason;
    if (blocked != null) {
      _setNotice(
        FarmerNotice(
          title: 'Target editing unavailable',
          message: blocked,
          tone: FarmerNoticeTone.error,
        ),
      );
      return false;
    }
    if (_targetCommandPending) return false;

    _targetCommandPending = true;
    _notify();

    final result = await _runCommand(
      () => _port.setBrooderTargetTemperature(celsius),
    );
    if (_disposed) return false;

    _targetCommandPending = false;
    if (result.isSuccess) {
      _snapshot = _snapshot.copyWith(
        brooder: _snapshot.brooder.copyWith(targetTemperature: celsius),
      );
      _setNotice(
        FarmerNotice(
          title: 'Brooder target updated',
          message:
              'Device acknowledged ${celsius.toStringAsFixed(1)} °C. This is a target, not a measured reading.',
          tone: FarmerNoticeTone.information,
        ),
      );
      _notify();
      return true;
    }

    _setNotice(
      FarmerNotice(
        title: 'Brooder target update failed',
        message: result.error ?? 'The target change was not acknowledged.',
        tone: FarmerNoticeTone.error,
      ),
    );
    _notify();
    return false;
  }

  // ── Manual override ──────────────────────────────────────────────────────

  Future<bool> enableManualOverride(String actuatorId) async {
    final actuator = actuatorById(actuatorId);
    if (actuator == null) return false;
    final availability = manualOverrideAvailability(actuatorId);
    if (!availability.supported) {
      _setNotice(
        FarmerNotice(
          title: 'Manual override unavailable',
          message:
              availability.blockedReason ??
              'Manual override is not supported by the approved firmware contract.',
          tone: FarmerNoticeTone.error,
        ),
      );
      return false;
    }
    if (!availability.canEnableOrChange) {
      _setNotice(
        FarmerNotice(
          title: 'Manual override blocked',
          message:
              availability.blockedReason ??
              'Safety conditions prevent manual override.',
          tone: FarmerNoticeTone.error,
        ),
      );
      return false;
    }

    final result = await _runCommand(
      () => _port.setManualOverride(actuatorId, true),
    );
    if (_disposed) return false;

    if (result.isSuccess) {
      _updateActuator(
        actuatorId,
        (current) => current.copyWith(manualOverrideActive: true),
      );
      _setNotice(
        FarmerNotice(
          title: 'Manual override enabled',
          message:
              'Automatic control is overridden for ${actuator.label}. Use Return to automatic to release it.',
          tone: FarmerNoticeTone.warning,
        ),
      );
      _notify();
      return true;
    }

    _setNotice(
      FarmerNotice(
        title: 'Manual override failed',
        message: result.error ?? 'The device did not acknowledge manual mode.',
        tone: FarmerNoticeTone.error,
      ),
    );
    _notify();
    return false;
  }

  Future<bool> returnToAutomatic(String actuatorId) async {
    final actuator = actuatorById(actuatorId);
    if (actuator == null) return false;
    final availability = manualOverrideAvailability(actuatorId);
    if (!availability.supported) {
      _setNotice(
        FarmerNotice(
          title: 'Return to automatic unavailable',
          message:
              availability.blockedReason ??
              'Manual override is not supported for this actuator.',
          tone: FarmerNoticeTone.error,
        ),
      );
      return false;
    }
    if (!availability.canReturnToAutomatic) {
      _setNotice(
        FarmerNotice(
          title: 'Return to automatic failed',
          message: availability.blockedReason ?? 'Device state is not connected.',
          tone: FarmerNoticeTone.error,
        ),
      );
      return false;
    }

    final result = await _runCommand(
      () => _port.setManualOverride(actuatorId, false),
    );
    if (_disposed) return false;

    if (result.isSuccess) {
      _updateActuator(
        actuatorId,
        (current) => current.copyWith(
          manualOverrideActive: false,
          requested: ActuatorRequestedState.automatic,
          commandPhase: ActuatorCommandPhase.none,
          commandMessage: null,
        ),
      );
      _setNotice(
        FarmerNotice(
          title: 'Returned to automatic',
          message:
              'Automatic control owns ${actuator.label} again. Device acknowledged the request.',
          tone: FarmerNoticeTone.information,
        ),
      );
      _notify();
      return true;
    }

    _setNotice(
      FarmerNotice(
        title: 'Return to automatic failed',
        message:
            result.error ?? 'The device did not acknowledge automatic mode.',
        tone: FarmerNoticeTone.error,
      ),
    );
    _notify();
    return false;
  }

  Future<bool> setManualActuatorState(String actuatorId, bool on) async {
    final actuator = actuatorById(actuatorId);
    if (actuator == null) return false;
    if (!actuator.manualOverrideActive) {
      _setNotice(
        const FarmerNotice(
          title: 'Manual override not enabled',
          message:
              'Enable manual override explicitly before changing an actuator.',
          tone: FarmerNoticeTone.error,
        ),
      );
      return false;
    }
    final availability = manualOverrideAvailability(actuatorId);
    if (!availability.supported) {
      _setNotice(
        FarmerNotice(
          title: 'Manual command unavailable',
          message:
              availability.blockedReason ??
              'Manual override is not supported for this actuator.',
          tone: FarmerNoticeTone.error,
        ),
      );
      return false;
    }
    if (!availability.canEnableOrChange) {
      _setNotice(
        FarmerNotice(
          title: 'Manual command blocked',
          message:
              availability.blockedReason ??
              'Safety conditions prevent manual changes.',
          tone: FarmerNoticeTone.error,
        ),
      );
      return false;
    }

    final requested = on
        ? ActuatorRequestedState.on
        : ActuatorRequestedState.off;
    _updateActuator(
      actuatorId,
      (current) => current.copyWith(
        requested: requested,
        commandPhase: ActuatorCommandPhase.pending,
        commandMessage: null,
      ),
    );
    _notify();

    final result = await _runCommand(
      () => _port.requestActuatorState(actuatorId, on),
    );
    if (_disposed) return false;

    if (result.isSuccess) {
      // Observed state is intentionally untouched: an acknowledgement does
      // not verify that the physical relay or fan switched.
      _updateActuator(
        actuatorId,
        (current) => current.copyWith(
          requested: requested,
          commandPhase: ActuatorCommandPhase.acknowledged,
          commandMessage: null,
        ),
      );
      _notify();
      return true;
    }

    final message = result.error ?? 'The command was not acknowledged.';
    _updateActuator(
      actuatorId,
      (current) => current.copyWith(
        requested: requested,
        commandPhase: ActuatorCommandPhase.failed,
        commandMessage: message,
      ),
    );
    _setNotice(
      FarmerNotice(
        title: 'Manual command failed',
        message: message,
        tone: FarmerNoticeTone.error,
      ),
    );
    _notify();
    return false;
  }

  // ── Internal helpers ─────────────────────────────────────────────────────

  Future<ChamberCommandResult> _runCommand(
    Future<ChamberCommandResult> Function() command,
  ) async {
    try {
      return await command();
    } catch (error) {
      return ChamberCommandResult.failed('$error');
    }
  }

  void _updateActuator(
    String actuatorId,
    ActuatorStatus Function(ActuatorStatus current) update,
  ) {
    final inc = _snapshot.incubator;
    final bro = _snapshot.brooder;
    var nextInc = inc;
    var nextBro = bro;
    var found = false;

    switch (actuatorId) {
      case 'incubatorBulb':
        nextInc = inc.copyWith(bulb: update(inc.bulb));
        found = true;
      case 'incubatorFan':
        nextInc = inc.copyWith(circulationFan: update(inc.circulationFan));
        found = true;
      case 'exhaustFan':
        nextInc = inc.copyWith(exhaustFan: update(inc.exhaustFan));
        found = true;
      case 'incubatorHumidifier':
        nextInc = inc.copyWith(humidifier: update(inc.humidifier));
        found = true;
      case 'eggTurningServo':
        nextInc = inc.copyWith(eggTurning: update(inc.eggTurning));
        found = true;
      case 'brooderBulb':
        nextBro = bro.copyWith(bulb: update(bro.bulb));
        found = true;
      case 'brooderFan':
        nextBro = bro.copyWith(fan: update(bro.fan));
        found = true;
      case 'brooderHumidifier':
        nextBro = bro.copyWith(humidifier: update(bro.humidifier));
        found = true;
    }
    if (!found) return;
    _snapshot = _snapshot.copyWith(incubator: nextInc, brooder: nextBro);
  }

  void _setNotice(FarmerNotice? notice) {
    _notice = notice;
    _noticeRevision++;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
