import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/database/app_database.dart';
import '../data/repository/child_repository.dart';
import '../data/repository/event_repository.dart';

class ChildrenViewModel extends ChangeNotifier {
  ChildrenViewModel(this._childrenRepository, EventRepository events) {
    _childrenSubscription = _childrenRepository.watchAll().listen((value) {
      children = value;
      notifyListeners();
    });
    _eventsSubscription = events.watchAll().listen((value) {
      cryEvents = value;
      notifyListeners();
    });
  }

  final ChildRepository _childrenRepository;
  late final StreamSubscription<List<ChildrenData>> _childrenSubscription;
  late final StreamSubscription<List<CryEvent>> _eventsSubscription;
  List<ChildrenData> children = const [];
  List<CryEvent> cryEvents = const [];
  String? errorMessage;
  bool isSaving = false;

  List<CryEvent> eventsFor(int childId) =>
      cryEvents.where((event) => event.childId == childId).toList();

  Future<bool> save({
    int? id,
    required String name,
    DateTime? dateOfBirth,
    String? gender,
    String notes = '',
  }) async {
    if (name.trim().isEmpty) {
      errorMessage = 'Tên của trẻ không được để trống.';
      notifyListeners();
      return false;
    }
    isSaving = true;
    errorMessage = null;
    notifyListeners();
    try {
      await _childrenRepository.save(
        id: id,
        name: name,
        dateOfBirth: dateOfBirth,
        gender: gender,
        notes: notes,
      );
      return true;
    } catch (_) {
      errorMessage = 'Không thể lưu hồ sơ. Vui lòng thử lại.';
      return false;
    } finally {
      isSaving = false;
      notifyListeners();
    }
  }

  Future<void> delete(int id) => _childrenRepository.delete(id);

  @override
  void dispose() {
    _childrenSubscription.cancel();
    _eventsSubscription.cancel();
    super.dispose();
  }
}
