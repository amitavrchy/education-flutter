import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/env.dart';
import '../../core/l10n/tr.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/network_providers.dart';
import '../../core/theme/app_spacing.dart';
import '../../shared/widgets/badges.dart';
import '../../shared/widgets/error_view.dart';
import '../../shared/widgets/feedback.dart';
import '../../shared/widgets/rich_content.dart';
import '../../shared/widgets/section_header.dart';
import '../curriculum/data/curriculum_catalog.dart';

abstract final class SocialStrings {
  static const leaderboard = Tr('সাপ্তাহিক লিডারবোর্ড', 'Weekly leaderboard');
  static const leaderboardHint = Tr('গত ৭ দিনের XP — শুধু যারা গোপনীয়তা সেটিংসে রাজি, নাম সংক্ষিপ্ত।', 'XP from the last 7 days — only students who allow it; names are shortened.');
  static const myClass = Tr('আমার শ্রেণি', 'My class');
  static const mySchool = Tr('আমার প্রতিষ্ঠান', 'My school');
  static const you = Tr('তুমি', 'You');
  static const nobody = Tr('এই সপ্তাহে এখানে আর কেউ নেই।', 'Nobody else here this week yet.');
  static const challenges = Tr('বন্ধুর সাথে চ্যালেঞ্জ', 'Friend challenges');
  static const challengesHint = Tr('সহপাঠীকে ৫ প্রশ্নের কুইজে চ্যালেঞ্জ করো — হার-জিতে কোনো পয়েন্ট কাটা যায় না।', 'Challenge a classmate to a 5-question quiz — no points are lost.');
  static const newChallenge = Tr('নতুন চ্যালেঞ্জ', 'New challenge');
  static const none = Tr('এখনো কোনো চ্যালেঞ্জ নেই।', 'No challenges yet.');
  static const vs = Tr('বনাম', 'vs');
  static const play = Tr('খেলো', 'Play');
  static const decline = Tr('না', 'Decline');
  static const classmate = Tr('সহপাঠী', 'Classmate');
  static const subject = Tr('বিষয়', 'Subject');
  static const send = Tr('চ্যালেঞ্জ পাঠাও', 'Send challenge');
  static const sent = Tr('চ্যালেঞ্জ পাঠানো হয়েছে — বন্ধু নোটিফিকেশন পাবে', 'Challenge sent — your friend gets a notification');
  static const noMates = Tr('তোমার প্রতিষ্ঠানে চ্যালেঞ্জ করার মতো কেউ নেই।', 'Nobody in your institution to challenge yet.');
  static const submit = Tr('জমা দাও', 'Submit');
  static const question = Tr('প্রশ্ন {n}', 'Question {n}');
  static const won = Tr('জিতেছ', 'Won');
  static const lost = Tr('হেরেছ', 'Lost');
  static const draw = Tr('ড্র', 'Draw');
  static const declined = Tr('ফিরিয়ে দিয়েছে', 'Declined');
  static const expired = Tr('মেয়াদ শেষ', 'Expired');
  static const waiting = Tr('বন্ধুর অপেক্ষায়', 'Waiting for friend');
  static const isNew = Tr('নতুন', 'New');
  static const active = Tr('চলমান', 'Active');
  static const scored = Tr('তোমার স্কোর {n}/{t} — বন্ধুর অপেক্ষায়', 'You scored {n}/{t} — waiting for your friend');
  static const result = Tr('ফলাফল: {a}–{b}', 'Result: {a}–{b}');
}

class LeaderRow {
  const LeaderRow(this.rank, this.name, this.xp, this.me);

  final int rank;
  final String name;
  final int xp;
  final bool me;
}

class LiveChallenge {
  const LiveChallenge(this.j);

  final Map<String, dynamic> j;

