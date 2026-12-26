import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../widgets/glass_popup.dart';

import '../services/club_finance_api.dart';
import '../services/group_client.dart';
import 'group_widgets.dart';

DateTime _koreaToday() {
  final now = DateTime.now().toUtc().add(const Duration(hours: 9));
  return DateTime(now.year, now.month, now.day);
}

String _monthKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}';
String _dateKey(DateTime date) =>
    '${_monthKey(date)}-${date.day.toString().padLeft(2, '0')}';

class ClubFinanceScreen extends StatefulWidget {
  const ClubFinanceScreen({
    super.key,
    required this.transport,
    required this.clubId,
    this.eventId,
    this.personal = false,
  });
  final GroupClient transport;
  final int clubId;
  final int? eventId;
  final bool personal;

  @override
  State<ClubFinanceScreen> createState() => _ClubFinanceScreenState();
}

class _ClubFinanceScreenState extends State<ClubFinanceScreen> {
  late final _api = ClubFinanceApi(widget.transport, widget.clubId);
  DateTime _month = DateUtils.dateOnly(_koreaToday());
  late Future<ClubFinance> _finance = _api.view(month: _monthKey(_month));
  _FinanceSection _section = _FinanceSection.monthly;
  bool _saving = false;
  _ChargeFilter _filter = _ChargeFilter.all;

  void _reload() {
    final request = _api.view(month: _monthKey(_month))..ignore();
    setState(() {
      _finance = request;
    });
  }

