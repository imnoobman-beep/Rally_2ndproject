import 'package:material_ui/material_ui.dart';

import '../services/club_community_api.dart';
import '../services/group_client.dart';
import 'group_widgets.dart';

class ClubCheckInScreen extends StatefulWidget {
  const ClubCheckInScreen({
    super.key,
    required this.api,
    required this.eventId,
    required this.title,
    required this.manager,
  });
  final ClubCommunityApi api;
  final int eventId;
  final String title;
  final bool manager;

  @override
  State<ClubCheckInScreen> createState() => _ClubCheckInScreenState();
}

class _ClubCheckInScreenState extends State<ClubCheckInScreen> {
  late bool _manager = widget.manager;
  late Future<List<ClubCheckIn>> _roster = _fetch();
  bool _saving = false;

  Future<List<ClubCheckIn>> _fetch() async {
    if (widget.manager) {
      _manager = (await widget.api.view()).canManage;
    }
    return widget.api.checkIns(widget.eventId);
  }

  void _reload() {
    final roster = _fetch()..ignore();
    setState(() {
      _roster = roster;
    });
  }

  Future<void> _mark(ClubCheckIn participant, ClubCheckInStatus status) async {
    setState(() => _saving = true);
    try {
      final roster = await widget.api.recordCheckIn(
        widget.eventId,
        participant.key,
        status,
      );
      if (mounted) {
        setState(() {
          _roster = Future.value(roster);
        });
      }
    } on GroupRequestException catch (error) {
      if (mounted) {
        if (error.isAuthorizationFailure) {
          _manager = false;
          _reload();
        }
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('출석')),
    body: SafeArea(
      child: GroupLoad(
        future: _roster,
        retry: _reload,
        builder: (roster) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              widget.title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            if (_manager)
              Text(
                '출석 ${roster.where((person) => person.status == ClubCheckInStatus.present).length}명 / 확정 ${roster.length}명',
              ),
            const SizedBox(height: 10),
            if (roster.isEmpty) const GroupEmpty('확정 참가자가 없습니다.'),
            for (final person in roster)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(person.name),
                subtitle: Text(person.status.label),
                trailing: _manager
                    ? DropdownButton<ClubCheckInStatus>(
                        value: person.status,
                        onChanged: _saving
                            ? null
                            : (value) {
                                if (value != null && value != person.status) {
                                  _mark(person, value);
                                }
                              },
                        items: [
                          for (final status in ClubCheckInStatus.values)
                            DropdownMenuItem(
                              value: status,
                              child: Text(status.label),
                            ),
                        ],
                      )
                    : null,
              ),
          ],
        ),
      ),
    ),
  );
}
