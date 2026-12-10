import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yovia_chat/core/api.dart';
import 'package:yovia_chat/ui/invite_sheet.dart';
import 'package:yovia_chat/ui/join_screen.dart';
import 'package:yovia_chat/ui/theme.dart';

Future<void> shot(WidgetTester t, Widget w, String name) async {
  final key = GlobalKey();
  await t.binding.setSurfaceSize(const Size(360, 720));
  await t.pumpWidget(MaterialApp(
    locale: const Locale('ar'),
    theme: buildTheme(),
    home: Directionality(textDirection: TextDirection.rtl, child: RepaintBoundary(key: key, child: w)),
  ));
  await t.pump();
  await t.runAsync(() async {
    final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    File('/downloads/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

void main() {
  testWidgets('screens', (t) async {
    for (final f in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      final l = FontLoader('PlexArabic')
        ..addFont(Future.value(ByteData.sublistView(File('assets/fonts/IBMPlexSansArabic-$f.ttf').readAsBytesSync())));
      await l.load();
    }
    final c = TextEditingController(text: 'https://yoviachat.vercel.app/#/join/AbCdEfGhIjKlMnOpQrStUv');
    await shot(t, JoinView(controller: c, busy: false, error: null,
      preview: const InvitePreview(conversationId: null, title: 'جروب الشلة (تجريبي)', memberCount: 12, alreadyMember: false),
      onPaste: () {}, onLook: () {}, onJoin: () {}), 'join-preview');
    await shot(t, JoinView(controller: TextEditingController(text: 'https://yoviachat.vercel.app/#/join/xxxxxxxxxxxxxxxxxxxxxx'),
      busy: false, preview: null, error: 'الرابط ده مش شغال. اطلب رابط جديد من صاحب الجروب.',
      onPaste: () {}, onLook: () {}, onJoin: () {}), 'join-error');
    await shot(t, Scaffold(body: Align(alignment: Alignment.bottomCenter, child: Material(color: YoviaColors.surface,
      child: InviteSheet(link: 'https://yoviachat.vercel.app/#/join/AbCdEfGhIjKlMnOpQrStUv', onCopy: () {}, onReset: () {})))), 'invite-sheet');
  });
}
