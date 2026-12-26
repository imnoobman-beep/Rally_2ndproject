import 'package:material_ui/material_ui.dart';

import '../services/activity_link_api.dart';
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
  Set<String> _nearby = const {};

  @override
  void initState() {
    super.initState();
    if (widget.manager) _loadNearby();
  }

  /// 참고 정보이므로 읽지 못해도 출석부는 그대로 사용합니다.
  Future<void> _loadNearby() async {
    try {
      final nearby = await ActivityLinkApi(widget.api.transport)
          .nearbyParticipants(widget.eventId);
      if (mounted) setState(() => _nearby = nearby);
    } on GroupRequestException {
      // 근접 기록 없이 출석을 관리합니다.
    }
  }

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
            if (_manager && _nearby.isNotEmpty)
              Text(
                '근접 기록은 내 휴대전화의 블루투스 기록입니다. 출석은 직접 확인해 기록해 주세요.'
                '${switch (roster.where((person) => person.status == ClubCheckInStatus.unmarked && _nearby.contains(person.key)).length) {
                  0 => '',
                  final count => '\n근접 기록이 있는 미기록 참가자 $count명',
                }}',
              ),
            const SizedBox(height: 10),
            if (roster.isEmpty) const GroupEmpty('확정 참가자가 없습니다.'),
            for (final person in roster)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _manager && _nearby.contains(person.key)
                    ? const Icon(Icons.bluetooth_connected)
                    : const Icon(Icons.person_outline),
                title: Text(person.name),
                subtitle: Text(
                  '${person.status.label}${_manager && _nearby.contains(person.key) ? ' · 근접 기록 있음' : ''}',
                ),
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
