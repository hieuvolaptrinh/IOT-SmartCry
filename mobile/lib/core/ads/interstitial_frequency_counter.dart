class InterstitialFrequencyCounter {
  InterstitialFrequencyCounter({this.showEvery = 4}) : assert(showEvery > 0);

  final int showEvery;
  int _completedActionCount = 0;

  int get completedActionCount => _completedActionCount;

  bool recordCompletedAction() {
    _completedActionCount++;
    if (_completedActionCount < showEvery) return false;
    _completedActionCount = 0;
    return true;
  }
}
