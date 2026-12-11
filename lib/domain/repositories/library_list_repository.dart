import '../entities/library_list.dart';

abstract interface class LibraryListRepository {
  /// Elenca le liste, con quella predefinita in testa.
  Stream<List<LibraryList>> watchAll();

  Future<List<LibraryList>> getAll();

  /// Crea la lista predefinita se non esiste e la restituisce.
  Future<LibraryList> ensureDefault();

  Future<LibraryList> create(String name);

  Future<LibraryList> rename(String id, String name);

  /// Elimina una lista personale. La lista predefinita non è eliminabile.
  Future<void> delete(String id);

  /// Sostituisce le liste di una voce. Se l'insieme è vuoto viene usata la
  /// lista predefinita.
  Future<void> setEntryLists(String libraryEntryId, Set<String> listIds);

  Future<void> addEntryToList(String libraryEntryId, String listId);
}
