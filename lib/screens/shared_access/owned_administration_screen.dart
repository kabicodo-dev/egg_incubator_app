import 'package:flutter/material.dart';

import '../../models/shared_workspace.dart';
import '../../navigation/main_navigation.dart';
import '../../services/shared_workspace_service.dart';
import '../../services/shared_workspace_binding.dart';
import '../../services/supabase_service.dart';
import '../admin/incubation_parameters_screen.dart';
import 'shared_session_screen.dart';

/// "Admin" is management of assigned owned incubations, never global authority.
class OwnedAdministrationScreen extends StatefulWidget {
  const OwnedAdministrationScreen({
    super.key,
    this.service,
    this.settingsService,
  });
  final SharedWorkspaceReader? service;

  /// Server-checked catalog admin gate. Injected by tests; production resolves
  /// the signed-in SupabaseService lazily.
  final SupabaseService? settingsService;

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
  bool _catalogAdmin = false;
  bool _catalogChecked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_service != null) return;
    if (widget.service != null) {
      _service = widget.service;
    } else {
      _service = sharedWorkspaceReaderFor(context);
    }
    _load();
    _checkCatalogAdmin();
  }

  /// The catalog entry is rendered only for an explicit server `true`.
  /// Any failure leaves it hidden; this is not a local flag or cached grant.
  Future<void> _checkCatalogAdmin() async {
    try {
      final allowed = await (widget.settingsService ?? SupabaseService())
          .isIncubationAdmin(scope: 'catalog');
      if (!mounted) return;
      setState(() {
        _catalogAdmin = allowed;
        _catalogChecked = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _catalogAdmin = false;
        _catalogChecked = true;
      });
    }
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('My incubation administration')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'Administration uses your ordinary SmartHatch account. '
          'You can manage only incubations assigned to you as owner.',
        ),
        const SizedBox(height: 16),
        if (_catalogChecked && _catalogAdmin) ...[
          Card(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFFF0E5DB)),
            ),
            child: ListTile(
              key: const Key('owned-admin-incubation-parameters'),
              leading: const Icon(Icons.tune, color: Color(0xFFC24E00)),
              title: const Text('Incubation parameters'),
              subtitle: const Text(
                'Species presets for new batches · server-confirmed admin',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => IncubationParametersScreen(
                    service: widget.settingsService,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_error != null)
          Text(_error!)
        else if (_workspace?.canManageOwned != true)
          const Text(
            'No owned-incubation administration is assigned to this '
            'account. Signing in does not grant access.',
          )
        else
          for (final session in _workspace!.sessions.where(
            (s) => s.role == 'owner' && s.canManageAccess,
          ))
            Card(
              child: ListTile(
                title: Text('${session.species} · Batch #${session.id.value}'),
                subtitle: Text(session.status),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final service = _service;
                  if (service == null) return;
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          SharedSessionScreen(id: session.id, reader: service),
                    ),
                  );
                  if (mounted) await _load();
                },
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
