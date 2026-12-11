import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/app_config.dart';
import 'providers.dart';

/// Ricarica i dati condivisi dal server dopo un ritorno in primo piano o un
/// pull-to-refresh.
///
/// In modalità locale gli stream di Drift sono già reattivi: basta forzare una
/// nuova lettura della libreria. Gli errori restano nello stato dei provider,
/// che la UI mostra già con il proprio messaggio.
Future<void> refreshSharedData(WidgetRef ref) async {
  if (!AppConfig.usesApi) {
    ref.invalidate(libraryProvider);
    return;
  }

  ref.invalidate(libraryListsProvider);
  ref.invalidate(dismissedSuggestionsProvider);
  ref.invalidate(preferencesProvider);
  ref.invalidate(libraryProvider);

  try {
    await ref.read(libraryProvider.future);
  } on Object {
    // L'errore è già visibile tramite `libraryProvider`.
  }
}
