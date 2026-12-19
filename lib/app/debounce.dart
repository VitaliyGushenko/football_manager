import 'dart:async';

/// Простой дебаунсер для отложенного поиска и других частых действий.
class Debouncer {
  Debouncer(this.delay);

  final Duration delay;
  Timer? _timer;

  bool get isPending => _timer?.isActive ?? false;

  void run(void Function() action) {
    _timer?.cancel();
    _timer = Timer(delay, action);
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  void flush(void Function() action) {
    cancel();
    action();
  }
}
