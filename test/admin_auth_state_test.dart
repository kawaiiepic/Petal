import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/auth_state.dart';

void main() {
  test('Admin access is explicit and cleared on account changes', () {
    final state = AuthState();
    expect(state.isAdmin, isFalse);
    state.setLoggedIn({'id': 'admin', 'is_admin': true});
    expect(state.isAdmin, isTrue);
    state.setLoggedIn({'id': 'user'});
    expect(state.isAdmin, isFalse);
    state.setLoggedIn({'id': 'admin', 'is_admin': true});
    state.setLoggedIn(null);
    expect(state.isAdmin, isFalse);
    state.dispose();
  });
}
