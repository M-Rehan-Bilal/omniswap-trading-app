import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/trade_summary.dart';

/// Loads every trade the signed-in user takes part in, in every status.
///
/// Titles and photos come from the snapshots taken when each trade item was
/// created, so the Trades and History lists never change after a trade starts.
///
/// RLS limits the rows: trades, trade_items and snapshots are visible only to
/// participants. trade_participants shows only my own row, so the other
/// people's codes stay hidden.
class TradeListService {
  TradeListService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String _imageBucket = 'item-images';
  static const int _signedUrlSeconds = 60 * 60;

  String get _me {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('No signed-in user.');
    return user.id;
  }

  /// Trades still in progress or waiting for acceptance first, then the
  /// rest. Newest first within each group.
  Future<List<TradeSummary>> fetchMyTrades() async {
    final me = _me;

    final tradeRows = _maps(await _client
        .from('trades')
        .select('id, status, trade_type, created_at, ended_at, verify_by, '
        'cancel_reason')
        .order('created_at', ascending: false));
    if (tradeRows.isEmpty) return [];

    final ids = [for (final row in tradeRows) row['id'] as String];

    // My own participation row: acceptance and verification only.
    final participantRows = _maps(await _client
        .from('trade_participants')
        .select('trade_id, accepted_at, received_verified_at')
        .eq('user_id', me)
        .inFilter('trade_id', ids));

    final mineByTrade = {
      for (final row in participantRows) row['trade_id'] as String: row,
    };

    // Every item in these trades, with its giver, receiver and snapshot.
    final itemRows = _maps(await _client
        .from('trade_items')
        .select('trade_id, giver_user_id, receiver_user_id, '
        'item_snapshots(title, photo_keys, is_legacy)')
        .inFilter('trade_id', ids));

    final rowsByTrade = <String, List<Map<String, dynamic>>>{};
    final otherIds = <String>{};
    for (final row in itemRows) {
      rowsByTrade.putIfAbsent(row['trade_id'] as String, () => []).add(row);
      for (final key in const ['giver_user_id', 'receiver_user_id']) {
        final id = row[key] as String;
        if (id != me) otherIds.add(id);
      }
    }
    final names = await _loadNames(otherIds);

    // First pass: read the rows. Photo paths are signed in one batch after.
    final drafts = <_TradeDraft>[];
    for (final trade in tradeRows) {
      final id = trade['id'] as String;
      final rows = rowsByTrade[id] ?? const <Map<String, dynamic>>[];

      final people = <String>{};
      final giving = <_EntryDraft>[];
      final receiving = <_EntryDraft>[];

      for (final row in rows) {
        final giver = row['giver_user_id'] as String;
        final receiver = row['receiver_user_id'] as String;
        people
          ..add(giver)
          ..add(receiver);

        final entry = _EntryDraft.fromRow(row['item_snapshots']);

        if (giver == me) {
          giving.add(entry);
        } else if (receiver == me) {
          receiving.add(entry);
        }
        // Otherwise the item moves between two other people in a cycle,
        // so it is not part of my side of the trade.
      }

      final mine = mineByTrade[id];
      drafts.add(_TradeDraft(
        trade: trade,
        participantIds: people.toList(),
        giving: giving,
        receiving: receiving,
        iAccepted: mine?['accepted_at'] != null,
        iVerified: mine?['received_verified_at'] != null,
      ));
    }

    final paths = <String>{};
    for (final draft in drafts) {
      for (final entry in [...draft.giving, ...draft.receiving]) {
        final path = entry.path;
        if (path != null) paths.add(path);
      }
    }
    final urls = await _signPaths(paths);

    String? urlOf(String? path) => path == null ? null : urls[path];

    final summaries = [
      for (final draft in drafts)
        TradeSummary(
          id: draft.trade['id'] as String,
          status: TradeStatus.fromDb(draft.trade['status'] as String),
          isCycle: draft.trade['trade_type'] == 'cycle',
          createdAt: DateTime.parse(draft.trade['created_at'] as String),
          endedAt: _parseOrNull(draft.trade['ended_at']),
          verifyBy: _parseOrNull(draft.trade['verify_by']),
          cancelReason: draft.trade['cancel_reason'] as String?,
          otherNames: [
            for (final id in draft.participantIds)
              if (id != me) names[id] ?? 'Unknown user',
          ],
          giving: [
            for (final e in draft.giving)
              TradeEntry(
                title: e.title,
                url: urlOf(e.path),
                isLegacy: e.isLegacy,
              ),
          ],
          receiving: [
            for (final e in draft.receiving)
              TradeEntry(
                title: e.title,
                url: urlOf(e.path),
                isLegacy: e.isLegacy,
              ),
          ],
          iAccepted: draft.iAccepted,
          iVerified: draft.iVerified,
        ),
    ];

    summaries.sort((a, b) {
      if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return summaries;
  }

  /// Display names for the other people in these trades.
  /// public_profiles hides phone numbers and emails. A deleted account keeps
  /// its row, so its name shows as "Deleted user".
  Future<Map<String, String>> _loadNames(Set<String> ids) async {
    if (ids.isEmpty) return {};

    final rows = _maps(await _client
        .from('public_profiles')
        .select('id, display_name')
        .inFilter('id', ids.toList()));

    return {
      for (final row in rows)
        row['id'] as String: row['display_name'] as String,
    };
  }

  Future<Map<String, String>> _signPaths(Set<String> paths) async {
    if (paths.isEmpty) return {};

    final storage = _client.storage.from(_imageBucket);
    final urls = <String, String>{};

    await Future.wait(paths.map((path) async {
      try {
        urls[path] = await storage.createSignedUrl(path, _signedUrlSeconds);
      } catch (_) {
        // Skip this photo. The row shows a placeholder.
      }
    }));
    return urls;
  }
}

class _TradeDraft {
  const _TradeDraft({
    required this.trade,
    required this.participantIds,
    required this.giving,
    required this.receiving,
    required this.iAccepted,
    required this.iVerified,
  });

  final Map<String, dynamic> trade;

  /// Everyone who gives or receives in the trade, including me.
  final List<String> participantIds;
  final List<_EntryDraft> giving;
  final List<_EntryDraft> receiving;
  final bool iAccepted;
  final bool iVerified;
}

class _EntryDraft {
  const _EntryDraft({
    required this.title,
    required this.path,
    required this.isLegacy,
  });

  final String title;
  final String? path;
  final bool isLegacy;

  /// [raw] is the item_snapshots object of one trade item.
  factory _EntryDraft.fromRow(Object? raw) {
    final snapshot = raw as Map<String, dynamic>?;
    if (snapshot == null) {
      return const _EntryDraft(title: 'Item', path: null, isLegacy: false);
    }

    final keys = [
      for (final key in (snapshot['photo_keys'] as List<dynamic>? ?? const []))
        key as String,
    ];

    return _EntryDraft(
      title: snapshot['title'] as String,
      path: keys.isEmpty ? null : keys.first,
      isLegacy: snapshot['is_legacy'] as bool? ?? false,
    );
  }
}

List<Map<String, dynamic>> _maps(Object? value) => [
  for (final e in (value as List<dynamic>? ?? const <dynamic>[]))
    e as Map<String, dynamic>,
];

DateTime? _parseOrNull(Object? value) =>
    value == null ? null : DateTime.parse(value as String);