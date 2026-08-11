import 'package:flutter/foundation.dart';

class NavigationViewModel extends ChangeNotifier {
  int _index = 0;

  int get index => _index;

  void goTo(int index) {
    if (index == _index || index < 0 || index > 3) return;
    _index = index;
    notifyListeners();
  }
}
