import '../domain/entities/enums.dart';
import '../domain/entities/library_entry.dart';
import '../domain/entities/library_list.dart';
import '../domain/entities/media_item.dart';
import '../domain/repositories/library_list_repository.dart';
import '../domain/repositories/library_repository.dart';

/// Decora un repository remoto: dopo ogni scrittura chiede alla UI di
/// ricaricare i dati, al posto degli stream reattivi di Drift.
class ReactiveLibraryRepository implements LibraryRepository {
  const ReactiveLibraryRepository(this._inner, this._onChanged);

  final LibraryRepository _inner;
  final void Function() _onChanged;

  @override
  Stream<List<LibraryEntryWithMedia>> watchAll() => _inner.watchAll();

  @override
  Future<List<LibraryEntryWithMedia>> getAll() => _inner.getAll();

  @override
  Future<LibraryEntryWithMedia?> findById(String id) => _inner.findById(id);

  @override
  Future<LibraryEntryWithMedia?> findByMedia({
    required MediaType type,
    required int tmdbId,
  }) {
    return _inner.findByMedia(type: type, tmdbId: tmdbId);
  }

  @override
  Future<LibraryEntryWithMedia> addMedia({
    required MediaItem media,
    required LibraryStatus status,
    int? currentSeason,
    int? currentEpisode,
    Set<String> listIds = const {},
  }) async {
    final result = await _inner.addMedia(
      media: media,
      status: status,
      currentSeason: currentSeason,
      currentEpisode: currentEpisode,
      listIds: listIds,
    );
    _onChanged();
    return result;
  }

  @override
  Future<LibraryEntry> saveEntry(LibraryEntry entry) async {
    final result = await _inner.saveEntry(entry);
    _onChanged();
    return result;
  }

  @override
  Future<LibraryEntry> changeStatus({
    required String entryId,
    required LibraryStatus status,
    String? note,
  }) async {
    final result = await _inner.changeStatus(
      entryId: entryId,
      status: status,
      note: note,
    );
    _onChanged();
    return result;
  }

  @override
  Future<LibraryEntry> markProgress({
    required String entryId,
    required int season,
    required int episode,
  }) async {
    final result = await _inner.markProgress(
      entryId: entryId,
      season: season,
      episode: episode,
    );
    _onChanged();
    return result;
  }

  @override
  Future<void> deleteEntry(String id) async {
    await _inner.deleteEntry(id);
    _onChanged();
  }
}

class ReactiveLibraryListRepository implements LibraryListRepository {
  const ReactiveLibraryListRepository(this._inner, this._onChanged);

  final LibraryListRepository _inner;
  final void Function() _onChanged;

  @override
  Stream<List<LibraryList>> watchAll() => _inner.watchAll();

  @override
  Future<List<LibraryList>> getAll() => _inner.getAll();

  @override
  Future<LibraryList> ensureDefault() => _inner.ensureDefault();

  @override
  Future<LibraryList> create(String name) async {
    final result = await _inner.create(name);
    _onChanged();
    return result;
  }

  @override
  Future<LibraryList> rename(String id, String name) async {
    final result = await _inner.rename(id, name);
    _onChanged();
    return result;
  }

  @override
  Future<void> delete(String id) async {
    await _inner.delete(id);
    _onChanged();
  }

  @override
  Future<void> setEntryLists(
    String libraryEntryId,
    Set<String> listIds,
  ) async {
    await _inner.setEntryLists(libraryEntryId, listIds);
    _onChanged();
  }

  @override
  Future<void> addEntryToList(String libraryEntryId, String listId) async {
    await _inner.addEntryToList(libraryEntryId, listId);
    _onChanged();
  }
}
