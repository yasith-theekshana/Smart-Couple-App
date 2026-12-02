import 'package:flutter_test/flutter_test.dart';
import 'package:smart_couple/features/articles/presentation/published_article_screens.dart';

void main() {
  test('reading time rounds up at 200 words per minute', () {
    expect(readingMinutes(null), isNull);
    expect(readingMinutes('   '), isNull);
    expect(readingMinutes('## One short line'), 1);
    expect(readingMinutes(List.filled(201, 'word').join(' ')), 2);
  });

  test('reading time follows the reader language with fallback', () {
    final article = {'reading_minutes_fr': 4, 'reading_minutes_en': null};
    expect(articleReadingMinutes(article, 'fr'), 4);
    expect(articleReadingMinutes(article, 'en'), 4);
    expect(
      articleReadingMinutes({...article, 'reading_minutes_en': 6}, 'en'),
      6,
    );
  });
}
