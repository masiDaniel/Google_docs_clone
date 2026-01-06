import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:google_docs_clone/app/components/controller_state_base.dart';
import 'package:google_docs_clone/app/providers.dart';

import 'package:google_docs_clone/models/models.dart';
import 'package:google_docs_clone/repositories/repositories.dart';

final loginControllerProvider =
    StateNotifierProvider<LoginController, ControllerStateBase>(
      (ref) => LoginController(ref),
    );

class LoginController extends StateNotifier<ControllerStateBase> {
  LoginController(this._ref) : super(const ControllerStateBase());

  final Ref _ref;

  Future<void> createSession({
    required String email,
    required String password,
  }) async {
    try {
      await _ref
          .read(Repository.auth)
          .createSession(email: email, password: password);

      final user = await _ref.read(Repository.auth).get();

      _ref.read(AppState.auth.notifier).setUser(user);
    } on RepositoryException catch (e) {
      state = state.copyWith(error: AppError(message: e.message));
    }
  }
}
