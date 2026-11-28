import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/auth/auth_controller.dart';
import 'package:neu_better_pro/features/timetable/timetable_page.dart';
import 'package:neu_better_pro/features/timetable/timetable_models.dart';
import 'package:neu_better_pro/features/timetable/timetable_overlay.dart';
import 'package:neu_better_pro/core/auth/session_store.dart';
import 'package:neu_better_pro/core/auth/auth_session.dart';

class NoRestore extends AuthController {
  @override
  AuthState build() => const AuthUnauthenticated();
}

class EmptySessions implements SessionStore {
  @override
  Future<AuthSession?> read() async => null;
  @override
  Future<void> save(AuthSession value) async {}
  @override
  Future<void> clear() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'logout clears shared timetable caches before another account logs in',
    () async {
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(NoRestore.new),
          sessionStoreProvider.overrideWithValue(EmptySessions()),
        ],
      );
      addTearDown(container.dispose);
      container.read(timetableDataProvider.notifier).state =
          TimetableData.empty;
      container.read(timetableOverlayProvider.notifier).state =
          TimetableOverlay.empty;
      await container.read(authControllerProvider.notifier).logout();
      expect(container.read(timetableDataProvider), isNull);
      expect(container.read(timetableOverlayProvider), isNull);
    },
  );
}
