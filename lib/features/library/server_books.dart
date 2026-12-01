import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/env.dart';
import '../../core/l10n/tr.dart';
import '../../core/network/api_client.dart';
import '../../core/network/network_providers.dart';
import '../../core/storage/local_store.dart';
import '../book_avatar/data/book_catalog.dart';
import 'library_controller.dart';
import 'remote_reading.dart';

/// A chapter's page range in the uploaded textbook.
class ServerChapter {
  const ServerChapter({required this.chapterId, required this.title, required this.start, required this.end});

  final String chapterId;
  final Tr title;
  final int start;
  final int end;
}

/// The server's record of a textbook: real page count, chapter ranges, publisher and licence.
class ServerBookInfo {
  const ServerBookInfo({
    required this.appId,
    required this.serverId,
    required this.title,
    required this.publisher,
    required this.edition,
    required this.pageCount,
    required this.chapters,
    required this.real,
    required this.downloadAllowed,
  });

  final String appId;
  final String serverId;
  final Tr title;
  final String publisher;
  final String edition;
  final int pageCount;
  final List<ServerChapter> chapters;

  /// Read from an uploaded textbook (e.g. NCTB); false = placeholder pages from the outline.
  final bool real;
  final bool downloadAllowed;

  ServerChapter? chapterOf(int page) => chapters.where((c) => page >= c.start && page <= c.end).firstOrNull;

  static ServerBookInfo fromApi(Map<String, dynamic> j) {
    Tr tr(Object? v) => v is Map ? Tr(v['bn'] as String? ?? '', v['en'] as String? ?? '') : Tr.same(v as String? ?? '');
    final license = (j['license'] as Map?)?.cast<String, dynamic>() ?? const {};
    final serverId = j['id'] as String;
    return ServerBookInfo(
      appId: ReadingMapper.appBookId(serverId),
      serverId: serverId,
      title: tr(j['title']),
      publisher: j['publisher'] as String? ?? '',
      edition: j['edition'] as String? ?? '',
      pageCount: (j['pageCount'] as num?)?.round() ?? 0,
      chapters: [
        for (final c in j['chapters'] as List? ?? const [])
          ServerChapter(
            chapterId: (c as Map)['chapterId'] as String? ?? '',
            title: tr(c['title']),
            start: (c['startPage'] as num?)?.round() ?? 1,
            end: (c['endPage'] as num?)?.round() ?? 1,
          ),
      ],
      real: j['provenance'] != 'synthetic_sample' && license['type'] != 'synthetic_demo',
      // Free government textbooks may be kept offline in the app; the licence decides for others.
      downloadAllowed: license['type'] == 'publisher_license' || license['downloadAllowed'] == true || license['type'] == 'synthetic_demo',
    );
  }

  Map<String, dynamic> toCache() => {
    'id': serverId,
    'title': {'bn': title.bn, 'en': title.en},
    'publisher': publisher,
    'edition': edition,
    'pageCount': pageCount,
    'chapters': [
      for (final c in chapters) {'chapterId': c.chapterId, 'title': {'bn': c.title.bn, 'en': c.title.en}, 'startPage': c.start, 'endPage': c.end},
    ],
    'provenance': real ? 'licensed_sample' : 'synthetic_sample',
    'license': {'type': downloadAllowed ? 'publisher_license' : 'unknown', 'downloadAllowed': downloadAllowed},
  };
}

/// Textbooks and their pages from the backend (`/books`, `/books/:id/pages/:n`). Pages are cached
/// on the device; downloading a book stores every page so it can be read without internet.
class ServerBooks {
  ServerBooks(this._api, this._store);

  final ApiClient _api;
  final LocalStore _store;

  static const _pages = 'bookPagesCache';
  static const _books = 'serverBooks';

  static Map<String, dynamic> _map(Object? d) => (d! as Map).cast<String, dynamic>();

  /// The published Bangla-edition books, keyed by the app's book id. Falls back to the cache offline.
  Future<Map<String, ServerBookInfo>> catalog() async {
    try {
      final res = await _api.get('/books', query: {'pageSize': 200}, parse: (d) => d);
      final raw = res.data;
      final items = raw is Map ? raw['items'] as List? ?? const [] : raw as List? ?? const [];
      final out = <String, ServerBookInfo>{};
      for (final j in items) {
        final m = (j as Map).cast<String, dynamic>();
        if (m['status'] != 'published' || !(m['id'] as String).endsWith('-bn')) continue;
        final info = ServerBookInfo.fromApi(m);
        out[info.appId] = info;
        await _store.put(_books, info.serverId, info.toCache());
      }
      return out;
    } catch (_) {
      final cached = {for (final j in _store.all(_books)) ServerBookInfo.fromApi(j)};
      if (cached.isEmpty) rethrow;
      return {for (final b in cached) b.appId: b};
    }
  }

