import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/entities/enums.dart';
import '../../domain/entities/media_item.dart';

/// Le due famiglie di liste mostrate in Scopri.
enum DiscoverCollection { newReleases, topRated }

class DiscoverRequest {
  const DiscoverRequest({required this.type, required this.collection});

  final MediaType type;
  final DiscoverCollection collection;

  @override
  bool operator ==(Object other) =>
      other is DiscoverRequest &&
      other.type == type &&
      other.collection == collection;

  @override
  int get hashCode => Object.hash(type, collection);
}

/// Ogni lista ha il proprio stato asincrono: un errore su una sezione non
/// nasconde le altre.
final discoverProvider = FutureProvider.family<MediaPage, DiscoverRequest>((
  ref,
  request,
) {
  final repository = ref.watch(mediaRepositoryProvider);
  return switch (request.collection) {
    DiscoverCollection.newReleases => repository.newReleases(
      type: request.type,
      from: _today(),
    ),
    DiscoverCollection.topRated => repository.topRated(type: request.type),
  };
});

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}
