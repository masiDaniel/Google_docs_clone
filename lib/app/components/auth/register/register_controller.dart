import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:google_docs_clone/app/components/controller_state_base.dart';
import 'package:google_docs_clone/app/providers.dart';
import 'package:google_docs_clone/models/app_error.dart';
import 'package:google_docs_clone/repositories/repositories.dart';

final registerControllerProvider =
    StateNotifierProvider<RegisterController, ControllerStateBase>(
      (ref) => RegisterController(ref),
    );

class RegisterController extends StateNotifier<ControllerStateBase> {
  RegisterController(this._ref) : super(const ControllerStateBase());

  final Ref _ref;

  Future<void> create({
    required String email,
    required String password,
    required String name,
  }) async {
    try {
      final user = await _ref
          .read(Repository.auth)
          .create(email: email, password: password, name: name);

      await _ref
          .read(Repository.auth)
          .createSession(email: email, password: password);

      _ref.read(AppState.auth.notifier).setUser(user);
    } on RepositoryException catch (e) {
      state = state.copyWith(error: AppError(message: e.message));
    }
  }
}