  Future<void> _openForm(_FinanceEntry type, {int? fee}) async {
    await Navigator.of(context).push<bool>(
      glassPopupRoute(
        context,
        builder: (_) => _FinanceEditor(
          api: _api,
          type: type,
          month: _month,
          defaultFee: fee,
          eventId: widget.eventId,
        ),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _markPaid(ClubCharge charge) async {
    final paid = charge.paidAt == null;
    final confirm = await confirmGroupAction(
      context,
      paid ? '납부 완료로 기록할까요?' : '납부 기록을 취소할까요?',
      paid ? '납부 확인' : '납부 취소',
      detail: '${charge.member} · ${groupFee(charge.amount)}',
    );
    if (!mounted || !confirm || _saving) return;
    setState(() => _saving = true);
    try {
      await _api.markPaid(charge.id, paid);
      if (mounted) _reload();
    } on GroupRequestException catch (error) {
      if (mounted) {
        if (error.needsRefresh) _reload();
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _shiftMonth(int by) {
    _month = DateTime(_month.year, _month.month + by);
    _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.eventId != null
            ? '일정 비용 분담'
            : widget.personal
            ? '나의 회비·정산'
            : '회비·정산',
      ),
    ),
    body: SafeArea(
      child: GroupLoad(
        future: _finance,
        retry: _reload,
        builder: (data) {
          final manager = data.manager && !widget.personal;
          final eventId = widget.eventId;
          final section = eventId != null ? _FinanceSection.event : _section;
          final source = manager ? data.charges : data.personalCharges;
          final scoped = eventId != null
              ? source.where((charge) => charge.eventId == eventId).toList()
              : !manager
              ? source.toList()
              : source
                    .where(
                      (charge) => section == _FinanceSection.monthly
                          ? charge.eventId == null &&
                                (charge.period == null ||
                                    charge.period == data.month)
                          : charge.eventId != null,
                    )
                    .toList();
          final charges = scoped
              .where((charge) => _filter.matches(charge))
              .toList();
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (!manager && !data.personalChargesAvailable)
                const Text('개인 납부 내역은 서버 업데이트 후 확인할 수 있습니다.')
              else ...[
                if (manager && eventId == null) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final item in _FinanceSection.values)
                        ChoiceChip(
                          label: Text(item.label),
                          selected: section == item,
                          onSelected: (_) => setState(() => _section = item),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                if (manager && section == _FinanceSection.ledger) ...[
                  _ledgerSummary(data),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: () => _openForm(_FinanceEntry.ledger),
                      icon: const Icon(Icons.add),
                      label: const Text('거래 기록'),
                    ),
                  ),
                  if (data.entries.isEmpty)
                    const GroupEmpty('이 달의 기타 수입·지출 기록이 없습니다.'),
                  for (final entry in data.entries)
                    ListTile(
                      title: Text(entry.title),
                      subtitle: Text(
                        '${entry.income ? '기타 수입' : '지출'} · ${_dateKey(entry.bookedOn)}',
                      ),
                      trailing: Text(
                        '${entry.income ? '+' : '-'}${groupFee(entry.amount)}',
                      ),
                    ),
                ] else ...[
                  if (manager && section == _FinanceSection.monthly) ...[
                    _monthSelector(data.month, '회비 조회 및 청구 기준 월'),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton.icon(
                        onPressed: () => _openForm(
                          _FinanceEntry.monthly,
                          fee: data.defaultMonthlyFee,
                        ),
                        icon: const Icon(Icons.add),
                        label: const Text('월 회비 청구'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '선택 월 회비 청구 내역',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                  if (manager && section == _FinanceSection.event) ...[
                    if (eventId != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          onPressed: () => _openForm(_FinanceEntry.event),
                          icon: const Icon(Icons.receipt_long_outlined),
                          label: const Text('이 일정 비용 분담'),
                        ),
                      )
                    else
                      const Text('신규 비용 분담은 해당 일정의 비용 분담 메뉴에서 등록합니다.'),
                    Text(
                      eventId == null ? '전체 일정 비용 분담 내역' : '이 일정 청구 내역',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                  if (manager &&
                      section == _FinanceSection.monthly &&
                      scoped.any((charge) => charge.period == null))
                    const Text('이전 서버의 월 정보 없는 청구도 표시됩니다.'),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '청구 ${groupWon(scoped.fold<int>(0, (sum, charge) => sum + charge.amount))}',
                          ),
                          Text(
                            '납부 ${groupWon(scoped.where((charge) => charge.paidAt != null).fold<int>(0, (sum, charge) => sum + charge.amount))}',
                          ),
                          Text(
                            '미납 ${groupWon(scoped.where((charge) => charge.paidAt == null).fold<int>(0, (sum, charge) => sum + charge.amount))}',
                          ),
                        ],
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final filter in _ChargeFilter.values)
                        ChoiceChip(
                          label: Text(filter.label),
                          selected: _filter == filter,
                          onSelected: (_) => setState(() => _filter = filter),
                        ),
                    ],
                  ),
                  if (charges.isEmpty) const GroupEmpty('표시할 청구 내역이 없습니다.'),
                  if (manager)
                    ..._batches(charges)
                  else
                    for (final charge in charges)
                      _charge(charge, manager: false),
                ],
              ],
            ],
          );
        },
      ),
    ),
  );

  Widget _monthSelector(String month, String label) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label),
      Row(
        children: [
          IconButton(
            onPressed: () => _shiftMonth(-1),
            tooltip: '이전 월',
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Text(
              month,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          IconButton(
            onPressed: () => _shiftMonth(1),
            tooltip: '다음 월',
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    ],
  );

  Widget _ledgerSummary(ClubFinance data) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('동호회 잔액'),
          Text(
            groupWon(data.balance!),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          _monthSelector(data.month, '수입·지출 조회 월'),
          Text(
            '수입 ${groupWon(data.monthlyIncome!)} · 지출 ${groupWon(data.monthlyExpense!)}',
          ),
          Text(
            '회비·모임 납부 수입 ${groupWon(data.monthlyIncome! - data.entries.where((entry) => entry.income).fold<int>(0, (sum, entry) => sum + entry.amount))}',
          ),
        ],
      ),
    ),
  );

  List<Widget> _batches(List<ClubCharge> charges) {
    final batches = <int, List<ClubCharge>>{};
    for (final charge in charges) {
      (batches[charge.batchId] ??= []).add(charge);
    }
    return [
      for (final batch in batches.values)
        Card(
          child: ExpansionTile(
            title: Text(batch.first.title),
            subtitle: Text(
              '납부 ${batch.where((charge) => charge.paidAt != null).length}/표시 ${batch.length}건 · ${groupWon(batch.fold<int>(0, (sum, charge) => sum + charge.amount))} · 기한 ${_dateKey(batch.first.dueOn)}',
            ),
            children: [
              for (final charge in batch) _charge(charge, manager: true),
            ],
          ),
        ),
    ];
  }

  Widget _charge(ClubCharge charge, {required bool manager}) {
    final paid = charge.paidAt;
    final state = paid != null
        ? '납부 완료 · ${_dateKey(paid.toUtc().add(const Duration(hours: 9)))}'
        : DateUtils.dateOnly(charge.dueOn).isBefore(_koreaToday())
        ? '납부기한 경과'
        : '미납';
    return ListTile(
      title: Text(manager ? charge.member : charge.title),
      subtitle: Text(
        '${groupFee(charge.amount)} · $state${manager ? '' : ' · 기한 ${_dateKey(charge.dueOn)}'}',
      ),
      trailing: manager
          ? TextButton(
              onPressed: _saving ? null : () => _markPaid(charge),
              child: Text(paid == null ? '납부 확인' : '납부 취소'),
            )
          : null,
    );
  }
}

