import 'package:material_ui/material_ui.dart';

import '../widgets/glass_popup.dart';

import '../services/club_api.dart';
import '../services/club_community_api.dart';
import '../services/group_client.dart';
import '../services/group_venue.dart';
import 'group_venue_field.dart';
import '../services/recruitment_api.dart';
import 'group_widgets.dart';

class RecruitmentForm extends StatefulWidget {
  const RecruitmentForm({
    super.key,
    required this.api,
    this.club,
    this.event,
    this.post,
    this.textOnly = false,
    this.initialDay,
  });
  final RecruitmentApi api;
  final Club? club;
  final ClubEvent? event;
  final Recruitment? post;
  final bool textOnly;
  final DateTime? initialDay;

  @override
  State<RecruitmentForm> createState() => _RecruitmentFormState();
}

class _RecruitmentFormState extends State<RecruitmentForm> {
  final _key = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.post?.title);
  late final _location = TextEditingController(
    text: widget.post?.location ?? widget.event?.venue ?? widget.club?.venue,
  );
  late GroupVenue? _venueInfo = widget.post != null
      ? widget.post!.venueInfo
      : widget.event != null
      ? widget.event!.venueInfo
      : widget.club?.venueInfo;
  late final _capacity = TextEditingController(
    text: '${widget.post?.capacity ?? 1}',
  );
  late final _fee = TextEditingController(
    text: '${widget.post?.fee ?? widget.event?.fee ?? 0}',
  );
  late final _minimum = TextEditingController(
    text: widget.post?.minimum?.toString(),
  );
  late final _description = TextEditingController(
    text: widget.post?.description,
  );
  late RecruitmentType _type =
      widget.post?.type ??
      (widget.event != null
          ? RecruitmentType.guest
          : widget.club != null
          ? RecruitmentType.member
          : RecruitmentType.partner);
  late DateTime? _startsAt =
      widget.post?.startsAt ?? widget.event?.startsAt ?? _initialStart();
  late DateTime? _deadline = widget.post?.deadline ?? widget.event?.deadline;
  late String _format = widget.post?.format ?? '',
      _courtStatus = widget.post?.courtStatus ?? '';
  DateTime? _initialStart() {
    final day = widget.initialDay;
    if (day == null) return null;
    final start = DateTime(day.year, day.month, day.day, 19);
    final now = DateTime.now();
    if (start.isAfter(now)) return start;
    if (DateUtils.isSameDay(day, now)) return now.add(const Duration(hours: 1));
    return null;
  }

  bool _saving = false;
  bool _denied = false;
  String? _error;

  bool get _guest => _type == RecruitmentType.guest;
  bool get _member => _type == RecruitmentType.member;

  @override
  void dispose() {
    for (final controller in [
      _title,
      _location,
      _capacity,
      _fee,
      _minimum,
      _description,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate({required bool deadline}) async {
    final value = await selectGroupDate(
      context,
      deadline ? _deadline ?? _startsAt : _startsAt,
    );
    if (mounted && value != null) {
      setState(() {
        if (deadline) {
          _deadline = value;
        } else {
          _startsAt = value;
        }
      });
    }
  }

  Future<void> _submit() async {
    if (_saving || _denied || !_key.currentState!.validate()) return;
    final startsAt = _member && !widget.textOnly ? _deadline : _startsAt;
    final deadline = _deadline ?? startsAt;
    if (startsAt == null ||
        deadline == null ||
        (!widget.textOnly &&
            (!deadline.isAfter(DateTime.now()) ||
                deadline.isAfter(startsAt)))) {
      setState(() => _error = '미래의 일정과 시작 시각 이전의 신청 마감을 선택해 주세요.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await widget.api.create(
        title: _title.text.trim(),
        type: _type,
        startsAt: startsAt,
        location: _location.text.trim(),
        venueInfo: _venueInfo,
        capacity: int.parse(_capacity.text.trim()),
        description: _description.text.trim(),
        clubId: widget.club?.id ?? widget.post?.clubId,
        eventId: widget.event?.id ?? widget.post?.eventId,
        deadline: deadline,
        fee: int.tryParse(_fee.text.trim()) ?? 0,
        format: _format,
        courtStatus: _courtStatus,
        minimum: int.tryParse(_minimum.text.trim()),
        id: widget.post?.id,
      );
      if (mounted) Navigator.of(context).pop(saved);
    } on GroupRequestException catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _denied = error.isAuthorizationFailure;
          _error = error.message;
        });
      }
    }
  }

  Widget _number(
    TextEditingController controller,
    String label, {
    int min = 0,
    int max = 10000000,
    bool optional = false,
  }) => TextFormField(
    controller: controller,
    enabled: !_saving,
    keyboardType: TextInputType.number,
    decoration: InputDecoration(labelText: label),
    validator: (value) {
      final raw = value?.trim() ?? '';
      if (optional && raw.isEmpty) return null;
      final number = int.tryParse(raw);
      return number == null || number < min || number > max
          ? '$min~$max 범위로 입력해 주세요.'
          : null;
    },
  );

  Widget _option(
    String label,
    String selected,
    Map<String, String> options,
    ValueChanged<String> onChanged,
  ) => DropdownButtonFormField<String>(
    initialValue: selected,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final item in options.entries)
        DropdownMenuItem(value: item.key, child: Text(item.value)),
    ],
    onChanged: _saving ? null : (value) => setState(() => onChanged(value!)),
  );

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final restrictType = post != null || widget.event != null;
    final types = restrictType
        ? [_type]
        : widget.club == null
        ? [RecruitmentType.partner, RecruitmentType.pickup]
        : [RecruitmentType.member, RecruitmentType.pickup];
    return glassPopupPage(
      context,
      appBar: AppBar(title: Text(post == null ? '모집 글 작성' : '모집 글 수정')),
      body: SafeArea(
        child: Center(
          heightFactor: isInGlassPopup(context) ? 1 : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Form(
              key: _key,
              child: ListView(
                shrinkWrap: isInGlassPopup(context),
                padding: const EdgeInsets.all(20),
                children: [
                  TextFormField(
                    controller: _title,
                    enabled: !_saving,
                    maxLength: 120,
                    decoration: const InputDecoration(labelText: '제목'),
                    validator: (value) =>
                        (value?.trim().isEmpty ?? true) ? '제목을 입력해 주세요.' : null,
                  ),
                  if (widget.textOnly)
                    const Text('신청 내역이 있는 모집은 제목과 설명을 수정할 수 있습니다.')
                  else ...[
                    DropdownButtonFormField<RecruitmentType>(
                      initialValue: _type,
                      decoration: const InputDecoration(labelText: '모집 유형'),
                      items: [
                        for (final type in types)
                          DropdownMenuItem(
                            value: type,
                            child: Text(type.label),
                          ),
                      ],
                      onChanged: _saving || restrictType
                          ? null
                          : (type) => setState(() => _type = type!),
                    ),
                    const SizedBox(height: 8),
                    if (_guest)
                      Text(
                        '${widget.event?.title ?? '연결된 동호회 일정'} · ${groupDate(context, _startsAt!)}',
                      )
                    else if (!_member)
                      OutlinedButton.icon(
                        onPressed: _saving
                            ? null
                            : () => _pickDate(deadline: false),
                        icon: const Icon(Icons.event),
                        label: Text(
                          _startsAt == null
                              ? '활동 일시 선택'
                              : groupDate(context, _startsAt!),
                        ),
                      ),
                    OutlinedButton.icon(
                      onPressed: _saving
                          ? null
                          : () => _pickDate(deadline: true),
                      icon: const Icon(Icons.schedule),
                      label: Text(
                        _deadline == null
                            ? (_member
                                  ? '가입 신청 마감 선택'
                                  : '신청 마감 선택 (기본값은 시작 시각)')
                            : '마감 ${groupDate(context, _deadline!)}',
                      ),
                    ),
                    GroupVenueField(
                      controller: _location,
                      label: '장소',
                      value: _venueInfo,
                      search: GroupVenueSearch(
                        client: widget.api.transport.client,
                        baseUrl: widget.api.transport.baseUrl,
                      ),
                      enabled: !_saving && !_guest,
                      onChanged: (venue) => setState(() => _venueInfo = venue),
                    ),
                    _number(_capacity, '모집 인원', min: 1, max: 999),
                    if (_guest)
                      Text('일정 참가비 ${groupFee(int.tryParse(_fee.text) ?? 0)}')
                    else if (!_member)
                      _number(_fee, '참가비 (원)'),
                    if (_type == RecruitmentType.partner)
                      _option(
                        '경기 방식',
                        _format,
                        recruitmentFormats,
                        (value) => _format = value,
                      ),
                    if (_type == RecruitmentType.pickup) ...[
                      _option(
                        '코트 확보',
                        _courtStatus,
                        recruitmentCourts,
                        (value) => _courtStatus = value,
                      ),
                      _number(
                        _minimum,
                        '최소 참가 인원 (선택)',
                        min: 1,
                        max: 999,
                        optional: true,
                      ),
                    ],
                  ],
                  TextFormField(
                    controller: _description,
                    enabled: !_saving,
                    maxLength: 1000,
                    minLines: 3,
                    maxLines: 6,
                    decoration: InputDecoration(
                      labelText: switch (_type) {
                        RecruitmentType.member => '가입 조건 및 안내 (선택)',
                        RecruitmentType.guest => '참가 조건 및 준비물 (선택)',
                        RecruitmentType.partner => '모집 목적 및 희망 파트너 조건 (선택)',
                        RecruitmentType.pickup => '참가 조건 및 준비물 (선택)',
                      },
                    ),
                  ),
                  if (_error case final error?)
                    Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: _saving || _denied ? null : _submit,
                    child: Text(_saving ? '저장 중…' : '저장'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
