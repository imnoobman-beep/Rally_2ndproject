class ProximitySession<T extends Object> {
  final T participantId;
  final DateTime startedAt;
  final DateTime endedAt;

  const ProximitySession({
    required this.participantId,
    required this.startedAt,
    required this.endedAt,
  });

  Duration get duration {
    return endedAt.difference(startedAt);
  }
}
