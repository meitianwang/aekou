import 'package:aekou_app/models/user_profile_notifier.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('resolveDefaultTunerName falls back cleanly across platforms', () {
    expect(
      resolveDefaultTunerName(environment: {'USER': ' alice '}),
      'alice',
    );
    expect(
      resolveDefaultTunerName(environment: {'USER': '', 'LOGNAME': 'bob'}),
      'bob',
    );
    expect(
      resolveDefaultTunerName(environment: {'USERNAME': 'carol'}),
      'carol',
    );
    expect(resolveDefaultTunerName(environment: const {}), 'Aekou');
  });

  test('TunerNameNotifier persists custom name and resets when cleared', () async {
    final notifier = TunerNameNotifier(defaultName: 'sys_user');
    expect(notifier.state, 'sys_user');

    await notifier.setName('  小梅  ');
    expect(notifier.state, '小梅');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(TunerNameNotifier.prefKey), '小梅');

    await notifier.setName('   ');
    expect(notifier.state, 'sys_user');
    expect(prefs.getString(TunerNameNotifier.prefKey), isNull);
  });
}
