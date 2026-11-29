import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glossa_app/shared/models/word_inventory.dart';
import 'package:glossa_app/shared/providers/game_state_provider.dart';

final wordInventoryProvider = FutureProvider.autoDispose<WordInventory>((ref) {
  final session = ref.watch(
    gameStateProvider.select(
      (state) => (state.isAuthenticated, state.user.id, state.isLoading),
    ),
  );
  if (!session.$1 || session.$2.isEmpty) {
    throw StateError('Sign in to view your learned words.');
  }
  if (session.$3) {
    throw StateError('Your profile is still loading.');
  }
  return ref.watch(backendApiProvider).wordInventory();
});
