import 'package:material_ui/material_ui.dart';

import '../widgets/glass_popup.dart';
import '../design/rally_theme.dart';

import '../services/club_api.dart';
import '../services/club_community_api.dart';
import '../services/group_client.dart';
import '../services/group_venue.dart';
import 'group_venue_field.dart';
import 'group_widgets.dart';

enum ClubEntry { club, notice, event }

class ClubEditor extends StatefulWidget {
  const ClubEditor({
    super.key,
    required this.entry,
    required this.save,
    this.club,
    this.event,
    this.notice,
    this.venueSearch = const GroupVenueSearch(),
  });
  final ClubEntry entry;
  final Future<void> Function(Map<String, Object?>) save;
  final Club? club;
  final ClubEvent? event;
  final ClubNotice? notice;
  final GroupVenueSearch venueSearch;

  @override
  State<ClubEditor> createState() => _ClubEditorState();
}

class _ClubEditorState extends State<ClubEditor> {
  final _formKey = GlobalKey<FormState>();
  final _values = <String, Object?>{};
  late final _venue = TextEditingController(
    text: widget.event?.venue ?? widget.club?.venue,
  );
  late final _region = TextEditingController(text: widget.club?.region);
  late GroupVenue? _venueInfo = widget.event != null
      ? widget.event!.venueInfo
      : widget.club?.venueInfo;

  @override
  void dispose() {
    _venue.dispose();
    _region.dispose();
    super.dispose();
  }

  Widget _venueField(String label) => GroupVenueField(
    controller: _venue,
    label: label,
    value: _venueInfo,
    search: widget.venueSearch,
    enabled: !_saving,
    onChanged: (venue) => setState(() {
      _venueInfo = venue;
      if (venue != null && widget.entry == ClubEntry.club) {
        _region.text = venue.region;
      }
    }),
  );
  late int _weekdayMask = widget.club?.weekdayMask ?? 0;
  late String _period = widget.club?.activityPeriod ?? '';
  late ClubEventType _eventType = widget.event?.type == ClubEventType.exchange
      ? ClubEventType.regular
      : widget.event?.type ?? ClubEventType.regular;
  int _repeatCount = 1;
  int _repeatEveryWeeks = 1;
  late DateTime? _startsAt = widget.event?.startsAt;
  late DateTime? _deadline = widget.event?.deadline;
  late DateTime? _endsAt = widget.event?.endsAt;
  bool _saving = false;
  bool _denied = false;
  String? _error;

  Future<void> _pickDate({bool deadline = false, bool end = false}) async {
    final value = await selectGroupDate(
      context,
      end
          ? _endsAt ?? _startsAt
          : deadline
          ? _deadline ?? _startsAt
          : _startsAt,
    );
    if (mounted && value != null) {
      setState(() {
        if (end) {
          _endsAt = value;
        } else if (deadline) {
          _deadline = value;
        } else {
          final old = _startsAt;
          _startsAt = value;
          if (_endsAt == null || (old != null && !_endsAt!.isAfter(value))) {
            _endsAt = value.add(const Duration(hours: 2));
          }
        }
      });
    }
  }

