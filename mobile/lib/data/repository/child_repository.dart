import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../local/entities/child_local_entity.dart';

class ChildRepository {
  ChildRepository(this._db);

  final AppDatabase _db;

  Stream<List<ChildLocalEntity>> watchAll() => (_db.select(
    _db.children,
  )..orderBy([(row) => OrderingTerm.asc(row.name)])).watch();

  Future<int> save({
    int? id,
    required String name,
    DateTime? dateOfBirth,
    String? gender,
    String notes = '',
  }) async {
    final now = DateTime.now();
    if (id == null) {
      return _db
          .into(_db.children)
          .insert(
            ChildrenCompanion.insert(
              name: name.trim(),
              dateOfBirth: Value(dateOfBirth),
              gender: Value(gender),
              notes: Value(notes.trim()),
              createdAt: now,
              updatedAt: now,
            ),
          );
    }
    await (_db.update(_db.children)..where((row) => row.id.equals(id))).write(
      ChildrenCompanion(
        name: Value(name.trim()),
        dateOfBirth: Value(dateOfBirth),
        gender: Value(gender),
        notes: Value(notes.trim()),
        updatedAt: Value(now),
      ),
    );
    return id;
  }

  Future<void> delete(int id) =>
      (_db.delete(_db.children)..where((row) => row.id.equals(id))).go();
}