  String get id => j['id'] as String;
  String get title => j['title'] as String? ?? '';
  String get friend => j['friend'] as String? ?? '';
  String get status => j['status'] as String? ?? 'pending';
  bool get incoming => j['incoming'] == true;
  bool get played => j['played'] == true;
  int? get myScore => (j['myScore'] as num?)?.round();
  int? get theirScore => (j['theirScore'] as num?)?.round();
  String? get outcome => j['outcome'] as String?;
  int get size => (j['questionIds'] as List?)?.length ?? 5;
  bool get playable => !played && (status == 'active' || status == 'pending');
}

/// Leaderboard and friend challenges on the backend (`/leaderboard`, `/challenges`).
class RemoteSocial {
  RemoteSocial(this._api);

  final ApiClient _api;

  static Map<String, dynamic> _map(Object? d) => (d! as Map).cast<String, dynamic>();

  Future<List<LeaderRow>> leaderboard(String scope) async {
    final d = (await _api.get('/leaderboard', query: {'scope': scope}, parse: _map)).data;
    return [
      for (final r in d['rows'] as List? ?? const [])
        LeaderRow(((r as Map)['rank'] as num).round(), r['name'] as String? ?? '', (r['xp'] as num?)?.round() ?? 0, r['me'] == true),
    ];
  }

  Future<List<LiveChallenge>> challenges() async =>
      [for (final c in (await _api.get('/challenges', parse: (d) => d)).data as List? ?? const []) LiveChallenge((c as Map).cast())];

  Future<List<(String, String)>> classmates() async =>
      [for (final m in (await _api.get('/challenges/classmates', parse: (d) => d)).data as List? ?? const []) ((m as Map)['id'] as String, m['name'] as String)];

  Future<void> create(String friendId, String subjectId) => _api.post('/challenges', body: {'friendId': friendId, 'subjectId': subjectId}, parse: (d) => d);

  Future<void> respond(String id, bool accept) => _api.post('/challenges/$id/respond', body: {'accept': accept}, parse: (d) => d);

  Future<List<Map<String, dynamic>>> quiz(String id) async =>
      [for (final q in (await _api.get('/challenges/$id/quiz', parse: (d) => d)).data as List? ?? const []) (q as Map).cast<String, dynamic>()];

  Future<LiveChallenge> submit(String id, Map<String, String> answers) async =>
      LiveChallenge((await _api.post('/challenges/$id/submit', body: {'answers': answers}, parse: _map)).data);
}

final remoteSocialProvider = Provider<RemoteSocial?>((ref) => Env.useMockApi ? null : RemoteSocial(ref.watch(apiClientProvider)));

final leaderboardProvider = FutureProvider.family<List<LeaderRow>, String>((ref, scope) => ref.watch(remoteSocialProvider)!.leaderboard(scope));

final liveChallengesProvider = FutureProvider<List<LiveChallenge>>((ref) => ref.watch(remoteSocialProvider)!.challenges());

/// Weekly leaderboard of real, opted-in classmates.
class LiveLeaderboard extends ConsumerStatefulWidget {
  const LiveLeaderboard({super.key});

  @override
  ConsumerState<LiveLeaderboard> createState() => _LiveLeaderboardState();
}

class _LiveLeaderboardState extends ConsumerState<LiveLeaderboard> {
  String _scope = 'class';

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(leaderboardProvider(_scope));
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: context.tr(SocialStrings.leaderboard)),
        Text(context.tr(SocialStrings.leaderboardHint), style: text.bodySmall),
        const SizedBox(height: AppSpacing.sm),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'class', label: Text(context.tr(SocialStrings.myClass))),
            ButtonSegment(value: 'school', label: Text(context.tr(SocialStrings.mySchool))),
          ],
          selected: {_scope},
          onSelectionChanged: (v) => setState(() => _scope = v.first),
        ),
        ...rows.when(
          loading: () => const [Padding(padding: EdgeInsets.all(AppSpacing.lg), child: Center(child: CircularProgressIndicator()))],
          error: (e, _) => [ErrorView(onRetry: () => ref.invalidate(leaderboardProvider(_scope)))],
          data: (list) => [
            for (final r in list)
              ListTile(
                key: Key('leader.${r.rank}'),
                dense: true,
                tileColor: r.me ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.4) : null,
                leading: CircleAvatar(child: Text(r.rank <= 3 ? ['🥇', '🥈', '🥉'][r.rank - 1] : context.n(r.rank))),
                title: Text(r.me ? context.tr(SocialStrings.you) : r.name, style: r.me ? text.titleSmall : null),
                trailing: Text('${context.n(r.xp)} XP'),
              ),
            if (list.length <= 1) Padding(padding: const EdgeInsets.all(AppSpacing.sm), child: Text(context.tr(SocialStrings.nobody), style: text.bodySmall)),
          ],
        ),
      ],
    );
  }
}