enum _ChargeFilter {
  all('전체'),
  unpaid('미납'),
  overdue('기한 경과'),
  paid('납부 완료');

  const _ChargeFilter(this.label);
  final String label;
  bool matches(ClubCharge charge) => switch (this) {
    all => true,
    unpaid => charge.paidAt == null,
    overdue =>
      charge.paidAt == null &&
          DateUtils.dateOnly(charge.dueOn).isBefore(_koreaToday()),
    paid => charge.paidAt != null,
  };
}

enum _FinanceSection {
  monthly('회비·납부'),
  event('모임 비용'),
  ledger('수입·지출 장부');

  const _FinanceSection(this.label);
  final String label;
}

enum _FinanceEntry { monthly, event, ledger }

class _FinanceEditor extends StatefulWidget {
  const _FinanceEditor({
    required this.api,
    required this.type,
    required this.month,
    this.defaultFee,
    this.eventId,
  });
  final ClubFinanceApi api;
  final _FinanceEntry type;
  final DateTime month;
  final int? defaultFee, eventId;

  @override
  State<_FinanceEditor> createState() => _FinanceEditorState();
}

class _FinanceEditorState extends State<_FinanceEditor> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  late final _amount = TextEditingController(
    text: widget.defaultFee?.toString(),
  );
  late final _key = List.generate(
    16,
    (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  late DateTime _date = _koreaToday();
  bool _expense = true;
  bool _saving = false;
  bool _denied = false;
  String? _error;

  bool get _ledger => widget.type == _FinanceEntry.ledger;
  bool get _event => widget.type == _FinanceEntry.event;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = _koreaToday();
    final date = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: _ledger ? DateTime(2000) : today,
      lastDate: _ledger ? today : DateTime(today.year + 2, 12, 31),
    );
    if (mounted && date != null) setState(() => _date = date);
  }

  Future<void> _save() async {
    if (_saving || _denied || !_form.currentState!.validate()) return;
    final amount = int.parse(_amount.text.trim());
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_ledger) {
        await widget.api.record({
          'direction': _expense ? 'EXPENSE' : 'INCOME',
          'title': _title.text.trim(),
          'amount': amount,
          'bookedOn': _dateKey(_date),
          'requestKey': _key,
        });
      } else {
        await widget.api.issue({
          if (_event)
            'eventId': widget.eventId
          else
            'month': _monthKey(widget.month),
          'amount': amount,
          'dueOn': _dateKey(_date),
        });
      }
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(switch (widget.type) {
        _FinanceEntry.monthly => '${_monthKey(widget.month)} 월 회비',
        _FinanceEntry.event => '모임 비용 분담',
        _FinanceEntry.ledger => '수입·지출 기록',
      }),
    ),
    body: SafeArea(
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (_ledger) ...[
              DropdownButtonFormField<bool>(
                initialValue: _expense,
                decoration: const InputDecoration(labelText: '거래 구분'),
                items: const [
                  DropdownMenuItem(value: true, child: Text('지출')),
                  DropdownMenuItem(value: false, child: Text('기타 수입')),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _expense = value!),
              ),
              TextFormField(
                controller: _title,
                enabled: !_saving,
                maxLength: 120,
                decoration: const InputDecoration(labelText: '적요'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? '거래 내용을 입력해 주세요.'
                    : null,
              ),
            ] else
              Text(
                _event
                    ? '확정 참가자에게 총비용을 균등 분담합니다.'
                    : '현재 운영자와 회원에게 1인당 같은 금액을 청구합니다.',
              ),
            TextFormField(
              controller: _amount,
              enabled: !_saving,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: _ledger
                    ? '금액 (원)'
                    : _event
                    ? '총비용 (원)'
                    : '1인 회비 (원)',
              ),
              validator: (value) {
                final amount = int.tryParse(value?.trim() ?? '');
                return amount == null || amount < 1 || amount > 100000000
                    ? '1원부터 1억원까지 입력해 주세요.'
                    : null;
              },
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _saving ? null : _pickDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text('${_ledger ? '거래일' : '납부기한'} ${_dateKey(_date)}'),
            ),
            if (_error case final error?)
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton(
              onPressed: _saving || _denied ? null : _save,
              child: const Text('저장'),
            ),
          ],
        ),
      ),
    ),
  );
}
