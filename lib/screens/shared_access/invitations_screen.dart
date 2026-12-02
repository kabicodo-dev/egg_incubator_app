import 'package:flutter/material.dart';
import '../../models/farmer_notice.dart';
import '../../models/shared_incubation_access_models.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common/farmer_notice_card.dart';
import 'shared_access_contract.dart';

/// Only the signed-in recipient's invitations. Accepting is a server RPC, not
/// a local role switch; no batch details are read before acceptance.
class InvitationsScreen extends StatefulWidget {
  const InvitationsScreen({
    super.key,
    required this.api,
    required this.onOpenIncubation,
  });
  final SharedInvitationsApi api;
  final ValueChanged<int> onOpenIncubation;

  @override
  State<InvitationsScreen> createState() => _InvitationsScreenState();
}

class _InvitationsScreenState extends State<InvitationsScreen> {
  List<IncubationMember> _items = [];
  bool _loading = true;
  String? _busy;
  FarmerNotice? _notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await widget.api.listMyInvitations();
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _items = [];
        _loading = false;
        _notice = FarmerNotice(
          title: 'Invitations not loaded',
          message: sharedAccessDisplayMessage(error),
          tone: FarmerNoticeTone.error,
        );
      });
    }
  }

  Future<void> _accept(IncubationMember item) async {
    if (_busy != null) return;
    setState(() {
      _busy = item.membershipId;
      _notice = null;
    });
    try {
      final accepted = await widget.api.acceptInvitation(item.membershipId);
      if (accepted.status != MembershipStatus.active) {
        throw const SharedAccessException(SharedAccessFailure.unavailable);
      }
      await _load();
      if (!mounted) return;
      setState(
        () => _notice = const FarmerNotice(
          title: 'Invitation accepted',
          message: 'You can now open this shared incubation as a monitor.',
          tone: FarmerNoticeTone.success,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _notice = FarmerNotice(
          title: 'Invitation not accepted',
          message: sharedAccessDisplayMessage(error),
          tone: FarmerNoticeTone.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Invitations')),
    body: ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        if (_notice != null) FarmerNoticeCard(notice: _notice!),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else ...[
          if (_items.isEmpty && _notice == null)
            const Text('No invitations for this account.'),
          for (final item in _items)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.sessionId == null
                          ? 'Shared incubation'
                          : 'Batch #${item.sessionId}',
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      item.status == MembershipStatus.active
                          ? 'Monitor access accepted'
                          : 'Monitor invitation · expires ${item.expiresAt?.toLocal().toString().split(' ').first ?? 'at the server-defined expiry'}',
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (item.status == MembershipStatus.pending)
                      ElevatedButton(
                        onPressed: _busy != null ? null : () => _accept(item),
                        child: Text(
                          _busy == item.membershipId
                              ? 'Accepting…'
                              : 'Accept invitation',
                        ),
                      )
                    else if (item.status == MembershipStatus.active &&
                        item.sessionId != null)
                      OutlinedButton(
                        onPressed: () =>
                            widget.onOpenIncubation(item.sessionId!),
                        child: const Text('Open incubation'),
                      ),
                  ],
                ),
              ),
            ),
          TextButton.icon(
            onPressed: _busy == null ? _load : null,
            icon: const Icon(Icons.refresh),
            label: const Text('Refresh invitations'),
          ),
        ],
      ],
    ),
  );
}
