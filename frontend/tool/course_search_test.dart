import 'package:flutter_test/flutter_test.dart';
import 'package:metatutor/main.dart';

void main() {
  test('公开课程联网检索（需网络）', () async {
    final search = CourseSearch();
    final sources = await search.collect(
      'MIT OCW Quantum Physics I',
      '',
      (_) {},
    );
    expect(sources, isNotEmpty);
    for (final ref in sources) {
      expect(Uri.parse(ref['url']).hasAuthority, true);
      expect(ref['title'], isNotEmpty);
    }
    final groups = sources.map((s) => s['purpose']).toSet();
    // Log counts only; the provider can vary by network and time.
    // ignore: avoid_print
    print('Sources: ${sources.length}  Groups: $groups');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
