import '../../core/l10n/tr.dart';
import '../../core/config/env.dart';

abstract final class PracticeStrings {
  static const practice = Tr('অনুশীলন ও পরীক্ষা', 'Practice & exams');
  static const dailyQuiz = Tr('আজকের কুইজ', 'Daily quiz');
  static const dailyQuizHint = Tr('৫টি প্রশ্ন · দুর্বল টপিক থেকে বেছে নেওয়া', '5 questions · picked from your weak topics');
  static const practiceSection = Tr('অনুশীলন', 'Practice');
  static const examSection = Tr('পরীক্ষা', 'Exams');
  static const archiveSection = Tr('প্রশ্ন আর্কাইভ ও মূল্যায়ন', 'Archives & evaluation');
  static const questionBank = Tr('প্রশ্ন ব্যাংক', 'Question bank');
  static const questionBankHint = Tr('অধ্যায়ভিত্তিক MCQ, সৃজনশীল ও আরও', 'Chapter-wise MCQ, creative and more');
  static const mixedPractice = Tr('মিশ্র অনুশীলন', 'Mixed practice');
  static const mixedPracticeHint = Tr('বিভিন্ন বিষয়ের ১০টি এলোমেলো প্রশ্ন', '10 random questions across subjects');
  static const bookmarks = Tr('বুকমার্ক ও অনুশীলন সেট', 'Bookmarks & practice sets');
  static const bookmarksHint = Tr('সংরক্ষিত ও ভুল করা প্রশ্ন', 'Saved and incorrectly answered questions');
  static const examCenter = Tr('পরীক্ষা কেন্দ্র', 'Exam centre');
  static const examCenterHint = Tr('মডেল টেস্ট, অধ্যায় ও কাস্টম পরীক্ষা', 'Model tests, chapter and custom exams');
  static const results = Tr('ফলাফল ইতিহাস', 'Result history');
  static const resultsHint = Tr('প্রতিটি পরীক্ষার বিশ্লেষণ', 'Analysis of every exam');
  static const boardArchive = Tr('বোর্ড প্রশ্ন (১০ বছর)', 'Board questions (10 years)');
  static const boardArchiveHint = Tr('৯টি বোর্ড · বছর ও বিষয় অনুযায়ী', '9 boards · by year and subject');
  static const institutionArchive = Tr('স্কুল-কলেজের প্রশ্ন', 'School & college papers');
  static const institutionArchiveHint = Tr('টেস্ট, প্রি-টেস্ট ও বার্ষিক পরীক্ষা', 'Test, pre-test and annual exams');
  static const handwriting = Tr('হাতের লেখা মূল্যায়ন', 'Handwriting evaluator');
  static Tr get handwritingHint => Env.useMockApi ? const Tr('খাতার ছবি দিয়ে আনুমানিক নম্বর (সিমুলেটেড)', 'Estimated marks from answer-sheet photos (simulated)') : const Tr('খাতার ছবি থেকে AI নম্বর ও পরামর্শ', 'AI marks and feedback from answer-sheet photos');
}
