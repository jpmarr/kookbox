import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/admin/events_tab.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/protocol/protocol.dart' as pb;
import 'package:kookbox_client/skin/registry.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';
import '../support/fakes.dart';
import 'room_theme_test.dart' show number, themeEvent;

const joinSettings = ApiResponse(200, {'mode': 'rotating', 'approval': false});

void main() {
  void wide(WidgetTester tester) {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<FakeBrowser> openAdmin(
    WidgetTester tester, {
    bool live = true,
    String at = '/admin/main?section=theme',
    List<pb.LibraryTag> tags = const [],
    pb.RoomTagFilterResult? filter,
    List<pb.SavedTheme> savedThemes = const [],
    void Function(FakeBrowser)? setUp,
  }) async {
    final browser = await pumpApp(
      tester,
      at: at,
      setUp: (b) {
        b.serverOwner = true;
        setUp?.call(b);
      },
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    browser.transports.single.answer = (c) => c.hasListTags()
        ? pb.Result(listTags: pb.ListTagsResult(tags: tags))
        : c.hasListSavedThemes()
        ? pb.Result(
            listSavedThemes: pb.ListSavedThemesResult(themes: savedThemes),
          )
        : c.hasSaveTheme()
        ? pb.Result(saveTheme: pb.SaveThemeResult())
        : c.hasRenameSavedTheme()
        ? pb.Result(renameSavedTheme: pb.RenameSavedThemeResult())
        : c.hasDeleteSavedTheme()
        ? pb.Result(deleteSavedTheme: pb.DeleteSavedThemeResult())
        : c.hasGetRoomTagFilter()
        ? pb.Result(getRoomTagFilter: filter ?? pb.RoomTagFilterResult())
        : null;
    if (live) await goLive(tester, browser.transports.single);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    return browser;
  }

  FilledButton save(WidgetTester tester, String key) =>
      tester.widget<FilledButton>(find.byKey(Key(key)));

  pb.Command sentOf(FakeTransport t, bool Function(pb.Command) test) =>
      t.sent.lastWhere(test);

  Future<void> typeJson(WidgetTester tester, String json) async {
    if (find.byKey(const Key('theme-json')).evaluate().isEmpty) {
      await tester.tap(find.text('Advanced (JSON)'));
      await tester.pumpAndSettle();
    }
    await tester.enterText(find.byKey(const Key('theme-json')), json);
    await tester.pump();
  }

  testWidgets('the room menu opens the admin page for managers', (
    tester,
  ) async {
    final browser = await pumpApp(tester, setUp: (b) => b.serverOwner = true);
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    await tester.tap(find.byKey(const Key('room-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Admin ↗'));
    await tester.pumpAndSettle();
    expect(browser.opened, ['/admin/main']);
  });

  testWidgets('listeners get no entry and the page turns them away', (
    tester,
  ) async {
    final browser = await pumpApp(tester);
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    if (find.byKey(const Key('room-menu')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
    }
    expect(find.text('Admin ↗'), findsNothing);
  });

  testWidgets('the admin page turns listeners away', (tester) async {
    final browser = await pumpApp(tester, at: '/admin/main');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('admin-forbidden')), findsOneWidget);
    await tester.tap(find.byKey(const Key('admin-to-room')));
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.last);
    expect(find.byKey(const Key('admin-forbidden')), findsNothing);
  });

  testWidgets('room managers without server ownership can edit', (
    tester,
  ) async {
    final browser = await pumpApp(
      tester,
      at: '/admin/main?section=theme',
      setUp: (b) => b.member('main', ['manage_room']),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('admin-forbidden')), findsNothing);
    await goLive(tester, browser.transports.single);
  });

  testWidgets('the theme waits for the room, then loads its own overrides', (
    tester,
  ) async {
    final browser = await openAdmin(tester, live: false);
    final t = browser.transports.single;
    expect(find.byKey(const Key('theme-apply')), findsNothing);
    await goLive(tester, t);
    t.pushEvent(
      themeEvent(
        2,
        skin: 'minimal',
        tokens: {'rule.width': number(3)},
        event: 'xmas',
        room: '{"rule.width":3}',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Advanced (JSON)'));
    await tester.pumpAndSettle();
    final json = tester
        .widget<TextField>(find.byKey(const Key('theme-json')))
        .controller!
        .text;
    expect(json, contains('"rule.width": 3'));
    expect(json, isNot(contains('color.accent')));
    expect(save(tester, 'theme-apply').onPressed, isNull);
  });

  testWidgets('Save is blocked on invalid tokens and unreadable colours', (
    tester,
  ) async {
    wide(tester);
    final browser = await openAdmin(tester);
    final t = browser.transports.single;

    await typeJson(tester, '{"color.accent": "orange"}');
    expect(find.text('Fix the invalid tokens to save'), findsOneWidget);
    expect(save(tester, 'theme-apply').onPressed, isNull);

    await typeJson(
      tester,
      '{"color.balloon": "#808080", "color.onBalloon": "#808080"}',
    );
    expect(find.textContaining('contrast issue'), findsWidgets);
    expect(find.byKey(const Key('ratio-Dedications')), findsOneWidget);
    expect(save(tester, 'theme-apply').onPressed, isNull);

    await tester.tap(find.byKey(const Key('theme-preset-Sunset')));
    await tester.pump();
    expect(save(tester, 'theme-apply').onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('theme-apply')));
    await tester.pump();
    final sent = sentOf(t, (c) => c.hasUpdateRoomTheme());
    expect(sent.updateRoomTheme.skinId, defaultSkinId);
    expect(sent.updateRoomTheme.tokensJson, contains('#FF7A45'));

    t.pushResult(
      pb.Result(
        commandId: sent.id,
        error: pb.Error(
          code: pb.ErrorCode.ERROR_CODE_INVALID,
          detail: 'christmas: Dedications is 2.10:1, needs 4.5',
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('theme-server-error')), findsOneWidget);

    await tester.tap(find.byKey(const Key('theme-apply')));
    await tester.pump();
    t.pushResult(
      pb.Result(
        commandId: sentOf(t, (c) => c.hasUpdateRoomTheme()).id,
        updateRoomTheme: pb.UpdateRoomThemeResult(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Saved to the room'), findsOneWidget);
    expect(save(tester, 'theme-apply').onPressed, isNull);
  });

  group('saved themes', () {
    final cosy = pb.SavedTheme(
      name: 'Cosy',
      skinId: 'minimal',
      tokensJson: '{"rule.width":3}',
    );

    OutlinedButton saveAs(WidgetTester tester) =>
        tester.widget(find.byKey(const Key('theme-save-as')));

    testWidgets('picking one switches skin, and only Save changes the room', (
      tester,
    ) async {
      wide(tester);
      final browser = await openAdmin(tester, savedThemes: [cosy]);
      final t = browser.transports.single;
      await tester.tap(find.text('Cosy · Minimal'));
      await tester.pumpAndSettle();
      expect(find.text('Cosy'), findsOneWidget);
      expect(t.sent.where((c) => c.hasUpdateRoomTheme()), isEmpty);

      await tester.tap(find.byKey(const Key('theme-apply')));
      await tester.pump();
      final command = sentOf(t, (c) => c.hasUpdateRoomTheme());
      final sent = command.updateRoomTheme;
      expect((sent.skinId, sent.tokensJson), ('minimal', '{"rule.width":3}'));
      t.pushResult(
        pb.Result(
          commandId: command.id,
          updateRoomTheme: pb.UpdateRoomThemeResult(),
        ),
      );
      await tester.pumpAndSettle();
    });

    testWidgets('Save as names the draft, or replaces a theme of that name', (
      tester,
    ) async {
      wide(tester);
      final browser = await openAdmin(tester, savedThemes: [cosy]);
      final t = browser.transports.single;
      await tester.tap(find.byKey(const Key('theme-preset-Sunset')));
      await tester.pump();
      final lists = t.sent.where((c) => c.hasListSavedThemes()).length;
      await tester.tap(find.byKey(const Key('theme-save-as')));
      await tester.pumpAndSettle();
      expect(save(tester, 'theme-name-ok').onPressed, isNull);
      await tester.enterText(find.byKey(const Key('theme-name')), 'cosy');
      await tester.pump();
      expect(find.text('Replace'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('theme-name')), ' Dusk ');
      await tester.pump();
      expect(find.text('Replace'), findsNothing);
      await tester.tap(find.byKey(const Key('theme-name-ok')));
      await tester.pumpAndSettle();

      final sent = sentOf(t, (c) => c.hasSaveTheme()).saveTheme.theme;
      expect((sent.name, sent.skinId), ('Dusk', defaultSkinId));
      expect(sent.tokensJson, contains('#FF7A45'));
      expect(find.text('Saved as Dusk'), findsOneWidget);
      expect(t.sent.where((c) => c.hasListSavedThemes()).length, lists + 1);
      expect(save(tester, 'theme-apply').onPressed, isNotNull);
    });

    testWidgets('Save as offers Replace with the chips scrolled away', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await openAdmin(tester, savedThemes: [cosy]);
      final chip = find.byKey(const Key('saved-theme-Cosy'));
      expect(chip, findsOneWidget);
      await tester.drag(
        find.byKey(const Key('preview-strip')),
        const Offset(0, -3000),
      );
      await tester.pumpAndSettle();
      expect(chip, findsNothing);
      await tester.tap(find.byKey(const Key('theme-save-as')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('theme-name')), 'Cosy');
      await tester.pump();
      expect(find.text('Replace'), findsOneWidget);
    });

    testWidgets('Save as needs a valid draft, not an edited one', (
      tester,
    ) async {
      wide(tester);
      await openAdmin(tester);
      expect(saveAs(tester).onPressed, isNotNull);
      await typeJson(
        tester,
        '{"color.balloon": "#808080", "color.onBalloon": "#808080"}',
      );
      expect(saveAs(tester).onPressed, isNull);
    });

    testWidgets('one can be renamed to a free name or deleted', (tester) async {
      wide(tester);
      final browser = await openAdmin(
        tester,
        savedThemes: [
          cosy,
          pb.SavedTheme(name: 'Dusk', skinId: defaultSkinId, tokensJson: '{}'),
        ],
      );
      final t = browser.transports.single;
      Future<void> manage() async {
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('saved-theme-Cosy')),
            matching: find.byIcon(Icons.more_vert),
          ),
        );
        await tester.pumpAndSettle();
      }

      await manage();
      await tester.enterText(find.byKey(const Key('theme-name')), 'dusk');
      await tester.pump();
      expect(find.text('Another theme has this name'), findsOneWidget);
      expect(save(tester, 'theme-name-ok').onPressed, isNull);
      await tester.enterText(find.byKey(const Key('theme-name')), 'Snug');
      await tester.pump();
      await tester.tap(find.byKey(const Key('theme-name-ok')));
      await tester.pumpAndSettle();
      final renamed = sentOf(t, (c) => c.hasRenameSavedTheme());
      expect(renamed.renameSavedTheme.from, 'Cosy');
      expect(renamed.renameSavedTheme.to, 'Snug');

      await manage();
      await tester.tap(find.byKey(const Key('theme-name-delete')));
      await tester.pumpAndSettle();
      expect(
        sentOf(t, (c) => c.hasDeleteSavedTheme()).deleteSavedTheme.name,
        'Cosy',
      );
    });

    testWidgets('a failed list offers Retry', (tester) async {
      wide(tester);
      final browser = await openAdmin(tester, live: false);
      final t = browser.transports.single;
      final answer = t.answer!;
      t.answer = (c) => c.hasListSavedThemes()
          ? pb.Result(error: pb.Error(code: pb.ErrorCode.ERROR_CODE_INTERNAL))
          : answer(c);
      await goLive(tester, t);
      await tester.pump(const Duration(seconds: 1));
      expect(saveAs(tester).onPressed, isNull);
      t.answer = (c) => c.hasListSavedThemes()
          ? pb.Result(listSavedThemes: pb.ListSavedThemesResult(themes: [cosy]))
          : answer(c);
      await tester.tap(find.byKey(const Key('saved-themes-retry')));
      await tester.pumpAndSettle();
      expect(find.text('Cosy · Minimal'), findsOneWidget);
      expect(find.byKey(const Key('saved-themes-retry')), findsNothing);
    });
  });

  testWidgets('a half-typed colour or broken JSON blocks Save', (tester) async {
    wide(tester);
    await openAdmin(tester);
    await tester.tap(find.byKey(const Key('theme-preset-Sunset')));
    await tester.pump();
    expect(save(tester, 'theme-apply').onPressed, isNotNull);

    await typeJson(tester, '{"color.accent": ');
    expect(find.text('Fix the JSON to save'), findsOneWidget);
    expect(save(tester, 'theme-apply').onPressed, isNull);
    await typeJson(tester, '{"color.accent": "#FF7A45"}');
    expect(save(tester, 'theme-apply').onPressed, isNotNull);

    final hex = find.descendant(
      of: find.byKey(const Key('hex-color.accent')),
      matching: find.byType(TextField),
    );
    await tester.enterText(hex, '#FFAA3');
    await tester.pump();
    expect(find.text('Finish typing the colour to save'), findsOneWidget);
    expect(save(tester, 'theme-apply').onPressed, isNull);
    await tester.enterText(hex, '#FFAA33');
    await tester.pump();
    expect(save(tester, 'theme-apply').onPressed, isNotNull);
  });

  testWidgets('switching room with an unsaved theme asks first', (
    tester,
  ) async {
    final browser = await openAdmin(
      tester,
      setUp: (b) => b
        ..member('main', ['manage_room'])
        ..member('party', ['manage_room']),
    );
    await tester.tap(find.byKey(const Key('theme-preset-Sunset')));
    await tester.pump();
    Future<void> switchToParty() async {
      await tester.tap(find.byKey(const Key('admin-room-switcher')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('admin-room-party')).last);
      await tester.pumpAndSettle();
    }

    await switchToParty();
    expect(find.text('Discard unsaved changes?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('main'), findsOneWidget);

    await switchToParty();
    await tester.tap(find.byKey(const Key('admin-discard')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('party'), findsOneWidget);
    expect(find.byKey(const Key('admin-menu')), findsOneWidget);
    await goLive(tester, browser.transports.last, room: 'party');
  });

  testWidgets('the menu groups sections and keeps drafts across them', (
    tester,
  ) async {
    wide(tester);
    final browser = await openAdmin(tester);
    expect(find.text('ROOM'), findsOneWidget);
    expect(find.text('SERVER'), findsOneWidget);
    await tester.tap(find.byKey(const Key('theme-preset-Sunset')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('admin-section-filler')));
    await tester.pumpAndSettle();
    expect(find.text('Discard unsaved changes?'), findsNothing);
    expect(find.byKey(const Key('filler-tab')), findsOneWidget);

    await tester.tap(find.byKey(const Key('admin-section-theme')));
    await tester.pumpAndSettle();
    expect(save(tester, 'theme-apply').onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('admin-open-room')));
    expect(browser.opened, ['/room/main']);
  });

  testWidgets('a phone gets the menu as a drawer', (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await openAdmin(tester);
    expect(find.byKey(const Key('admin-menu')), findsNothing);
    await tester.tap(find.byKey(const Key('admin-menu-open')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin-section-filler')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('admin-menu')), findsNothing);
    expect(find.byKey(const Key('filler-tab')), findsOneWidget);
    expect(find.text('Filler'), findsOneWidget);
  });

  testWidgets('sound cues pick from a list and preview the pick', (
    tester,
  ) async {
    wide(tester);
    final browser = await openAdmin(tester);
    final choice = find.byKey(const Key('choice-sound.event'));
    await tester.dragUntilVisible(
      choice,
      find.byType(Scrollable).first,
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(find.text('Event starts'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('preview-sound.event')))
          .onPressed,
      isNull,
    );
    await tester.tap(choice);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sleigh bell').last);
    await tester.pumpAndSettle();
    final preview = browser.otherAudio['kookbox-cue-preview']!;
    expect(preview.played, ['assets/assets/sounds/sleigh-bell.wav']);
    expect(preview.volumes, [.6]);
    expect(save(tester, 'theme-apply').onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('preview-sound.event')));
    await tester.pump();
    expect(preview.played, hasLength(2));
  });
  group('tags', () {
    Future<void> answerOk(WidgetTester tester, FakeTransport t) async {
      t.pushResult(pb.Result(commandId: t.sent.last.id));
      await tester.pumpAndSettle();
    }

    final tags = [
      pb.LibraryTag(name: 'christmas', seasonal: true, tracks: 3),
      pb.LibraryTag(name: 'party', tracks: 1),
    ];

    Future<FakeTransport> openTags(WidgetTester tester) async {
      wide(tester);
      final browser = await openAdmin(
        tester,
        at: '/admin/main?section=tags',
        tags: tags,
      );
      await tester.pumpAndSettle();
      return browser.transports.single;
    }

    testWidgets('lists the tags with counts and the seasonal flag', (
      tester,
    ) async {
      await openTags(tester);
      expect(find.byKey(const Key('tag-row-christmas')), findsOneWidget);
      expect(find.text('3 tracks'), findsOneWidget);
      expect(find.text('1 track'), findsOneWidget);
      expect(find.text('seasonal'), findsOneWidget);
    });

    testWidgets('creates a seasonal tag from typed text', (tester) async {
      final t = await openTags(tester);
      await tester.tap(find.byKey(const Key('tag-create')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('tag-name')), 'Party');
      await tester.pump();
      expect(find.text('party already exists'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('tag-name')), 'Road Trip');
      await tester.pump();
      expect(find.text('Saved as road-trip'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tag-name-seasonal')));
      await tester.tap(find.byKey(const Key('tag-name-ok')));
      await tester.pumpAndSettle();
      final create = t.sent.last.createTag;
      expect(create.name, 'road-trip');
      expect(create.seasonal, isTrue);
      await answerOk(tester, t);
      expect(t.sent.last.hasListTags(), isTrue);
    });

    testWidgets('renaming onto another tag merges', (tester) async {
      final t = await openTags(tester);
      await tester.tap(find.byKey(const Key('tag-rename-party')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('tag-name')), 'christmas');
      await tester.pump();
      expect(
        find.textContaining('Merges into the existing christmas'),
        findsOneWidget,
      );
      await tester.tap(find.text('Merge'));
      await tester.pumpAndSettle();
      expect(t.sent.last.renameTag.from, 'party');
      expect(t.sent.last.renameTag.to, 'christmas');
      await answerOk(tester, t);
    });

    testWidgets('the seasonal switch and delete send their commands', (
      tester,
    ) async {
      final t = await openTags(tester);
      await tester.tap(find.byKey(const Key('tag-seasonal-party')));
      await tester.pump();
      expect(t.sent.last.setTagSeasonal.name, 'party');
      expect(t.sent.last.setTagSeasonal.seasonal, isTrue);
      await answerOk(tester, t);

      await tester.tap(find.byKey(const Key('tag-delete-christmas')));
      await tester.pumpAndSettle();
      expect(find.textContaining('3 tracks lose the tag'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tag-delete-confirm')));
      await tester.pumpAndSettle();
      expect(t.sent.last.deleteTag.name, 'christmas');
      await answerOk(tester, t);
    });

    testWidgets('a failed write explains itself', (tester) async {
      final t = await openTags(tester);
      await tester.tap(find.byKey(const Key('tag-seasonal-party')));
      await tester.pump();
      t.pushResult(
        pb.Result(
          commandId: t.sent.last.id,
          error: pb.Error(
            code: pb.ErrorCode.ERROR_CODE_INVALID,
            detail: 'no such tag',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Could not change party: no such tag'), findsOneWidget);
    });

    testWidgets('refetches when the room says tags changed', (tester) async {
      final t = await openTags(tester);
      final before = t.sent.where((c) => c.hasListTags()).length;
      t.pushEvent(pb.Event(roomId: 'main', tagsChanged: pb.TagsChanged()));
      await tester.pumpAndSettle();
      expect(t.sent.where((c) => c.hasListTags()).length, before + 1);
    });

    testWidgets('room managers who do not own the server get no Tags tab', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        at: '/admin/main?tab=tags',
        setUp: (b) => b
          ..member('main', ['manage_room'])
          ..on('GET /api/rooms/main/join-settings', (_) => joinSettings),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      browser.transports.single.answer = answerEvents;
      await goLive(tester, browser.transports.single);
      await tester.pump();
      expect(find.text('Library tags'), findsNothing);
      expect(find.text('SERVER'), findsNothing);
      expect(find.byKey(const Key('join-mode')), findsOneWidget);
    });
  });

  group('general & joining', () {
    Future<FakeBrowser> openGeneral(
      WidgetTester tester, {
      ApiResponse put = const ApiResponse(204),
    }) async {
      final browser = await pumpApp(
        tester,
        at: '/admin/main',
        setUp: (b) => b
          ..member('main', ['manage_room'])
          ..on('GET /api/rooms/main/join-settings', (_) => joinSettings)
          ..on('PUT /api/rooms/main/join-settings', (_) => put)
          ..on(
            'POST /api/rooms/main/stream-key',
            (_) => const ApiResponse(200, {
              'key': 'abc123',
              'url': 'http://kookbox.lan:8080/rooms/main/stream.mp3?k=abc123',
            }),
          ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      browser.transports.single.answer = answerEvents;
      await goLive(tester, browser.transports.single);
      await tester.pumpAndSettle();
      return browser;
    }

    testWidgets('is the default section and saves the join settings', (
      tester,
    ) async {
      wide(tester);
      final browser = await openGeneral(tester);
      expect(
        tester
            .widget<ListTile>(find.byKey(const Key('admin-section-general')))
            .selected,
        isTrue,
      );
      await tester.tap(find.text('Frozen'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('join-approval')));
      await tester.pumpAndSettle();
      expect(browser.bodies['PUT /api/rooms/main/join-settings'], [
        {'mode': 'frozen'},
        {'approval': true},
      ]);
      expect(
        find.text('The code stays the same for up to a day.'),
        findsOneWidget,
      );
    });

    testWidgets('a failed join settings save reverts', (tester) async {
      wide(tester);
      await openGeneral(
        tester,
        put: const ApiResponse(403, {'error': 'forbidden'}),
      );
      await tester.tap(find.text('Hidden'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('join-settings-error')), findsOneWidget);
      expect(
        find.text('The code changes every couple of minutes.'),
        findsOneWidget,
      );
    });

    testWidgets('picking a time zone sets it and shows server errors', (
      tester,
    ) async {
      wide(tester);
      final browser = await openGeneral(tester);
      final t = browser.transports.single;
      expect(
        find.text('Currently: server time (GMT, UTC+00:00)'),
        findsOneWidget,
      );
      Future<void> pick(String zone) async {
        await tester.tap(find.byType(DropdownMenu<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text(zone).last);
        await tester.pumpAndSettle();
      }

      await pick('America/New_York');
      final c = t.sent.lastWhere((c) => c.hasSetRoomTimeZone());
      expect(c.setRoomTimeZone.timeZone, 'America/New_York');
      t.pushResult(
        pb.Result(
          commandId: c.id,
          error: pb.Error(
            code: pb.ErrorCode.ERROR_CODE_INVALID,
            detail: 'unknown time zone',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Saving failed: unknown time zone'), findsOneWidget);

      t.answer = (c) => c.hasSetRoomTimeZone()
          ? pb.Result(setRoomTimeZone: pb.SetRoomTimeZoneResult())
          : c.hasListRoomEvents()
          ? pb.Result(
              listRoomEvents: pb.ListRoomEventsResult(
                timeZone: 'Europe/London',
              ),
            )
          : null;
      await pick('Europe/London');
      expect(find.text('Currently: Europe/London'), findsOneWidget);
      expect(find.byKey(const Key('time-zone-error')), findsNothing);
    });

    testWidgets('a new stream link is shown once made', (tester) async {
      wide(tester);
      final browser = await openGeneral(tester);
      await tester.tap(find.byKey(const Key('stream-link-new')));
      await tester.pumpAndSettle();
      expect(browser.count('POST /api/rooms/main/stream-key'), 1);
      expect(
        tester
            .widget<SelectableText>(find.byKey(const Key('stream-link-url')))
            .data,
        'http://kookbox.lan:8080/rooms/main/stream.mp3?k=abc123',
      );
    });
  });

  group('server', () {
    const sources = ApiResponse(200, {
      'sources': [
        {
          'id': 'local',
          'label': 'Local files',
          'status': 'configured',
          'detail': '/music',
        },
        {
          'id': 'subsonic:home',
          'label': 'home',
          'status': 'unavailable',
          'detail': 'connection refused',
        },
        {'id': 'spotify', 'label': 'Spotify', 'status': 'ready', 'detail': ''},
      ],
    });

    testWidgets('Rooms lists the rooms and switches the console', (
      tester,
    ) async {
      wide(tester);
      final browser = await openAdmin(
        tester,
        at: '/admin/main?section=rooms',
        setUp: (b) => b
          ..member('main', ['manage_room'])
          ..member('party', ['manage_room']),
      );
      expect(find.byKey(const Key('admin-rooms-main')), findsOneWidget);
      expect(find.byKey(const Key('admin-rooms-manage-main')), findsNothing);
      await tester.tap(find.byKey(const Key('admin-rooms-open-party')));
      expect(browser.opened, ['/room/party']);

      await tester.tap(find.byKey(const Key('admin-rooms-manage-party')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const Key('admin-rooms-manage-main')), findsOneWidget);
      expect(find.byKey(const Key('admin-rooms-manage-party')), findsNothing);
      await goLive(tester, browser.transports.last, room: 'party');
    });

    testWidgets('Music sources shows each source and its status', (
      tester,
    ) async {
      wide(tester);
      var answer = sources;
      final browser = await openAdmin(
        tester,
        at: '/admin/main?section=sources',
        setUp: (b) => b.on('GET /api/sources', (_) => answer),
      );
      await tester.pumpAndSettle();
      expect(find.text('Configured'), findsOneWidget);
      expect(find.text('connection refused'), findsOneWidget);
      expect(find.text('Unavailable'), findsOneWidget);
      expect(find.text('Ready'), findsOneWidget);
      expect(browser.count('GET /api/sources'), 1);

      answer = const ApiResponse(500, {'error': 'something went wrong'});
      await tester.tap(find.byKey(const Key('admin-sources-refresh')));
      await tester.pumpAndSettle();
      expect(browser.count('GET /api/sources'), 2);
      expect(find.byKey(const Key('admin-sources-error')), findsOneWidget);
    });

    testWidgets('room managers who do not own the server get neither', (
      tester,
    ) async {
      wide(tester);
      final browser = await pumpApp(
        tester,
        at: '/admin/main?section=sources',
        setUp: (b) => b
          ..member('main', ['manage_room'])
          ..on('GET /api/rooms/main/join-settings', (_) => joinSettings),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      browser.transports.single.answer = answerEvents;
      await goLive(tester, browser.transports.single);
      await tester.pump();
      expect(find.byKey(const Key('admin-section-rooms')), findsNothing);
      expect(find.byKey(const Key('admin-section-sources')), findsNothing);
      expect(find.byKey(const Key('admin-section-speaker')), findsNothing);
      expect(browser.count('GET /api/sources'), 0);
    });
  });

  group('filler', () {
    final tags = [
      pb.LibraryTag(name: 'christmas', seasonal: true, tracks: 3),
      pb.LibraryTag(name: 'kids', tracks: 4),
      pb.LibraryTag(name: 'loud', tracks: 2),
    ];

    Future<FakeTransport> openFiller(
      WidgetTester tester, {
      pb.RoomTagFilterResult? filter,
    }) async {
      wide(tester);
      final browser = await openAdmin(
        tester,
        at: '/admin/main?tab=filler',
        tags: tags,
        filter: filter,
      );
      await tester.pumpAndSettle();
      return browser.transports.single;
    }

    Future<void> add(WidgetTester tester, String list, String tag) async {
      await tester.tap(find.byKey(Key('filler-$list-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('filler-$list-add-$tag')));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the saved filter and how many tracks match', (
      tester,
    ) async {
      await openFiller(
        tester,
        filter: pb.RoomTagFilterResult(
          only: ['kids'],
          never: ['loud'],
          matching: 4,
        ),
      );
      expect(find.byKey(const Key('filler-only-kids')), findsOneWidget);
      expect(find.byKey(const Key('filler-never-loud')), findsOneWidget);
      expect(find.text('4 tracks match right now'), findsOneWidget);
      expect(save(tester, 'filler-save').onPressed, isNull);
    });

    testWidgets('a tag goes in one list, and Save sends both lists', (
      tester,
    ) async {
      final t = await openFiller(
        tester,
        filter: pb.RoomTagFilterResult(matching: 9),
      );
      await add(tester, 'only', 'kids');
      await add(tester, 'never', 'loud');
      await tester.tap(find.byKey(const Key('filler-only-add')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('filler-only-add-loud')), findsNothing);
      expect(
        find.byKey(const Key('filler-only-add-christmas')),
        findsOneWidget,
      );
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
      expect(find.text('Save to see how many tracks match'), findsOneWidget);
      await tester.tap(find.byKey(const Key('filler-save')));
      await tester.pump();
      final set = t.sent.last.setRoomTagFilter;
      expect(set.only, ['kids']);
      expect(set.never, ['loud']);
      t.pushResult(
        pb.Result(
          commandId: t.sent.last.id,
          setRoomTagFilter: pb.RoomTagFilterResult(
            only: ['kids'],
            never: ['loud'],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Nothing matches: the room plays only requests'),
        findsOneWidget,
      );
      expect(save(tester, 'filler-save').onPressed, isNull);
    });

    testWidgets('Revert drops the draft and a refused save explains', (
      tester,
    ) async {
      final t = await openFiller(
        tester,
        filter: pb.RoomTagFilterResult(only: ['kids'], matching: 4),
      );
      tester
          .widget<InputChip>(find.byKey(const Key('filler-only-kids')))
          .onDeleted!();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('filler-only-kids')), findsNothing);
      await tester.tap(find.byKey(const Key('filler-revert')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('filler-only-kids')), findsOneWidget);

      await add(tester, 'never', 'loud');
      await tester.tap(find.byKey(const Key('filler-save')));
      await tester.pump();
      t.pushResult(
        pb.Result(
          commandId: t.sent.last.id,
          error: pb.Error(
            code: pb.ErrorCode.ERROR_CODE_INVALID,
            detail: 'there is no library tag loud',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Could not save the filler tags: there is no library tag loud',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('filler-never-loud')), findsOneWidget);
    });

    testWidgets('a failed tag list says so and retries', (tester) async {
      wide(tester);
      final browser = await openAdmin(
        tester,
        at: '/admin/main?tab=filler',
        filter: pb.RoomTagFilterResult(matching: 2),
      );
      final t = browser.transports.single;
      t.answer = (c) => c.hasListTags()
          ? pb.Result(
              error: pb.Error(
                code: pb.ErrorCode.ERROR_CODE_UNAVAILABLE,
                detail: 'down',
              ),
            )
          : c.hasGetRoomTagFilter()
          ? pb.Result(getRoomTagFilter: pb.RoomTagFilterResult(matching: 2))
          : null;
      t.pushEvent(pb.Event(roomId: 'main', tagsChanged: pb.TagsChanged()));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('filler-tags-failed')), findsOneWidget);
      t.answer = (c) => c.hasListTags()
          ? pb.Result(listTags: pb.ListTagsResult(tags: tags))
          : null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('filler-tags-failed')), findsNothing);
    });

    testWidgets('refetches on tag and event changes, keeping a draft', (
      tester,
    ) async {
      final t = await openFiller(
        tester,
        filter: pb.RoomTagFilterResult(matching: 9),
      );
      await add(tester, 'only', 'kids');
      final before = t.sent.where((c) => c.hasGetRoomTagFilter()).length;
      t.pushEvent(
        pb.Event(roomId: 'main', roomEventsChanged: pb.RoomEventsChanged()),
      );
      await tester.pumpAndSettle();
      t.pushEvent(pb.Event(roomId: 'main', tagsChanged: pb.TagsChanged()));
      await tester.pumpAndSettle();
      t.pushEvent(
        pb.Event(
          roomId: 'main',
          unbanned: pb.Unbanned(target: pb.BanTarget(userId: 'amy')),
        ),
      );
      await tester.pumpAndSettle();
      t.pushEvent(
        pb.Event(
          roomId: 'main',
          unbanned: pb.Unbanned(
            target: pb.BanTarget(
              track: pb.TrackRef(source: 'local', id: '1'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(t.sent.where((c) => c.hasGetRoomTagFilter()).length, before + 3);
      expect(find.byKey(const Key('filler-only-kids')), findsOneWidget);
    });
  });

  group('events', () {
    pb.RoomEvent christmas() => pb.RoomEvent(
      id: 'christmas',
      name: 'Christmas',
      priority: 10,
      enabled: true,
      patchJson: '{"color.accent":"#FFD54A"}',
      fx: ['snow'],
      yearly: pb.YearlyWindow(
        start: pb.MonthDay(month: 12, day: 1),
        end: pb.MonthDay(month: 12, day: 26),
      ),
    );

    pb.RoomEvent party() => pb.RoomEvent(
      id: 'party',
      name: 'Party',
      priority: 20,
      enabled: true,
      patchJson: '{"color.accent":"#66CCFF"}',
      once: pb.EventSpan(
        startsLocal: '2030-12-18T20:00',
        endsLocal: '2030-12-19T02:00',
      ),
    );

    Future<FakeTransport> openEvents(
      WidgetTester tester,
      List<pb.RoomEvent> events, {
      List<String> active = const [],
    }) async {
      wide(tester);
      final browser = await openAdmin(tester, at: '/admin/main?tab=events');
      final t = browser.transports.single;
      await answerList(tester, t, events, active: active);
      return t;
    }

    testWidgets('lists events by phase with overlap notes', (tester) async {
      await openEvents(tester, [christmas(), party()], active: ['christmas']);
      expect(find.byKey(const Key('event-christmas')), findsOneWidget);
      expect(find.text('ACTIVE NOW'), findsOneWidget);
      expect(find.text('Times are in Europe/London'), findsOneWidget);
      expect(
        find.textContaining('Every year · 1 Dec → 26 Dec'),
        findsOneWidget,
      );
      expect(find.text('Overridden by Party for accent'), findsOneWidget);
      expect(
        find.text('Wins over Christmas while both are on'),
        findsOneWidget,
      );
    });

    test('an event says when another one decides the music tags', () {
      final low = christmas()..onlyTags.add('christmas');
      final high = party()
        ..patchJson = ''
        ..neverTags.add('slow');
      final now = DateTime.utc(2026, 12, 1);
      expect(overlapNotes(low, [low, high], now), [
        ('Overridden by Party for music tags', false),
      ]);
      low.onlyTags.clear();
      expect(overlapNotes(low, [low, high], now), [
        ('Runs alongside Party', false),
      ]);
    });

    testWidgets('limits music by tag, and the library once a tag is picked', (
      tester,
    ) async {
      wide(tester);
      final browser = await openAdmin(
        tester,
        at: '/admin/main?tab=events',
        tags: [
          pb.LibraryTag(name: 'christmas', seasonal: true, tracks: 3),
          pb.LibraryTag(name: 'loud', tracks: 2),
        ],
      );
      final t = browser.transports.single;
      await answerList(tester, t, [party()]);
      await tester.tap(find.byKey(const Key('event-edit-party')));
      await tester.pumpAndSettle();
      Switch limit() => tester.widget(
        find.byKey(const Key('event-limit-library'), skipOffstage: false),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('event-search-only')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(limit().onChanged, isNull);
      await tester.ensureVisible(find.byKey(const Key('event-only-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('event-only-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('event-only-add-christmas')));
      await tester.pumpAndSettle();
      limit().onChanged!(true);
      await tester.pump();
      tester
          .widget<Switch>(find.byKey(const Key('event-search-only')))
          .onChanged!(true);
      await tester.pump();
      await tester.tap(find.byKey(const Key('event-save')));
      await tester.pump();
      final e = sentOf(t, (c) => c.hasPutRoomEvent()).putRoomEvent.event;
      expect(e.onlyTags, ['christmas']);
      expect(e.neverTags, isEmpty);
      expect(e.limitLibrary, isTrue);
      expect(e.librarySearchOnly, isTrue);
      expect(e.patchJson, '{"color.accent":"#66CCFF"}');
      await finishPut(tester, t);
    });

    testWidgets('refetches when the room says events changed', (tester) async {
      final t = await openEvents(tester, [christmas()]);
      final before = t.sent.where((c) => c.hasListRoomEvents()).length;
      t.pushEvent(
        pb.Event(roomId: 'main', roomEventsChanged: pb.RoomEventsChanged()),
      );
      await tester.pump();
      await tester.pump();
      expect(t.sent.where((c) => c.hasListRoomEvents()).length, before + 1);
      await answerList(tester, t, [christmas(), party()]);
      expect(find.byKey(const Key('event-party')), findsOneWidget);
    });

    testWidgets('a new yearly event sends a full record', (tester) async {
      final t = await openEvents(tester, [christmas()]);
      await tester.tap(find.byKey(const Key('event-new')));
      await tester.pumpAndSettle();
      expect(save(tester, 'event-save').onPressed, isNull);

      await tester.enterText(
        find.byKey(const Key('event-name')),
        'New Year Eve!',
      );
      await tester.pump();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('event-id')))
            .controller!
            .text,
        'new-year-eve',
      );
      await tester.tap(find.text('Every year'));
      await tester.pump();
      await tester.tap(find.byKey(const Key('event-priority-up')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('fx-glow')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('event-tags')), 'party, nye');
      await tester.pump();

      await tester.tap(find.byKey(const Key('event-save')));
      await tester.pump();
      final e = sentOf(t, (c) => c.hasPutRoomEvent()).putRoomEvent.event;
      expect(e.id, 'new-year-eve');
      expect(e.name, 'New Year Eve!');
      expect(e.priority, 11);
      expect(e.enabled, isTrue);
      expect(e.fx, ['glow']);
      expect(e.seasonTags, ['party', 'nye']);
      expect(e.hasYearly(), isTrue);
      expect(e.yearly.start.month, 12);
      expect(e.patchJson, isEmpty);
      await finishPut(tester, t);
    });

    testWidgets('editing keeps hidden fields and blocks unreadable patches', (
      tester,
    ) async {
      final t = await openEvents(tester, [
        christmas()
          ..seasonTags.add('xmas')
          ..seasonShare = 40,
        party(),
      ]);
      await tester.tap(find.byKey(const Key('event-edit-party')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byKey(const Key('event-id'))).enabled,
        isFalse,
      );
      expect(save(tester, 'event-save').onPressed, isNull);

      await tester.tap(find.byKey(const Key('event-priority-down')));
      await tester.pump();
      expect(save(tester, 'event-save').onPressed, isNotNull);
      await tester.tap(find.byKey(const Key('event-save')));
      await tester.pump();
      final e = sentOf(t, (c) => c.hasPutRoomEvent()).putRoomEvent.event;
      expect(e.id, 'party');
      expect(e.priority, 19);
      expect(e.patchJson, '{"color.accent":"#66CCFF"}');
      expect(e.once.startsLocal, party().once.startsLocal);
      expect(e.once.endsLocal, party().once.endsLocal);
      await finishPut(tester, t);
    });

    testWidgets(
      'a patch that fails alongside an overlapping event is blocked',
      (tester) async {
        await openEvents(tester, [
          christmas()
            ..patchJson =
                '{"color.balloon":"#202020","color.onBalloon":"#FFFFFF"}',
          party()..patchJson = '{"color.onBalloon":"#101010"}',
        ]);
        await tester.tap(find.byKey(const Key('event-edit-party')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('event-priority-down')));
        await tester.pump();
        expect(
          find.text(
            'Unreadable alongside Christmas: fix 1 contrast issue to save',
          ),
          findsOneWidget,
        );
        expect(save(tester, 'event-save').onPressed, isNull);

        await tester.tap(find.byKey(const Key('event-enabled')));
        await tester.pump();
        expect(save(tester, 'event-save').onPressed, isNotNull);
        expect(find.text('1 already failing'), findsOneWidget);
      },
    );

    testWidgets('new events refuse to replace, edits keep exact instants', (
      tester,
    ) async {
      final exact = pb.RoomEvent(
        id: 'exact',
        name: 'Exact',
        enabled: true,
        once: pb.EventSpan(
          startsAtUnixMs: Int64(1797600000123),
          endsAtUnixMs: Int64(1797603600456),
          startsLocal: '2026-12-18T12:40',
          endsLocal: '2026-12-18T13:40',
        ),
      );
      final t = await openEvents(tester, [exact]);
      await tester.tap(find.byKey(const Key('event-edit-exact')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('event-priority-up')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('event-save')));
      await tester.pump();
      final put = sentOf(t, (c) => c.hasPutRoomEvent()).putRoomEvent;
      expect(put.createOnly, isFalse);
      expect(put.event.once.startsAtUnixMs, Int64(1797600000123));
      expect(put.event.once.startsLocal, isEmpty);
      await finishPut(tester, t, [exact]);

      await tester.tap(find.byKey(const Key('event-new')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('event-name')), 'Exact');
      await tester.pump();
      expect(find.text('Another event already uses this id'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('event-name')), 'Other');
      await tester.pump();
      await tester.tap(find.byKey(const Key('event-save')));
      await tester.pump();
      expect(
        sentOf(t, (c) => c.hasPutRoomEvent()).putRoomEvent.createOnly,
        isTrue,
      );
      await finishPut(tester, t);
    });

    testWidgets('the form fits a phone', (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final browser = await openAdmin(tester, at: '/admin/main?tab=events');
      final t = browser.transports.single;
      await answerList(tester, t, [christmas()]);
      await tester.tap(find.byKey(const Key('event-new')));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        find.byKey(const Key('slider-radius.tile')),
        find.byType(Scrollable).last,
        const Offset(0, -300),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('delete asks first and sends DeleteRoomEvent', (tester) async {
      final t = await openEvents(tester, [christmas()]);
      await tester.tap(find.byKey(const Key('event-edit-christmas')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('event-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('event-delete-confirm')));
      await tester.pump();
      final c = sentOf(t, (c) => c.hasDeleteRoomEvent());
      expect(c.deleteRoomEvent.id, 'christmas');
      t.pushResult(
        pb.Result(commandId: c.id, deleteRoomEvent: pb.DeleteRoomEventResult()),
      );
      await answerList(tester, t, const []);
      expect(find.byKey(const Key('event-delete')), findsNothing);
      expect(find.byKey(const Key('event-christmas')), findsNothing);
    });
  });
}

pb.Result? answerEvents(pb.Command c) => c.hasListRoomEvents()
    ? pb.Result(
        listRoomEvents: pb.ListRoomEventsResult(
          timeZone: 'server time (GMT, UTC+00:00)',
        ),
      )
    : null;

Future<void> answerList(
  WidgetTester tester,
  FakeTransport t,
  List<pb.RoomEvent> events, {
  List<String> active = const [],
}) async {
  await tester.pump();
  final list = t.sent.lastWhere((c) => c.hasListRoomEvents());
  t.pushResult(
    pb.Result(
      commandId: list.id,
      listRoomEvents: pb.ListRoomEventsResult(
        events: events,
        activeIds: active,
        timeZone: 'Europe/London',
        nowLocal: '2030-12-18T12:00',
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> finishPut(
  WidgetTester tester,
  FakeTransport t, [
  List<pb.RoomEvent> after = const [],
]) async {
  t.pushResult(
    pb.Result(
      commandId: t.sent.lastWhere((c) => c.hasPutRoomEvent()).id,
      putRoomEvent: pb.PutRoomEventResult(),
    ),
  );
  await answerList(tester, t, after);
  expect(find.byKey(const Key('event-save')), findsNothing);
}
