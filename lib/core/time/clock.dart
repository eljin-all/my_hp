/// Источник текущего времени для тестируемости и предсказуемости.
abstract class Clock {
  DateTime now();
}

class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}

/// Часы с фиксированным или управляемым вручную временем (для тестов).
class FixedClock implements Clock {
  FixedClock(this.current);

  DateTime current;

  @override
  DateTime now() => current;

  void advance(Duration duration) {
    current = current.add(duration);
  }

  void set(DateTime value) {
    current = value;
  }
}
