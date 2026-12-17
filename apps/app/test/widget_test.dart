import 'package:flutter_test/flutter_test.dart';
import 'package:local_media_downloader/main.dart';

void main() {
  testWidgets('renders the Harp queue screen', (tester) async {
    await tester.pumpWidget(const MediaDownloaderApp(autoConnect: false));
    await tester.pumpAndSettle();

    // Keep this smoke assertion in the initially visible area. The queue and
    // empty-state cards are lower in a scrollable page on standard test sizes.
    expect(find.text('Your media, organized.'), findsOneWidget);
  });
}