  String _key(String serverId, int n) => '$serverId-p$n';

  BookPage _toPage(ServerBookInfo info, int n, Map<String, dynamic> j) {
    final ch = info.chapterOf(n);
    final heading = j['heading'] as String? ?? '';
    return BookPage(
      page: n,
      chapterId: ch?.chapterId ?? '',
      chapterTitle: ch?.title ?? info.title,
      heading: Tr.same(heading),
      body: Tr.same(j['body'] as String? ?? ''),
    );
  }

  bool hasPage(ServerBookInfo info, int n) => _store.get(_pages, _key(info.serverId, n)) != null;

  /// One page: from the device cache when present, else from the server (then cached).
  Future<BookPage> page(ServerBookInfo info, int n) async {
    final cached = _store.get(_pages, _key(info.serverId, n));
    if (cached != null) return _toPage(info, n, cached);
    final res = await _api.get('/books/${info.serverId}/pages/$n', parse: _map);
    final doc = {'heading': res.data['heading'] ?? '', 'body': res.data['body'] ?? '', 'source': res.data['source']};
    await _store.put(_pages, _key(info.serverId, n), doc);
    return _toPage(info, n, doc);
  }

  /// Saves every page of the book on the device (4 requests at a time); reports pages done.
  Future<void> download(ServerBookInfo info, {void Function(int done, int total)? onProgress}) async {
    final todo = [for (var n = 1; n <= info.pageCount; n++) if (!hasPage(info, n)) n];
    var done = info.pageCount - todo.length;
    onProgress?.call(done, info.pageCount);
    Future<void> worker() async {
      while (todo.isNotEmpty) {
        final n = todo.removeAt(0);
        await page(info, n);
        done++;
        onProgress?.call(done, info.pageCount);
      }
    }

    await Future.wait([for (var i = 0; i < 4; i++) worker()]);
  }

  Future<void> removeDownload(ServerBookInfo info) async {
    for (var n = 1; n <= info.pageCount; n++) {
      await _store.delete(_pages, _key(info.serverId, n));
    }
  }

  /// Pages of the book whose text contains [q] (server search; offline: the saved pages).
  Future<List<int>> search(ServerBookInfo info, String q) async {
    try {
      final res = await _api.get('/books/${info.serverId}/search', query: {'q': q}, parse: (d) => d);
      return [for (final h in res.data as List? ?? const []) ((h as Map)['page'] as num).round()];
    } catch (_) {
      final needle = q.toLowerCase();
      return [
        for (var n = 1; n <= info.pageCount; n++)
          if ((_store.get(_pages, _key(info.serverId, n))?['body'] as String? ?? '').toLowerCase().contains(needle)) n,
      ];
    }
  }
}

/// Server textbooks in API mode; null with the mock data.
final serverBooksProvider = Provider<ServerBooks?>(
  (ref) => Env.useMockApi ? null : ServerBooks(ref.watch(apiClientProvider), ref.watch(localStoreProvider)),
);

/// The server's books keyed by the app's book id (empty in mock mode).
final serverCatalogProvider = FutureProvider<Map<String, ServerBookInfo>>((ref) async {
  final books = ref.watch(serverBooksProvider);
  return books == null ? const {} : books.catalog();
});

/// One page of a server book.
final serverPageProvider = FutureProvider.family<BookPage, (String, int)>((ref, key) async {
  final books = ref.watch(serverBooksProvider)!;
  final info = (await ref.watch(serverCatalogProvider.future))[key.$1]!;
  return books.page(info, key.$2);
});

/// Book downloads in progress (book id → 0..1). Saves or deletes every page on the device and
/// keeps the library's "downloaded" flag in step.
class BookDownloads extends Notifier<Map<String, double>> {
  @override
  Map<String, double> build() => const {};

  /// Returns false when the download failed (pages saved so far are kept for a retry).
  Future<bool> toggle(ServerBookInfo info, {required bool download}) async {
    final books = ref.read(serverBooksProvider);
    if (books == null) return false;
    final lib = ref.read(libraryProvider.notifier);
    if (!download) {
      await books.removeDownload(info);
      await lib.setDownloaded(info.appId, false);
      return true;
    }
    state = {...state, info.appId: 0};
    try {
      await books.download(info, onProgress: (done, total) => state = {...state, info.appId: total == 0 ? 1 : done / total});
      await lib.setDownloaded(info.appId, true);
      return true;
    } catch (_) {
      return false;
    } finally {
      state = {...state}..remove(info.appId);
    }
  }
}

final bookDownloadProvider = NotifierProvider<BookDownloads, Map<String, double>>(BookDownloads.new);
