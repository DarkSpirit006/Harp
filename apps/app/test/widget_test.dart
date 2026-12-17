import 'package:flutter_test/flutter_test.dart';
import 'package:local_media_downloader/main.dart';

void main() {
  testWidgets('shows the Harp download queue', (tester) async {
    await tester.pumpWidget(const MediaDownloaderApp(autoConnect: false));
    await tester.pumpAndSettle();

    expect(find.text('Your media, organized.'), findsOneWidget);
    expect(find.text('Download queue'), findsOneWidget);
    expect(find.text('Nothing in the queue yet'), findsOneWidget);
  });
}
