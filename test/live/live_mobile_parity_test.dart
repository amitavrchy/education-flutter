import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shikkhaai_mobile/core/network/api_client.dart';
import 'package:shikkhaai_mobile/core/storage/local_store.dart';
import 'package:shikkhaai_mobile/features/account/remote_account.dart';
import 'package:shikkhaai_mobile/features/ai_tools/remote_ai_tools.dart';
import 'package:shikkhaai_mobile/features/auth/data/auth_repository.dart';
import 'package:shikkhaai_mobile/features/insights/social_live.dart';
import 'package:shikkhaai_mobile/features/library/server_books.dart';
import 'package:shikkhaai_mobile/features/planner/data/remote_tasks.dart';

/// The features brought over from the web app on 1 Dec 2026, against a running backend (demo mode).
///   LIVE_API=1 flutter test test/live/live_mobile_parity_test.dart
void main() {
  final live = Platform.environment['LIVE_API'] == '1';
  final base = Platform.environment['API_BASE_URL'] ?? 'http://localhost:4000/api/v1';
  ApiClient client([String? token]) => ApiClient(Dio(BaseOptions(baseUrl: base, headers: {if (token != null) 'Authorization': 'Bearer $token'})));

  String? studentToken;
  Future<String> student() async => studentToken ??= (await ApiAuthRepository(client()).login(identifier: 'student@shikkha.ai', password: 'demo-password-123')).accessToken;

  test('library: real NCTB physics book — catalogue, a page, search, and saving pages for offline', () async {
    final store = MemoryLocalStore();
    final books = ServerBooks(client(await student()), store);
    final catalog = await books.catalog();
    final physics = catalog['book-ssc-physics']!;
    expect(physics.real, isTrue);
    expect(physics.pageCount, greaterThan(300));
    expect(physics.chapters, isNotEmpty);
    final page = await books.page(physics, 45);
    expect(page.body.bn, contains('বেগ'));
    expect(books.hasPage(physics, 45), isTrue, reason: 'pages are cached on the device');
    expect(await books.search(physics, 'বেগ'), isNotEmpty);
    // An outline-only book still opens.
    final chem = catalog['book-ssc-chemistry']!;
    expect(chem.real, isFalse);
    expect((await books.page(chem, 1)).body.bn, isNotEmpty);
  }, skip: !live, timeout: const Timeout(Duration(minutes: 2)));

  test('account: sessions, two-step sign-in (OTP) and wrong current password rejected', () async {
    final token = await student();
    final account = RemoteAccount(client(token));
    final sessions = await account.sessions();
    expect(sessions.any((s) => s.current), isTrue);
    await expectLater(account.changePassword('definitely-wrong-1', 'demo-password-123'), throwsA(anything));
    await account.setTwoFactor(true);
    try {
      expect(await account.twoFactor(), isTrue);
      final repo = ApiAuthRepository(client());
      final challenge = await repo.login(identifier: 'student@shikkha.ai', password: 'demo-password-123').then<String?>((_) => null, onError: (Object e) => e is OtpRequiredException ? e.challengeId : null);
      expect(challenge, isNotNull, reason: 'login asks for the code');
      final s = await repo.verifyLoginOtp(challengeId: challenge!, code: '123456');
      expect(s.user.email, 'student@shikkha.ai');
    } finally {
      await account.setTwoFactor(false);
    }
    expect(await account.twoFactor(), isFalse);
  }, skip: !live);

  test('social: weekly leaderboard, classmates and challenges list', () async {
    final social = RemoteSocial(client(await student()));
    final rows = await social.leaderboard('school');
    expect(rows.any((r) => r.me), isTrue);
    expect(await social.classmates(), isNotEmpty);
    expect(await social.challenges(), isA<List<LiveChallenge>>());
  }, skip: !live);

  test('AI: plan, flashcards from text, pronunciation (transcript) and document text', () async {
    final api = client(await student());
    final tools = RemoteAiTools(api, 'u-student-1');
    final plan = await tools.plan(subjectIds: ['ssc-physics'], weakChapterIds: ['ssc-physics-c2'], start: DateTime.now(), days: 3, dailyMinutes: 60, startMinute: 19 * 60);
    expect(plan, isNotEmpty);
    expect(TaskMapper.fromApi(plan.first).minutes, greaterThan(0));
    final cards = await tools.flashcardsFromText('নিউটনের প্রথম সূত্র: বাহ্যিক বল প্রয়োগ না করলে স্থির বস্তু স্থির থাকে এবং গতিশীল বস্তু সুষম বেগে চলতে থাকে। জড়তা হলো বস্তুর অবস্থা বজায় রাখার প্রবণতা।', count: 3);
    expect(cards, isNotEmpty);
    final pron = await tools.pronunciation('I think this is good.', transcript: 'I sink dis is good');
    expect(pron['words'], isNotEmpty);
    final file = File('${Directory.systemTemp.path}/parity-note.txt')..writeAsStringSync('ত্বরণ হলো সময়ের সাথে বেগের পরিবর্তনের হার। একক m/s²।');
    expect(await tools.documentText(file.path, 'parity-note.txt'), contains('ত্বরণ'));
  }, skip: !live, timeout: const Timeout(Duration(minutes: 3)));
}
