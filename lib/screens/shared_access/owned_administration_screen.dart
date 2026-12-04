import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/shared_workspace.dart';
import '../../navigation/main_navigation.dart';
import '../../services/shared_workspace_service.dart';
import '../../services/shared_incubation_access_service.dart';
import '../startup/auth_gate.dart';
import 'incubation_access_screen.dart';
import 'shared_access_controller.dart';

/// "Admin" is management of assigned owned incubations, never global authority.
class OwnedAdministrationScreen extends StatefulWidget {
  const OwnedAdministrationScreen({super.key, this.service});
  final SharedWorkspaceReader? service;

  @override
  State<OwnedAdministrationScreen> createState() =>
      _OwnedAdministrationScreenState();
}

class _OwnedAdministrationScreenState extends State<OwnedAdministrationScreen> {
  SharedWorkspaceReader? _service;
  SharedWorkspace? _workspace;
  bool _loading = true;
  String? _error;
  int _generation = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_service != null) return;
    final auth = AccountSessionScope.maybeOf(context);
    if (widget.service != null) {
      _service = widget.service;
    } else if (auth != null) {
      _service = SharedWorkspaceService(Supabase.instance.client, auth);
    }
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _workspace = null;
      _error = null;
    });
    try {
      final service = _service;
      if (service == null) throw StateError('Account scope unavailable');
      final workspace = await service.load();
      if (mounted && generation == _generation) {
        setState(() => _workspace = workspace);
      }
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(
          () => _error =
              'Administration could not be loaded. No access was granted. '
              'Refresh to check your current assignment.',
        );
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    if (widget.service == null) _service?.dispose();
    super.dispose();
  }

  Future<void> _manage(SharedWorkspaceSession session) async {
    final legacyId = session.id.exactLegacyInt;
    if (legacyId == null) return;
    final service = _service;
    if (service == null) return;
    try {
      final current = await service.session(session.id);
      if (!mounted) return;
      if (current.role != 'owner' || !current.canManageAccess) {
        await _load();
        return;
      }
    } catch (_) {
      if (mounted) await _load();
      return;
    }
    // The owner screen and every write RPC recheck ownership; this is navigation.
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => IncubationAccessScreen(
          controller: SharedAccessController(
            SharedIncubationAccessService(service.client),
          ),
          sessionId: legacyId,
          batchLabel: '${session.species} · Batch #${session.id.value}',
          currentUserId: _workspace?.accountId,
        ),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('My incubation administration')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'Admin sign in uses your ordinary SmartHatch account. '
          'You can manage only incubations assigned to you as owner.',
        ),
        const SizedBox(height: 16),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_error != null)
          Text(_error!)
        else if (_workspace?.canManageOwned != true)
          const Text(
            'No owned-incubation administration is assigned to this '
            'account. Choosing Admin sign in does not grant access.',
          )
        else
          for (final session in _workspace!.sessions.where(
            (s) => s.role == 'owner' && s.canManageAccess,
          ))
            Card(
              child: ListTile(
                title: Text('${session.species} · Batch #${session.id.value}'),
                subtitle: Text(
                  session.id.exactLegacyInt == null
                      ? 'This record needs an updated management view.'
                      : session.status,
                ),
                trailing: session.id.exactLegacyInt == null
                    ? null
                    : const Icon(Icons.manage_accounts_outlined),
                onTap: session.id.exactLegacyInt == null
                    ? null
                    : () => _manage(session),
              ),
            ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: _loading ? null : _load,
          child: const Text('Refresh access'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(builder: (_) => const MainNavigation()),
          ),
          child: const Text('Open farmer screens'),
        ),
      ],
    ),
  );
}