  Future<void> _submit() async {
    if (_saving || _denied || !_formKey.currentState!.validate()) return;
    if (widget.entry == ClubEntry.event) {
      final now = DateTime.now();
      final startsAt = _startsAt;
      final deadline = _deadline ?? startsAt;
      final end = _endsAt;
      final unchangedDeadline = widget.event?.deadline == deadline;
      if (startsAt == null ||
          !startsAt.isAfter(now) ||
          deadline == null ||
          (!deadline.isAfter(now) && !unchangedDeadline) ||
          deadline.isAfter(startsAt) ||
          end == null ||
          !end.isAfter(startsAt)) {
        setState(() => _error = '시작·종료 일시와 시작 시각 이전의 신청 마감을 확인해 주세요.');
        return;
      }
      _values.addAll({
        'startsAt': startsAt.toUtc().toIso8601String(),
        'endsAt': end.toUtc().toIso8601String(),
        'deadline': deadline.toUtc().toIso8601String(),
        'type': _eventType.code,
        'repeatCount': _repeatCount,
        'repeatEveryWeeks': _repeatEveryWeeks,
      });
    }
    if (widget.entry == ClubEntry.club) {
      _values.addAll({'weekdayMask': _weekdayMask, 'activityPeriod': _period});
    }
    _formKey.currentState!.save();
    if (widget.entry != ClubEntry.notice) {
      _values['venue'] = _venue.text.trim();
      _values['venueInfo'] = _venueInfo?.toJson();
      if (widget.entry == ClubEntry.club) {
        _values['region'] = _region.text.trim();
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save(_values);
      if (mounted) Navigator.of(context).pop(true);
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

  Widget _field(
    String name,
    String label, {
    String? initial,
    int maxLength = 120,
    bool optional = false,
  }) => glassFormField(
    context,
    label: label,
    builder: (inlineLabel) => TextFormField(
      initialValue: initial,
      enabled: !_saving,
      decoration: InputDecoration(labelText: inlineLabel),
      maxLength: maxLength,
      maxLines: maxLength > 120 ? 3 : 1,
      validator: (value) => !optional && (value?.trim().isEmpty ?? true)
          ? '$label 항목을 입력해 주세요.'
          : null,
      onSaved: (value) => _values[name] = value?.trim(),
    ),
  );

  Widget _number(
    String name,
    String label, {
    int? initial,
    int min = 0,
    int max = 10000000,
    bool optional = false,
  }) => glassFormField(
    context,
    label: label,
    builder: (inlineLabel) => TextFormField(
      initialValue: initial?.toString(),
      enabled: !_saving,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: inlineLabel),
      validator: (value) {
        final raw = value?.trim() ?? '';
        if (optional && raw.isEmpty) return null;
        final parsed = int.tryParse(raw);
        return parsed == null || parsed < min || parsed > max
            ? '$min~$max 사이의 값을 입력해 주세요.'
            : null;
      },
      onSaved: (value) => _values[name] = int.tryParse(value?.trim() ?? ''),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final club = widget.club;
    final title = switch (widget.entry) {
      ClubEntry.club => club == null ? '동호회 개설' : '동호회 정보 수정',
      ClubEntry.notice => widget.notice == null ? '공지 등록' : '공지 수정',
      ClubEntry.event => widget.event == null ? '모임 일정 등록' : '모임 일정 수정',
    };
    return glassPopupPage(
      context,
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            shrinkWrap: isInGlassPopup(context),
            padding: const EdgeInsets.all(20),
            children:
                [
                      if (widget.entry == ClubEntry.club) ...[
                        _field('name', '동호회 이름', initial: club?.name),
                        _venueField('주 이용 구장'),
                        glassFormField(
                          context,
                          label: '활동 지역',
                          builder: (inlineLabel) => TextFormField(
                            controller: _region,
                            enabled: !_saving,
                            maxLength: 120,
                            decoration: InputDecoration(labelText: inlineLabel),
                            validator: (text) => (text?.trim().isEmpty ?? true)
                                ? '활동 지역을 입력해 주세요.'
                                : null,
                          ),
                        ),
                        _field('schedule', '정기 모임 안내', initial: club?.schedule),
                        if (isInGlassPopup(context))
                          glassFieldLabel(context, '활동 요일')
                        else
                          const Text('활동 요일'),
                        Wrap(
                          spacing: 6,
                          children: [
                            for (final (index, weekday) in clubWeekdays.indexed)
                              FilterChip(
                                label: Text(weekday),
                                selected: (_weekdayMask & (1 << index)) != 0,
                                showCheckmark: false,
                                selectedColor: RallyDesign.lime,
                                labelStyle: TextStyle(
                                  color: (_weekdayMask & (1 << index)) != 0
                                      ? RallyDesign.ink
                                      : Theme.of(context).colorScheme.onSurface,
                                ),
                                onSelected: _saving
                                    ? null
                                    : (_) => setState(
                                        () => _weekdayMask ^= 1 << index,
                                      ),
                              ),
                          ],
                        ),
                        glassFormField(
                          context,
                          label: '활동 시간대',
                          maxWidth: 156,
                          builder: (inlineLabel) =>
                              DropdownButtonFormField<String>(
                                initialValue: _period,
                                isExpanded: true,
                                menuMaxHeight: 240,
                                decoration: InputDecoration(
                                  labelText: inlineLabel,
                                ),
                                items: [
                                  for (final value in clubPeriods.entries)
                                    DropdownMenuItem(
                                      value: value.key,
                                      child: Text(
                                        value.key.isEmpty ? '미지정' : value.value,
                                      ),
                                    ),
                                ],
                                onChanged: _saving
                                    ? null
                                    : (value) =>
                                          setState(() => _period = value!),
                              ),
                        ),
                        _number(
                          'monthlyFee',
                          '월 회비 (원, 선택)',
                          initial: club?.monthlyFee,
                          optional: true,
                        ),
                        _field(
                          'joinTerms',
                          '가입 조건 (선택)',
                          initial: club?.joinTerms,
                          maxLength: 500,
                          optional: true,
                        ),
                        _field(
                          'description',
                          '소개 (선택)',
                          initial: club?.description,
                          maxLength: 1000,
                          optional: true,
                        ),
                      ] else
                        _field(
                          'title',
                          '제목',
                          initial: widget.event?.title ?? widget.notice?.title,
                        ),
                      if (widget.entry == ClubEntry.notice)
                        _field(
                          'body',
                          '내용',
                          initial: widget.notice?.body,
                          maxLength: 1000,
                        ),
                      if (widget.entry == ClubEntry.event) ...[
                        glassFormField(
                          context,
                          label: '일정 유형',
                          maxWidth: 170,
                          builder: (label) =>
                              DropdownButtonFormField<ClubEventType>(
                                initialValue: _eventType,
                                isExpanded: true,
                                decoration: InputDecoration(labelText: label),
                                items: [
                                  for (final type in ClubEventType.values.where(
                                    (type) => type != ClubEventType.exchange,
                                  ))
                                    DropdownMenuItem(
                                      value: type,
                                      child: Text(type.label),
                                    ),
                                ],
                                onChanged: _saving
                                    ? null
                                    : (value) =>
                                          setState(() => _eventType = value!),
                              ),
                        ),
                        _venueField('장소'),
                        OutlinedButton.icon(
                          onPressed: _saving
                              ? null
                              : () => _pickDate(deadline: false),
                          icon: const Icon(Icons.event),
                          label: Text(
                            _startsAt == null
                                ? '일시 선택'
                                : groupDate(context, _startsAt!),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: _saving
                              ? null
                              : () => _pickDate(end: true),
                          icon: const Icon(Icons.event_available),
                          label: Text(
                            _endsAt == null
                                ? '종료 일시 선택'
                                : '종료 ${groupDate(context, _endsAt!)}',
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: _saving
                              ? null
                              : () => _pickDate(deadline: true),
                          icon: const Icon(Icons.schedule),
                          label: Text(
                            _deadline == null
                                ? '신청 마감 선택 (기본값은 시작 시각)'
                                : '마감 ${groupDate(context, _deadline!)}',
                          ),
                        ),
                        _number(
                          'capacity',
                          '전체 정원 (게스트 포함)',
                          initial: widget.event == null
                              ? 12
                              : widget.event!.capacity ?? 999,
                          min: 1,
                          max: 999,
                        ),
                        _number(
                          'fee',
                          '참가비 (원)',
                          initial: widget.event?.fee ?? 0,
                        ),
                        if (widget.event == null)
                          glassFormField(
                            context,
                            label: '등록 회차',
                            maxWidth: 156,
                            builder: (label) => DropdownButtonFormField<int>(
                              initialValue: _repeatCount,
                              isExpanded: true,
                              menuMaxHeight: 280,
                              decoration: InputDecoration(labelText: label),
                              items: [
                                const DropdownMenuItem(
                                  value: 1,
                                  child: Text('한 번'),
                                ),
                                for (var count = 2; count <= 12; count++)
                                  DropdownMenuItem(
                                    value: count,
                                    child: Text('총 $count회'),
                                  ),
                              ],
                              onChanged: _saving
                                  ? null
                                  : (value) =>
                                        setState(() => _repeatCount = value!),
                            ),
                          ),
                        if (_repeatCount > 1)
                          glassFormField(
                            context,
                            label: '반복 간격',
                            maxWidth: 156,
                            builder: (label) => DropdownButtonFormField<int>(
                              initialValue: _repeatEveryWeeks,
                              isExpanded: true,
                              decoration: InputDecoration(labelText: label),
                              items: [
                                for (var weeks = 1; weeks <= 4; weeks++)
                                  DropdownMenuItem(
                                    value: weeks,
                                    child: Text('$weeks주마다'),
                                  ),
                              ],
                              onChanged: _saving
                                  ? null
                                  : (value) => setState(
                                      () => _repeatEveryWeeks = value!,
                                    ),
                            ),
                          ),
                      ],
                      if (_error case final error?)
                        Text(
                          error,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _saving || _denied ? null : _submit,
                        child: Text(_saving ? '저장 중…' : '저장'),
                      ),
                    ]
                    .map(
                      (field) => Padding(
                        padding: EdgeInsets.only(
                          bottom: isInGlassPopup(context) ? 10 : 0,
                        ),
                        child: field,
                      ),
                    )
                    .toList(),
          ),
        ),
      ),
    );
  }
}
