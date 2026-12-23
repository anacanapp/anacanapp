// BookPreviews: sample page urls (React bookPreviews), and the block hides itself when no page image loads.
import 'package:anacan/features/books/books_previews.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../settings/support/harness.dart';

void main() {
  test('three sample pages per book from the public previews folder', () {
    expect(bookPreviews('ab c'), [
      'https://gcp.anacan.az/storage/v1/object/public/book-covers/previews/ab%20c-1.webp',
      'https://gcp.anacan.az/storage/v1/object/public/book-covers/previews/ab%20c-2.webp',
      'https://gcp.anacan.az/storage/v1/object/public/book-covers/previews/ab%20c-3.webp',
    ]);
  });

  screenTest('shows the heading and thumbnails, then hides when no image loads', (tester) async {
    String t(String key, [Map<String, Object?> vars = const {}]) => key;
    await pumpApp(tester, BookPreviews(bookId: 'x', title: 'Kitab', t: t), scroll: false);
    expect(find.text('detail_preview'), findsOneWidget);
    expect(find.byKey(const ValueKey('book-preview-0')), findsOneWidget);
    // flutter_test answers every image request with HTTP 400.
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(find.byKey(const ValueKey('book-previews')), findsNothing);
  });
}
