import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yovia_chat/core/models.dart';
import 'package:yovia_chat/ui/conversation_screen.dart';
import 'package:yovia_chat/ui/group_info_screen.dart';
import 'package:yovia_chat/ui/new_chat_screen.dart';
import 'package:yovia_chat/ui/new_group_screen.dart';
import 'package:yovia_chat/ui/theme.dart';

Future<void> shot(WidgetTester t, Widget w, String name, {Size size = const Size(360, 640)}) async {
  final key = GlobalKey();
  await t.binding.setSurfaceSize(size);
  await t.pumpWidget(MaterialApp(
    locale: const Locale('ar'),
    theme: buildTheme(),
    home: Directionality(textDirection: TextDirection.rtl, child: RepaintBoundary(key: key, child: w)),
  ));
  await t.pump();
  await t.runAsync(() async {
    final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    File('/downloads/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
  });
}

void main() {
  test('group info parses roles, settings, caller admin flag', () {
    final i = GroupInfo.fromJson({
      'conversation': {'only_admins_post': true},
      'is_admin': false,
      'members': [
        {'user_id': 'a', 'display_name': 'منى', 'role': 'admin', 'is_admin': true},
        {'user_id': 'b', 'display_name': 'كريم', 'role': 'member', 'history_hidden': true},
      ],
    });
    expect(i.onlyAdminsPost, true);
    expect(i.closedForMe, true);
    expect(i.members.first.isAdmin, true);
    expect(i.members.last.isAdmin, false);
    expect(i.members.last.historyHidden, true);
    expect(GroupInfo.fromJson({'conversation': {}, 'is_admin': true, 'members': []}).closedForMe, false);
    expect(GroupInfo.fromJson({'conversation': {'only_admins_post': true}, 'is_admin': true, 'members': []}).closedForMe, false);
  });

  testWidgets('create form', (t) async {
    for (final f in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      final l = FontLoader('PlexArabic')
        ..addFont(Future.value(ByteData.sublistView(File('assets/fonts/IBMPlexSansArabic-$f.ttf').readAsBytesSync())));
      await l.load();
    }
    const a = User(id: 'a', displayName: 'منى (تجريبي)');
    const b = User(id: 'b', displayName: 'كريم (تجريبي)');
    const c = User(id: 'c', displayName: 'ليلى (تجريبي)');
    Widget form(bool ann, String? err) => NewGroupView(
        announcements: ann,
        title: TextEditingController(text: ann ? 'إعلانات العيلة' : 'شلة الشغل'),
        search: TextEditingController(),
        results: const [a, b, c],
        picked: {'a': a, 'c': c},
        busy: false,
        error: err,
        onSearch: (_) {}, onToggle: (_) {}, onRemove: (_) {}, onCreate: () {});
    await shot(t, form(false, null), 'form-normal');
    await shot(t, form(true, 'اختار عضو واحد على الأقل.'), 'form-announce');
  });

  testWidgets('render', (t) async {
    for (final f in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      final l = FontLoader('PlexArabic')
        ..addFont(Future.value(ByteData.sublistView(File('assets/fonts/IBMPlexSansArabic-$f.ttf').readAsBytesSync())));
      await l.load();
    }
    const members = [
      GroupMember(userId: 'a', displayName: 'منى (تجريبي)', isAdmin: true),
      GroupMember(userId: 'me', displayName: 'أنا', isAdmin: false),
      GroupMember(userId: 'b', displayName: 'كريم (تجريبي)', isAdmin: false, historyHidden: true),
    ];
    Widget view(bool admin) => Scaffold(
        appBar: AppBar(title: const Text('معلومات الجروب')),
        body: GroupInfoView(
            info: GroupInfo(onlyAdminsPost: true, isAdmin: admin, members: members),
            busy: false, myId: 'me', onToggle: (_) {}, onShare: (_) {}));
    await shot(t, view(true), 'info-admin');
    await shot(t, view(false), 'info-member');
    await shot(t, const Scaffold(body: Align(alignment: Alignment.bottomCenter, child: ClosedComposer())), 'closed-composer', size: const Size(360, 200));
    await shot(t, Scaffold(appBar: AppBar(title: const Text('محادثة جديدة')), body: Column(children: [GroupChoices(onNormal: () {}, onAnnouncements: () {})])), 'create-choices');
  });
}
