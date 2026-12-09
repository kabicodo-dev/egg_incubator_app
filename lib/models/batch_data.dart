import 'shared_workspace.dart';

class BatchData {
  /// Legacy int or exact SharedSessionId. Shared identities never round-trip
  /// through a numeric compatibility representation.
  final Object id;
  final String batchNumber;
  final String species;
  final String startDate;
  final String endDate;
  final int eggsTotal;
  final int eggsHatched;
  final bool hasRecordedHatchCount;
  final String temperature;
  final String status;
  final bool isSuccess;
  final String? appStartDate;

  const BatchData({
    required this.id,
    required this.batchNumber,
    required this.species,
    required this.startDate,
    required this.endDate,
    required this.eggsTotal,
    required this.eggsHatched,
    this.hasRecordedHatchCount = true,
    required this.temperature,
    required this.status,
    required this.isSuccess,
    this.appStartDate,
  });

  /// Same batch with a different visible label - the stored identity [id] is
  /// never changed, renumbered or written back.
  BatchData withBatchNumber(String batchNumber) => BatchData(
    id: id,
    batchNumber: batchNumber,
    species: species,
    startDate: startDate,
    endDate: endDate,
    eggsTotal: eggsTotal,
    eggsHatched: eggsHatched,
    hasRecordedHatchCount: hasRecordedHatchCount,
    temperature: temperature,
    status: status,
    isSuccess: isSuccess,
    appStartDate: appStartDate,
  );

  /// Re-labels the batches a screen renders with a per-workspace ordinal so the
  /// farmer's first batch reads "Batch #1" instead of its database id.
  ///
  /// Rule: oldest start date first, ties broken by id ascending, numbered from
  /// 1. The returned list keeps [batches]' original order, so the caller's
  /// search/filter/sort view is not rearranged. Only the app's own database
  /// batches (numeric ids) are renumbered: a shared session keeps its exact
  /// shared identity label, because its own details screen renders that id and
  /// the two must stay consistent. Nothing is stored: this is a presentation
  /// alias derived from the list on screen, and the database id is untouched.
  static List<BatchData> numberedForDisplay(List<BatchData> batches) {
    final ordered = batches.where((b) => b.id is int).toList()
      ..sort(_oldestFirst);
    if (ordered.isEmpty) return batches;
    final numbers = <int, int>{
      for (var i = 0; i < ordered.length; i++) ordered[i].id as int: i + 1,
    };
    return [
      for (final batch in batches)
        batch.id is int
            ? batch.withBatchNumber('Batch #${numbers[batch.id as int]}')
            : batch,
    ];
  }

  /// Oldest start date first; a missing/unparseable start date sorts after a
  /// known one; equal start dates fall back to the id ascending.
  static int _oldestFirst(BatchData a, BatchData b) {
    final aStart = DateTime.tryParse(a.startDate);
    final bStart = DateTime.tryParse(b.startDate);
    final int byStart;
    if (aStart != null && bStart != null) {
      byStart = aStart.compareTo(bStart);
    } else if (aStart != null) {
      byStart = -1;
    } else if (bStart != null) {
      byStart = 1;
    } else {
      byStart = a.startDate.compareTo(b.startDate);
    }
    if (byStart != 0) return byStart;
    return (a.id as int).compareTo(b.id as int);
  }

  factory BatchData.fromShared(SharedWorkspaceSession session) => BatchData(
    id: session.id,
    batchNumber: 'Batch #${session.id.value}',
    species: session.species,
    startDate: session.storedStart ?? '',
    endDate: session.endDate ?? '',
    eggsTotal: session.quantity,
    eggsHatched: session.hatched ?? 0,
    hasRecordedHatchCount: session.hatched != null,
    temperature: 'Unavailable',
    status: session.status,
    isSuccess: session.status == 'Completed' && (session.hatched ?? 0) > 0,
    // Do not present a timezone-less legacy date as a confirmed original Start.
  );

  factory BatchData.fromSession(Map<String, dynamic> session) {
    final id = session['id'] as int;
    final species = session['egg_type'] as String? ?? '';
    final startDate = session['start_date'] as String? ?? '';
    final endDate = session['end_date'] as String? ?? '';
    final rawQuantity = session['egg_quantity'];
    final eggQty = rawQuantity is int ? rawQuantity : 0;
    final rawHatched = session['eggs_hatched'];
    final hatched = rawHatched is int ? rawHatched : 0;
    // `incubator_sessions.temperature` is the TARGET written at Start, never a
    // measurement. Presenting it as an average reading would claim data the
    // app does not have, so the fallback mapping always reports unavailable.
    const tempStr = 'Unavailable';
    final status = session['status'] as String? ?? 'Active';
    final isCompleted = status == 'Completed';
    final formattedStart = startDate.length >= 10
        ? startDate.substring(0, 10)
        : startDate;
    final formattedEnd = endDate.length >= 10
        ? endDate.substring(0, 10)
        : endDate;
    return BatchData(
      id: id,
      batchNumber: 'Batch #$id',
      species: species,
      startDate: formattedStart,
      endDate: formattedEnd,
      eggsTotal: eggQty,
      eggsHatched: hatched,
      hasRecordedHatchCount: rawHatched is int,
      temperature: tempStr,
      status: status,
      isSuccess: isCompleted && hatched > 0,
      appStartDate: startDate,
    );
  }
}
