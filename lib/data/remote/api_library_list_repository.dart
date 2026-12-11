import '../../core/errors/app_exception.dart';
import '../../domain/entities/library_entry.dart';
import '../../domain/entities/library_list.dart';
import '../../domain/repositories/library_list_repository.dart';
import 'api_client.dart';
import 'api_mappers.dart';

class ApiLibraryListRepository implements LibraryListRepository {
  const ApiLibraryListRepository(this._client);

  final ScenaApiClient _client;

  @override
  Stream<List<LibraryList>> watchAll() async* {
    yield await getAll();
  }

  @override
  Future<List<LibraryList>> getAll() async {
    final payload = await _client.get('lists');
    return jsonMapList(payload['lists'])
        .map(listFromJson)
        .toList(growable: false);
  }

  @override
  Future<LibraryList> ensureDefault() async {
    final lists = await getAll();
    for (final list in lists) {
      if (list.isDefault) return list;
    }
    throw const ValidationException(
      'La lista predefinita non è disponibile. Riprova.',
    );
  }

  @override
  Future<LibraryList> create(String name) async {
    final payload = await _client.post('lists', data: {'name': name});
    return listFromJson(jsonMap(payload['list']));
  }

  @override
  Future<LibraryList> rename(String id, String name) async {
    final payload = await _client.patch('lists/$id', data: {'name': name});
    return listFromJson(jsonMap(payload['list']));
  }

  @override
  Future<void> delete(String id) async {
    await _client.delete('lists/$id');
  }

  @override
  Future<void> setEntryLists(
    String libraryEntryId,
    Set<String> listIds,
  ) async {
    await _client.patch(
      'entries/$libraryEntryId',
      data: {'listIds': listIds.toList(growable: false)},
    );
  }

  @override
  Future<void> addEntryToList(String libraryEntryId, String listId) async {
    final payload = await _client.get('library');
    LibraryEntryWithMedia? entry;
    for (final item in jsonMapList(payload['entries']).map(entryFromJson)) {
      if (item.entry.id == libraryEntryId) {
        entry = item;
        break;
      }
    }
    if (entry == null) {
      throw const ValidationException('Titolo non presente in libreria.');
    }
    final target = {...entry.entry.listIds, listId};
    await setEntryLists(libraryEntryId, target);
  }
}
