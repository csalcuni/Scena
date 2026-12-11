import '../entities/enums.dart';
import '../entities/library_entry.dart';
import '../entities/media_item.dart';
import '../repositories/library_repository.dart';

/// Aggiunge un titolo alla libreria.
///
/// L'idempotenza e l'eventuale evento iniziale sono responsabilità del
/// repository: con il backend entry e storia nascono nella stessa transazione.
class AddToLibrary {
  const AddToLibrary(this._library);

  final LibraryRepository _library;

  Future<LibraryEntryWithMedia> call(
    MediaItem media, {
    LibraryStatus status = LibraryStatus.toWatch,
    Set<String> listIds = const {},
    DateTime? now,
  }) {
    final isTv = media.mediaType == MediaType.tv;
    return _library.addMedia(
      media: media,
      status: status,
      currentSeason: isTv ? 1 : null,
      currentEpisode: isTv ? 1 : null,
      listIds: listIds,
    );
  }
}

/// Cambia lo stato di un titolo.
///
/// L'evento di visione (avvio, ripresa, pausa, conclusione, abbandono) viene
/// registrato dal repository insieme al cambio, non da un secondo scrittura.
class ChangeLibraryStatus {
  const ChangeLibraryStatus(this._library);

  final LibraryRepository _library;

  Future<LibraryEntry> call(
    LibraryEntryWithMedia item,
    LibraryStatus status, {
    String? note,
    DateTime? now,
  }) {
    return _library.changeStatus(
      entryId: item.entry.id,
      status: status,
      note: note,
    );
  }
}

/// Aggiorna i dati "puri" della voce. Non cambia lo stato.
class UpdateLibraryEntry {
  const UpdateLibraryEntry(this._library);

  final LibraryRepository _library;

  Future<LibraryEntry> call(
    LibraryEntry entry, {
    int? rating,
    bool clearRating = false,
    String? note,
    bool clearNote = false,
    List<String>? tags,
    int? currentSeason,
    int? currentEpisode,
    DateTime? now,
  }) {
    final timestamp = now ?? DateTime.now();
    return _library.saveEntry(
      entry.copyWith(
        personalRating: rating,
        clearRating: clearRating,
        personalNote: note,
        clearNote: clearNote,
        tags: tags,
        currentSeason: currentSeason,
        currentEpisode: currentEpisode,
        lastActivityAt: timestamp,
        updatedAt: timestamp,
      ),
    );
  }
}

/// Segna come visto il prossimo episodio di una serie.
class MarkEpisodeWatched {
  const MarkEpisodeWatched(this._library);

  final LibraryRepository _library;

  Future<LibraryEntryWithMedia> call(
    LibraryEntryWithMedia item, {
    DateTime? now,
  }) async {
    if (item.media.mediaType != MediaType.tv) {
      throw ArgumentError('Solo le serie hanno episodi.');
    }
    final season = item.entry.currentSeason ?? 1;
    final episode = item.entry.currentEpisode ?? 1;
    final updated = await _library.markProgress(
      entryId: item.entry.id,
      season: season,
      episode: episode,
    );
    return item.copyWith(entry: updated);
  }
}

/// Segna un titolo come visto: per le serie avanza di un episodio, per i film
/// imposta lo stato concluso.
class MarkWatched {
  const MarkWatched(this._library);

  final LibraryRepository _library;

  Future<LibraryEntry> call(
    LibraryEntryWithMedia item, {
    DateTime? now,
  }) async {
    if (item.media.mediaType == MediaType.tv) {
      final value = await MarkEpisodeWatched(_library).call(item, now: now);
      return value.entry;
    }
    return _library.changeStatus(
      entryId: item.entry.id,
      status: LibraryStatus.completed,
    );
  }
}