/// Friend challenges between classmates: send, accept/decline, play the quiz, see the result.
class LiveChallenges extends ConsumerWidget {
  const LiveChallenges({super.key});

  Tr _status(LiveChallenge c) => switch (c.status) {
    'done' => switch (c.outcome) {
      'won' => SocialStrings.won,
      'lost' => SocialStrings.lost,
      _ => SocialStrings.draw,
    },
    'declined' => SocialStrings.declined,
    'expired' => SocialStrings.expired,
    _ when c.played => SocialStrings.waiting,
    'pending' when c.incoming => SocialStrings.isNew,
    _ => SocialStrings.active,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(liveChallengesProvider);
    final social = ref.watch(remoteSocialProvider)!;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: context.tr(SocialStrings.challenges),
          actionLabel: context.tr(SocialStrings.newChallenge),
          onAction: () async {
            final sent = await showModalBottomSheet<bool>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => const _NewChallengeSheet());
            if (sent ?? false) ref.invalidate(liveChallengesProvider);
          },
        ),
        Text(context.tr(SocialStrings.challengesHint), style: text.bodySmall),
        ...list.when(
          loading: () => const [Padding(padding: EdgeInsets.all(AppSpacing.lg), child: Center(child: CircularProgressIndicator()))],
          error: (e, _) => [ErrorView(onRetry: () => ref.invalidate(liveChallengesProvider))],
          data: (items) => [
            if (items.isEmpty) Padding(padding: const EdgeInsets.all(AppSpacing.sm), child: Text(context.tr(SocialStrings.none), style: text.bodySmall)),
            for (final c in items)
              Card(
                margin: const EdgeInsets.only(top: AppSpacing.sm),
                child: ListTile(
                  key: Key('challenge.${c.id}'),
                  leading: const Icon(Icons.sports_kabaddi_outlined),
                  title: Text(c.title),
                  subtitle: Text(
                    '${context.tr(SocialStrings.vs)} ${c.friend}${c.myScore != null ? ' · ${context.n(c.myScore!)}${c.theirScore != null ? '–${context.n(c.theirScore!)}' : ''}/${context.n(c.size)}' : ''}',
                  ),
                  trailing: Wrap(
                    spacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (c.incoming && c.status == 'pending' && !c.played)
                        TextButton(
                          onPressed: () async {
                            await social.respond(c.id, false);
                            ref.invalidate(liveChallengesProvider);
                          },
                          child: Text(context.tr(SocialStrings.decline)),
                        ),
                      if (c.playable)
                        FilledButton(
                          onPressed: () async {
                            final done = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => _QuizScreen(challenge: c)));
                            if (done ?? false) ref.invalidate(liveChallengesProvider);
                          },
                          child: Text(context.tr(SocialStrings.play)),
                        )
                      else
                        Pill(context.tr(_status(c)), tone: c.outcome == 'won' ? Tone.success : Tone.neutral),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _NewChallengeSheet extends ConsumerStatefulWidget {
  const _NewChallengeSheet();

  @override
  ConsumerState<_NewChallengeSheet> createState() => _NewChallengeSheetState();
}

class _NewChallengeSheetState extends ConsumerState<_NewChallengeSheet> {
  late final Future<List<(String, String)>> _mates = ref.read(remoteSocialProvider)!.classmates();
  String? _friend;
  String? _subject;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final subjects = CurriculumCatalog.subjects;
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom),
      child: FutureBuilder(
        future: _mates,
        builder: (context, snap) {
          final mates = snap.data ?? const [];
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.tr(SocialStrings.newChallenge), style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.md),
              if (snap.connectionState != ConnectionState.done) const LinearProgressIndicator(),
              if (snap.connectionState == ConnectionState.done && mates.isEmpty) Text(context.tr(SocialStrings.noMates)),
              DropdownButtonFormField<String>(
                key: const Key('challenge.friend'),
                initialValue: _friend,
                isExpanded: true,
                decoration: InputDecoration(labelText: context.tr(SocialStrings.classmate)),
                items: [for (final (id, name) in mates) DropdownMenuItem(value: id, child: Text(name))],
                onChanged: (v) => setState(() => _friend = v),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                key: const Key('challenge.subject'),
                initialValue: _subject,
                isExpanded: true,
                decoration: InputDecoration(labelText: context.tr(SocialStrings.subject)),
                items: [for (final s in subjects) DropdownMenuItem(value: s.id, child: Text('${context.tr(s.name)} · ${s.level.code}'))],
                onChanged: (v) => setState(() => _subject = v),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton.icon(
                key: const Key('challenge.send'),
                onPressed: _friend == null || _subject == null || _busy
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        try {
                          await ref.read(remoteSocialProvider)!.create(_friend!, _subject!);
                          if (context.mounted) {
                            context.showSnack(SocialStrings.sent);
                            Navigator.pop(context, true);
                          }
                        } on ApiException catch (e) {
                          if (context.mounted) context.showErrorSnack(e);
                        } finally {
                          if (mounted) setState(() => _busy = false);
                        }
                      },
                icon: const Icon(Icons.send),
                label: Text(context.tr(SocialStrings.send)),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _QuizScreen extends ConsumerStatefulWidget {
  const _QuizScreen({required this.challenge});

  final LiveChallenge challenge;

  @override
  ConsumerState<_QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<_QuizScreen> {
  late final Future<List<Map<String, dynamic>>> _quiz = ref.read(remoteSocialProvider)!.quiz(widget.challenge.id);
  final Map<String, String> _answers = {};
  bool _busy = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.challenge.title)),
    body: FutureBuilder(
      future: _quiz,
      builder: (context, snap) {
        if (snap.hasError) return ErrorView(onRetry: () => setState(() {}));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final qs = snap.data!;
        return ListView(
          padding: AppSpacing.screen,
          children: [
            for (final (i, q) in qs.indexed)
              Card(
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(context.tr(SocialStrings.question.fill({'n': i + 1})), style: Theme.of(context).textTheme.labelMedium),
                      const SizedBox(height: AppSpacing.xs),
                      RichContent(q['stem'] as String? ?? ''),
                      const SizedBox(height: AppSpacing.sm),
                      for (final o in q['options'] as List? ?? const [])
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              alignment: Alignment.centerLeft,
                              backgroundColor: _answers[q['id']] == (o as Map)['id'] ? Theme.of(context).colorScheme.primaryContainer : null,
                            ),
                            onPressed: () => setState(() => _answers[q['id'] as String] = o['id'] as String),
                            child: RichContent(o['text'] as String? ?? ''),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            FilledButton(
              key: const Key('challenge.submit'),
              onPressed: _answers.length < qs.length || _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      try {
                        final c = await ref.read(remoteSocialProvider)!.submit(widget.challenge.id, _answers);
                        if (!context.mounted) return;
                        context.showSnack(
                          c.status == 'done'
                              ? SocialStrings.result.fill({'a': c.myScore ?? 0, 'b': c.theirScore ?? 0})
                              : SocialStrings.scored.fill({'n': c.myScore ?? 0, 't': c.size}),
                        );
                        Navigator.pop(context, true);
                      } on ApiException catch (e) {
                        if (context.mounted) context.showErrorSnack(e);
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
              child: Text(context.tr(SocialStrings.submit)),
            ),
          ],
        );
      },
    ),
  );
}
