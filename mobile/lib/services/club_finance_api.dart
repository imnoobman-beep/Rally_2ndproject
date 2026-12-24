import 'group_client.dart';

class ClubCharge {
  ClubCharge.fromJson(Object? value) : this._(GroupClient.object(value));
  ClubCharge._(Map<String, dynamic> data)
    : id = data['id'] as int,
      batchId = data['batchId'] as int,
      amount = data['amount'] as int,
      title = data['title'] as String,
      period = data['period'] as String?,
      member = data['member'] as String,
      eventId = data['eventId'] as int?,
      mine = data['mine'] as bool?,
      dueOn = DateTime.parse(data['dueOn'] as String),
      paidAt = DateTime.tryParse(data['paidAt'] as String? ?? '')?.toLocal();

  final int id, batchId, amount;
  final int? eventId;
  final bool? mine;
  final String title, member;
  final String? period;
  final DateTime dueOn;
  final DateTime? paidAt;
}

class ClubLedgerEntry {
  ClubLedgerEntry.fromJson(Object? value) : this._(GroupClient.object(value));
  ClubLedgerEntry._(Map<String, dynamic> data)
    : income = data['direction'] == 'INCOME',
      title = data['title'] as String,
      amount = data['amount'] as int,
      bookedOn = DateTime.parse(data['bookedOn'] as String);

  final bool income;
  final String title;
  final int amount;
  final DateTime bookedOn;
}

class ClubFinance {
  ClubFinance.fromJson(Object? value) : this._(GroupClient.object(value));
  ClubFinance._(Map<String, dynamic> data)
    : manager = data['manager'] == true,
      month = data['month'] as String,
      balance = data['balance'] as int?,
      monthlyIncome = data['monthlyIncome'] as int?,
      monthlyExpense = data['monthlyExpense'] as int?,
      defaultMonthlyFee = data['defaultMonthlyFee'] as int?,
      charges = GroupClient.listOf(data['charges'], ClubCharge.fromJson),
      entries = GroupClient.listOf(data['entries'], ClubLedgerEntry.fromJson);

  final bool manager;
  final String month;
  final int? balance, monthlyIncome, monthlyExpense, defaultMonthlyFee;
  final List<ClubCharge> charges;
  final List<ClubLedgerEntry> entries;

  // Managers receive every charge; only the server can identify their own.
  Iterable<ClubCharge> get personalCharges =>
      manager ? charges.where((charge) => charge.mine == true) : charges;

  bool get personalChargesAvailable =>
      !manager || charges.every((charge) => charge.mine != null);
}

class ClubFinanceApi {
  const ClubFinanceApi(this.transport, this.clubId);
  final GroupClient transport;
  final int clubId;

  List<String> get _path => ['clubs', '$clubId', 'finance'];

  Future<ClubFinance> view({String? month}) => transport.request(
    'GET',
    _path,
    ClubFinance.fromJson,
    query: {'month': ?month},
  );

  Future<void> issue(Map<String, Object?> values) =>
      transport.request('POST', [..._path, 'charges'], (_) {}, body: values);

  Future<void> markPaid(int id, bool paid) => transport.request(
    'PUT',
    [..._path, 'charges', '$id'],
    (_) {},
    body: {'paid': paid},
  );

  Future<void> record(Map<String, Object?> values) =>
      transport.request('POST', [..._path, 'entries'], (_) {}, body: values);
}
