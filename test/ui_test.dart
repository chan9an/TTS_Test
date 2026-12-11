import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tts/app_services.dart';
import 'package:tts/core/audio/kokoro_model_files.dart';
import 'package:tts/core/audio/kokoro_model_importer.dart';
import 'package:tts/core/database/database.dart';
import 'package:tts/features/library/library_screen.dart';
import 'package:tts/features/player/playback_controller.dart';
import 'package:tts/features/reader/reader_screen.dart';

import 'fakes.dart';
import 'kokoro_fixture.dart';

/// Widget tests run on in-memory SQLite with no isolate, so database work
/// completes inside the test's fake-async zone.
void main() {
  sqfliteFfiInit();
  late AppDatabase db;
  late AppServices services;
  late FakeCache cache;
  late FakeHaptics haptics;


  /// Builds the services inside the test's fake-async zone. Futures and
  /// streams created in the real zone would schedule work that fake time
  /// never runs.
  void buildServices(AppDatabase database, String modelDirectory) {
    db = database;
    final items = ItemRepository(db, deleteAudioFiles: (_) async {});
    cache = FakeCache();
    for (var i = 0; i < 20; i++) {
      cache.paths[i] = '/a/$i.m4a';
    }
    haptics = FakeHaptics();
    final markers = MarkerRepository(db);
    final settings = SettingsRepository(db);
    services = AppServices(
      items: items,
      markers: markers,
      settings: settings,
      haptics: haptics,
      modelFiles: KokoroModelFiles(modelDirectory, checksums: fixtureChecksums),
      modelImporter: const KokoroModelImporter(),
      controller: PlaybackController(
        items: items,
        playbackStates: PlaybackStateRepository(db),
        markers: markers,
        settings: settings,
        bridge: FakeBridge(),
        cache: cache,
      ),
    );
  }

  Widget app(Widget home) => MaterialApp(home: home);

  /// Advances fake time so chained database work finishes, then settles
  /// frames. pumpAndSettle alone stops once no frame is scheduled.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
  }

  /// Runs [body], then closes the controller inside the test's fake-async
  /// zone. A real-zone tearDown can't finish the controller's pending cursor
  /// saves, which belong to that zone.
  void appTest(String description, Future<void> Function(WidgetTester tester) body,
      {String modelDirectory = '/nonexistent/kokoro'}) {
    testWidgets(description, (tester) async {
      buildServices(
          (await tester.runAsync(
              () => AppDatabase.open(factory: databaseFactoryFfiNoIsolate, path: inMemoryDatabasePath)))!,
          modelDirectory);
      try {
        await body(tester);
      } finally {
        await services.controller.close();
        await settle(tester);
        await tester.runAsync(db.close);
      }
    });
  }

  appTest('library: model banner, add item, open reader, back, delete', (tester) async {
    await tester.pumpWidget(app(LibraryScreen(services: services)));
    await settle(tester);

    expect(find.text('Voice model not installed'), findsOneWidget);
    expect(find.textContaining('model.onnx'), findsOneWidget);
    await tester.tap(find.byTooltip('Dismiss'));
    await settle(tester);
    expect(find.text('Voice model not installed'), findsNothing);
    expect(find.text('Nothing to listen to yet'), findsOneWidget);

    await tester.tap(find.text('Paste'));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('markdownField')), '# Morning Brief\nFirst point. Second point.');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await settle(tester);

    // The new item opens straight into the reader, titled from its heading.
    expect(find.byType(ReaderScreen), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Morning Brief'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);

    await tester.pageBack();
    await settle(tester);
    expect(find.text('Morning Brief'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete'));
    await settle(tester);
    expect(find.text('Delete "Morning Brief"?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await settle(tester);

    expect(find.text('Nothing to listen to yet'), findsOneWidget);
    expect(await services.items.list(), isEmpty);
    expect(services.controller.state.value.itemId, isNull, reason: 'open item closed before delete');
  });

  final importTarget = '${Directory.systemTemp.path}/tts_ui_test_kokoro_$pid';

  /// Mocks the native picker. Writes sparse files of the right sizes when
  /// [complete], otherwise copies a truncated model.onnx. Records each call's
  /// start path.
  List<String?> mockImport(WidgetTester tester, bool Function() complete) {
    final startPaths = <String?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('tts/model_import'),
        (call) async {
      final args = call.arguments as Map<Object?, Object?>;
      startPaths.add(args['startPath'] as String?);
      final dest = args['dest']! as String;
      final names = (args['names']! as List<Object?>).cast<String>();
      writeKokoroSet(dest);
      if (!complete()) writeSparse('$dest/model.onnx', 1000);
      return [...names, ...(args['folders']! as List<Object?>).cast<String>()];
    });
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('tts/model_import'), null);
      final dir = Directory(importTarget);
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    return startPaths;
  }

  appTest('library: import flags a damaged model.onnx, then a good import clears the banner', (tester) async {
    var complete = false;
    mockImport(tester, () => complete);
    await tester.pumpWidget(app(LibraryScreen(services: services)));
    await settle(tester);
    expect(find.text('Voice model not installed'), findsOneWidget);
    expect(find.text('•  model.onnx: missing'), findsOneWidget);

    await tester.tap(find.text('Import Kokoro folder'));
    await settle(tester);
    expect(find.textContaining('model.onnx: 1,000 bytes, expected at least 325,560,556'), findsOneWidget);
    expect(find.textContaining('missing or damaged'), findsOneWidget);
    expect(haptics.played, ['doublePulse']);
    ScaffoldMessenger.of(tester.element(find.byType(LibraryScreen))).removeCurrentSnackBar();
    await settle(tester);

    complete = true;
    await tester.tap(find.text('Import Kokoro folder'));
    await settle(tester);
    expect(find.text('Voice model installed'), findsOneWidget);
    expect(find.text('Voice model not installed'), findsNothing);
    expect(haptics.played, ['doublePulse', 'click']);
  }, modelDirectory: importTarget);

  appTest('library: after an engine crash, show the step and log, copy, then dismiss', (tester) async {
    writeKokoroSet(importTarget);
    File('$importTarget/.engine-step').writeAsStringSync('speaking "Hello." with speaker 3');
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('tts/model_import'),
        (call) async => call.method == 'nativeLog' ? 'E/sherpa-onnx: Failed to initialize espeak-ng' : null);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('tts/model_import'), null);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
      Directory(importTarget).deleteSync(recursive: true);
    });

    await tester.pumpWidget(app(LibraryScreen(services: services)));
    await settle(tester);
    expect(find.text('The voice engine closed the app'), findsOneWidget);
    expect(find.text('It was speaking "Hello." with speaker 3.'), findsOneWidget);
    expect(find.text('E/sherpa-onnx: Failed to initialize espeak-ng'), findsOneWidget);
    expect(find.text('Voice model not installed'), findsNothing);

    await tester.tap(find.text('Copy report'));
    await settle(tester);
    expect(copied.single, contains('Failed to initialize espeak-ng'));
    expect(copied.single, startsWith('It was speaking "Hello."'));
    expect(find.text('Report copied'), findsOneWidget);

    await tester.tap(find.byTooltip('Dismiss'));
    await settle(tester);
    expect(find.text('The voice engine closed the app'), findsNothing);
    expect(File('$importTarget/.engine-step').existsSync(), isFalse);
  }, modelDirectory: importTarget);

  appTest('library: a typed folder path opens the picker there', (tester) async {
    final startPaths = mockImport(tester, () => true);
    await tester.pumpWidget(app(LibraryScreen(services: services)));
    await settle(tester);

    await tester.tap(find.text('Enter folder path'));
    await settle(tester);
    await tester.enterText(
        find.byKey(const Key('modelPathField')), '/storage/emulated/0/My github/kokoro-multi-lang-v1_0');
    await tester.tap(find.text('Open'));
    await settle(tester);

    expect(startPaths, ['/storage/emulated/0/My github/kokoro-multi-lang-v1_0']);
    expect(find.text('Voice model installed'), findsOneWidget);
  }, modelDirectory: importTarget);

  appTest('add item rejects text with nothing to read', (tester) async {
    await tester.pumpWidget(app(LibraryScreen(services: services)));
    await settle(tester);
    await tester.tap(find.text('Paste'));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('markdownField')), '---\n***');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text('There is nothing to read in this text.'), findsOneWidget);
    expect(haptics.played, contains('doublePulse'));
  });

  appTest('reader: tapping a sentence jumps playback there', (tester) async {
    final id = await services.items.create('# Title\n\nAlpha sentence.\n\nBeta sentence.\n\nGamma target.');
    await tester.pumpWidget(app(ReaderScreen(services: services, itemId: id)));
    await settle(tester);
    expect(services.controller.state.value.sentenceIndex, 0);

    // Paragraphs stretch to full width, so tap on the glyphs near the start
    // rather than the box center.
    final target = find.text('Gamma target.', findRichText: true);
    await tester.tapAt(tester.getTopLeft(target) + const Offset(12, 8));
    await settle(tester);
    expect(services.controller.state.value.sentenceIndex, 3);
    expect(find.text('4 / 4'), findsOneWidget);
    expect(haptics.played, contains('lowTick'));
  });

  appTest('reader: section buttons are disabled without headings', (tester) async {
    final id = await services.items.create('Plain one. Plain two.');
    await tester.pumpWidget(app(ReaderScreen(services: services, itemId: id)));
    await settle(tester);
    final next = tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.keyboard_double_arrow_down));
    expect(next.onPressed, isNull);
    final toc = tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.toc));
    expect(toc.onPressed, isNull);
  });

  appTest('markers: save in app, list, edit one-line note, jump', (tester) async {
    final id = await services.items.create('# T\n\nFirst. Second. Third.');
    await tester.pumpWidget(app(ReaderScreen(services: services, itemId: id)));
    await settle(tester);
    await services.controller.jumpTo(2);
    await settle(tester);

    await tester.tap(find.byTooltip('Save marker'));
    await settle(tester);
    expect(find.text('Marker saved at sentence 3'), findsOneWidget);
    expect(haptics.played, contains('thud'));

    await services.controller.jumpTo(0);
    await tester.tap(find.byTooltip('Markers'));
    await settle(tester);
    expect(find.text('Second.'), findsOneWidget, reason: 'sentence preview');

    await tester.tap(find.byTooltip('Add note'));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('noteField')), 'Check this claim');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(tester);
    expect(find.textContaining('Check this claim'), findsOneWidget);
    expect((await services.markers.forItem(id)).single.note, 'Check this claim');

    await tester.tap(find.text('Second.'));
    await settle(tester);
    expect(services.controller.state.value.sentenceIndex, 2);
  });

  appTest('markers: remove one after confirming', (tester) async {
    final id = await services.items.create('# T\n\nFirst. Second. Third.');
    await services.markers.add(id, 1);
    final keep = await services.markers.add(id, 2);
    await tester.pumpWidget(app(ReaderScreen(services: services, itemId: id)));
    await settle(tester);
    await tester.tap(find.byTooltip('Markers'));
    await settle(tester);

    await tester.tap(find.byTooltip('Remove marker').first);
    await settle(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await settle(tester);
    expect(await services.markers.forItem(id), hasLength(2));

    await tester.tap(find.byTooltip('Remove marker').first);
    await settle(tester);
    expect(find.text('Remove marker at sentence 2?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await settle(tester);
    expect(find.text('First.'), findsNothing);
    expect(find.text('Second.'), findsOneWidget);
    expect((await services.markers.forItem(id)).single.id, keep.id);
  });
}
