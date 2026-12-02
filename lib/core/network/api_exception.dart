import 'package:dio/dio.dart';

/// Normalized API error, built from the backend's error envelope:
/// `{ success: false, statusCode, code, message, errors?, requestId? }`.
class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.code,
    required this.message,
    this.fieldErrors = const {},
    this.requestId,
  });

  static const _networkErrorTypes = {
    DioExceptionType.connectionTimeout,
    DioExceptionType.sendTimeout,
    DioExceptionType.receiveTimeout,
    DioExceptionType.connectionError,
  };

  /// Device is offline (real or simulated) and the call needs the server.
  const ApiException.offline()
    : statusCode = 0,
      code = 'OFFLINE',
      message = 'আপনি অফলাইনে আছেন। এই কাজটির জন্য ইন্টারনেট প্রয়োজন।',
      fieldErrors = const {},
      requestId = null;

  /// Injected by the mock layer when "simulate server errors" is on.
  const ApiException.simulated()
    : statusCode = 500,
      code = 'SIMULATED_ERROR',
      message = 'সার্ভারে সমস্যা হয়েছে।',
      fieldErrors = const {},
      requestId = null;

  const ApiException.notFound([this.message = 'খুঁজে পাওয়া যায়নি।'])
    : statusCode = 404,
      code = 'NOT_FOUND',
      fieldErrors = const {},
      requestId = null;

  const ApiException.forbidden([this.message = 'এই কাজের অনুমতি নেই।'])
    : statusCode = 403,
      code = 'FORBIDDEN',
      fieldErrors = const {},
      requestId = null;

  const ApiException.validation(this.message, [this.fieldErrors = const {}])
    : statusCode = 422,
      code = 'VALIDATION_ERROR',
      requestId = null;

  const ApiException.quotaExceeded([this.message = 'আপনার প্ল্যানের সীমা শেষ হয়েছে।'])
    : statusCode = 429,
      code = 'QUOTA_EXCEEDED',
      fieldErrors = const {},
      requestId = null;

  factory ApiException.fromDioException(DioException error) {
    if (_networkErrorTypes.contains(error.type)) {
      return const ApiException(
        statusCode: 0,
        code: 'NETWORK_ERROR',
        message: 'সার্ভারের সাথে সংযোগ করা যাচ্ছে না। ইন্টারনেট সংযোগ পরীক্ষা করুন।',
      );
    }
    if (error.type == DioExceptionType.cancel) {
      return const ApiException(statusCode: 0, code: 'CANCELLED', message: 'অনুরোধ বাতিল হয়েছে।');
    }

    final status = error.response?.statusCode ?? 0;
    final body = error.response?.data;
    if (body is Map<String, dynamic>) {
      final code = (body['code'] as String?) ?? 'UNKNOWN_ERROR';
      final statusCode = (body['statusCode'] as int?) ?? status;
      return ApiException(
        statusCode: statusCode,
        code: code,
        message: friendlyMessage(code, statusCode, body['message'] as String?),
        fieldErrors: _parseFieldErrors(body['errors']),
        requestId: body['requestId'] as String?,
      );
    }
    return ApiException(
      statusCode: status,
      code: 'UNKNOWN_ERROR',
      message: 'অপ্রত্যাশিত একটি সমস্যা হয়েছে।',
    );
  }

  /// Bangla text for a server error code; never shows raw codes or exception names to users.
  static String friendlyMessage(String code, int status, String? serverMessage) {
    final known = _messages[code] ?? _messages[serverMessage ?? ''];
    if (known != null) return known;
    if (status == 429) return 'অনেকবার চেষ্টা করা হয়েছে। এক মিনিট পরে আবার চেষ্টা করুন।';
    if (status >= 500) return 'সার্ভারে সমস্যা হয়েছে। একটু পরে আবার চেষ্টা করুন।';
    final raw = serverMessage ?? '';
    final looksLikeCode = RegExp(r'^[A-Z][A-Z0-9_:]+$').hasMatch(raw) || raw.contains('Exception');
    return raw.isEmpty || looksLikeCode ? 'অনুরোধটি সম্পন্ন করা যায়নি।' : raw;
  }

  static const _messages = <String, String>{
    'ACCOUNT_NOT_FOUND': 'এই ইমেইল/মোবাইলে কোনো অ্যাকাউন্ট নেই।',
    'WRONG_PASSWORD': 'পাসওয়ার্ড সঠিক নয়।',
    'ACCOUNT_SUSPENDED': 'অ্যাকাউন্টটি স্থগিত আছে। সাপোর্টে যোগাযোগ করুন।',
    'ACCOUNT_EXISTS': 'এই ইমেইল/মোবাইলে আগেই অ্যাকাউন্ট আছে।',
    'OTP_INVALID': 'কোডটি সঠিক নয় বা মেয়াদ শেষ।',
    'OTP_RATE_LIMITED': 'অনেকবার কোড চাওয়া হয়েছে। কিছুক্ষণ পরে চেষ্টা করুন।',
    'OTP_DELIVERY_FAILED': 'কোড পাঠানো যায়নি। ইমেইল দিয়ে চেষ্টা করুন।',
    'PASSWORD_TOO_SHORT': 'পাসওয়ার্ড অন্তত ৮ অক্ষরের হতে হবে।',
    'QUOTA_EXCEEDED': 'আপনার প্ল্যানের আজকের সীমা শেষ হয়েছে।',
    'AI_UNAVAILABLE': 'AI এই মুহূর্তে পাওয়া যাচ্ছে না। একটু পরে আবার চেষ্টা করুন।',
    'AI_NOT_CONFIGURED': 'AI সেবা চালু করা নেই।',
    'UPSTREAM_RATE_LIMITED': 'AI এখন ব্যস্ত। এক মিনিট পরে আবার চেষ্টা করুন।',
    'DAILY_QUOTA_EXHAUSTED': 'আজকের AI সীমা শেষ হয়েছে। পরে আবার চেষ্টা করুন।',
    'SAFETY_BLOCKED': 'এই অনুরোধের উত্তর দেওয়া যাবে না। প্রশ্নটি অন্যভাবে লেখো।',
    'NO_ANSWER': 'উত্তর তৈরি করা যায়নি। আবার চেষ্টা করুন।',
    'INVALID_FILE': 'ফাইলটি পড়া যাচ্ছে না।',
    'UNSUPPORTED_FILE': 'এই ধরনের ফাইল সমর্থিত নয়।',
    'NO_TEXT_FOUND': 'ফাইলে পড়ার মতো কোনো লেখা পাওয়া যায়নি।',
    'NOT_ENOUGH_QUESTIONS': 'এই বিষয়ে চ্যালেঞ্জের জন্য যথেষ্ট MCQ নেই।',
    'ALREADY_SUBMITTED': 'তুমি এটি আগেই জমা দিয়েছ।',
    'NO_EMAIL': 'আপনার অ্যাকাউন্টে কোনো ইমেইল নেই।',
    'EMAIL_FAILED': 'ইমেইল পাঠানো যায়নি, পরে আবার চেষ্টা করুন।',
    'INVALID_TRANSITION': 'এই অবস্থা থেকে এই ধাপে যাওয়া যায় না।',
    'FORBIDDEN': 'এই কাজের অনুমতি নেই।',
    'NOT_FOUND': 'খুঁজে পাওয়া যায়নি।',
    'VALIDATION': 'তথ্যগুলো আবার দেখুন।',
    'TRANSACTION_EXISTS': 'এই ট্রানজেকশন আইডি আগেই জমা হয়েছে।',
  };

  static Map<String, List<String>> _parseFieldErrors(Object? raw) {
    if (raw is! Map<String, dynamic>) return const {};
    return raw.map(
      (field, messages) => MapEntry(
        field,
        messages is List ? messages.map((message) => message.toString()).toList() : <String>[],
      ),
    );
  }

  final int statusCode;
  final String code;
  final String message;
  final Map<String, List<String>> fieldErrors;
  final String? requestId;

  bool get isUnauthorized => statusCode == 401;
  bool get isNetworkError => code == 'NETWORK_ERROR' || code == 'OFFLINE';
  bool get isForbidden => statusCode == 403;

  @override
  String toString() => 'ApiException($statusCode $code): $message';
}
