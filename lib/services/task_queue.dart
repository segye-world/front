/// 비동기 작업을 들어온 순서대로 하나씩 실행합니다.
///
/// 읽고 고쳐서 다시 저장하는 작업이 겹쳐 서로의 결과를 덮어쓰지 않게 할 때 씁니다.
class TaskQueue {
  Future<void>? _last;

  Future<T> run<T>(Future<T> Function() task) {
    final previous = _last;
    final result = previous == null ? task() : previous.then((_) => task());
    final done = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    _last = done;
    done.whenComplete(() {
      if (identical(_last, done)) _last = null;
    });
    return result;
  }
}
