import '../entities/dismissed_suggestion.dart';
import '../entities/enums.dart';
import '../entities/library_entry.dart';
import '../entities/media_item.dart';
import '../entities/viewing_event.dart';

abstract interface class LibraryRepository {
  Stream<List<LibraryEntryWithMedia>> watchAll();

  Future<List<LibraryEntryWithMedia>> getAll();

  Future<LibraryEntryWithMedia?> findById(String id);

  Future<LibraryEntryWithMedia?> findByMedia({
    required MediaType type,
    required int tmdbId,
  });

  /// Inserisce o aggiorna i metadati del media e la voce di libreria.
  /// Se la voce esiste già, restituisce quella esistente senza duplicarla.
  /// [listIds] vuoto assegna la lista predefinita.
  Future<LibraryEntryWithMedia> addMedia({
    required MediaItem media,
    required LibraryStatus status,
    int? currentSeason,
    int? currentEpisode,
    Set<String> listIds = const {},
  });

  /// Salva i dati "puri" della voce: voto, nota, tag e progresso corrente.
  /// Lo stato non passa di qui: usa [changeStatus], così la storia di visione
  /// non perde l'evento corrispondente.
  Future<LibraryEntry> saveEntry(LibraryEntry entry);

  /// Cambia lo stato e registra l'evento di visione nella stessa operazione.
  Future<LibraryEntry> changeStatus({
    required String entryId,
    required LibraryStatus status,
    String? note,
  });

  /// Segna come visto l'episodio indicato e avanza al successivo.
  Future<LibraryEntry> markProgress({
    required String entryId,
    required int season,
    required int episode,
  });

  Future<void> deleteEntry(String id);
}

abstract interface class ViewingEventRepository {
  Future<void> add(ViewingEvent event);

  Future<List<ViewingEvent>> forEntry(String libraryEntryId);

  Stream<List<ViewingEvent>> watchForEntry(String libraryEntryId);
}

abstract interface class DismissedSuggestionRepository {
  Future<List<DismissedSuggestion>> getAll();

  Future<void> dismiss(DismissedSuggestion suggestion);

  Future<void> clear();
}
