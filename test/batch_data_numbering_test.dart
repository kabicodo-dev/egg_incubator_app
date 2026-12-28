// Display numbering for batches.
//
// The farmer sees "Batch #1" for her oldest batch instead of the database id.
// The rule is pure presentation: the id is never changed, renumbered or stored,
// and it is derived from the list the screen renders - oldest start date first,
// ties by id ascending.
import 'package:egg_incubator_app/models/batch_data.dart';
import 'package:egg_incubator_app/models/shared_session_id.dart';
import 'package:flutter_test/flutter_test.dart';

BatchData _batch({
  required Object id,
  required String startDate,
  String status = 'Completed',
}) => BatchData(
  id: id,
  // The id-based form the model still falls back to without a list.
  batchNumber: 'Batch #$id',
  species: 'Chicken',
  startDate: startDate,
  endDate: '',
  eggsTotal: 10,
  eggsHatched: 0,
  temperature: 'Unavailable',
  status: status,
  isSuccess: false,
);

void main() {
  test('the only batch reads #1 instead of its database id', () {
    final numbered = BatchData.numberedForDisplay([
      _batch(id: 5, startDate: '2026-11-18'),
    ]);

    expect(numbered.single.batchNumber, 'Batch #1');
    // The identity is untouched: only the visible label is derived.
    expect(numbered.single.id, 5);
  });

  test('a later batch is #2 and the rendered list order is preserved', () {
    // Newest first, as the real descending query returns the rows.
    final numbered = BatchData.numberedForDisplay([
      _batch(id: 12, startDate: '2026-10-01'),
      _batch(id: 5, startDate: '2026-11-18'),
    ]);

    expect(numbered.map((b) => b.id), [12, 5]);
    expect(numbered.map((b) => b.batchNumber), ['Batch #1', 'Batch #2']);
  });

  test('equal start dates are numbered by id ascending', () {
    final numbered = BatchData.numberedForDisplay([
      _batch(id: 9, startDate: '2026-11-18'),
      _batch(id: 4, startDate: '2026-11-18'),
    ]);

    expect(numbered.map((b) => b.batchNumber), ['Batch #2', 'Batch #1']);
  });

  test('a missing or unparseable start date sorts after a known one', () {
    final numbered = BatchData.numberedForDisplay([
      _batch(id: 3, startDate: ''),
      _batch(id: 8, startDate: '2026-01-05'),
      _batch(id: 6, startDate: '2026-99-01'),
    ]);

    // Known dates first (oldest first); an empty start date sorts last. Dart
    // normalizes the out-of-range '2026-99-01' to a much later date, so it is
    // the newest known start here.
    expect(numbered.map((b) => b.id), [3, 8, 6]);
    expect(numbered.map((b) => b.batchNumber), [
      'Batch #3',
      'Batch #1',
      'Batch #2',
    ]);
  });

  test('a shared identity keeps its exact shared label', () {
    final shared = _batch(
      id: SharedSessionId.parse('9007199254740993'),
      startDate: '2026-01-01',
    );
    final numbered = BatchData.numberedForDisplay([
      shared,
      _batch(id: 5, startDate: '2026-11-18'),
    ]);

    // The shared session's own details screen shows this exact id, so the list
    // keeps the same label; only the account's own row is renumbered.
    expect(numbered.first.batchNumber, 'Batch #9007199254740993');
    expect(numbered.last.batchNumber, 'Batch #1');
  });

  test('an empty list stays empty', () {
    expect(BatchData.numberedForDisplay(const []), isEmpty);
  });
}
