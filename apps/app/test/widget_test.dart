import 'package:flutter_test/flutter_test.dart';
import 'package:local_media_downloader/main.dart';

void main() {
  testWidgets('renders the redesigned Harp home screen', (tester) async {
    await tester.pumpWidget(const MediaDownloaderApp(autoConnect: false));
    await tester.pumpAndSettle();

    expect(find.text('Your media, on your terms.'), findsOneWidget);
    expect(find.text('New download'), findsOneWidget);
    expect(find.text('Recent downloads'), findsOneWidget);
  });

  testWidgets('navigates to downloads, history, and settings', (tester) async {
    await tester.pumpWidget(const MediaDownloaderApp(autoConnect: false));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Downloads').last);
    await tester.pumpAndSettle();
    expect(find.text('All downloads'), findsOneWidget);

    await tester.tap(find.text('History').last);
    await tester.pumpAndSettle();
    expect(find.text('Recent activity'), findsOneWidget);

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    expect(find.text('Prototype status and engine capabilities.'), findsOneWidget);
  });
}
