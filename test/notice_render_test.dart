import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yovia_chat/ui/group_notice.dart';
import 'package:yovia_chat/ui/theme.dart';

void main() {
  testWidgets('render notices', (tester) async {
    final loader = FontLoader('PlexArabic')
      ..addFont(Future.value(ByteData.sublistView(File('assets/fonts/IBMPlexSansArabic-Regular.ttf').readAsBytesSync())));
    await loader.load();
    final key = GlobalKey();
    await tester.binding.setSurfaceSize(const Size(400, 420));
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      theme: ThemeData.dark().copyWith(scaffoldBackgroundColor: YoviaColors.bg, textTheme: ThemeData.dark().textTheme.apply(fontFamily: 'PlexArabic')),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: RepaintBoundary(
          key: key,
          child: Scaffold(
            body: Column(children: [
              const SizedBox(height: 40),
              const Text('جروب الشلة (بيانات تجريبية)', style: TextStyle(fontSize: 18)),
              const SizedBox(height: 20),
              GroupNotice(text: groupNoticeText(GroupNoticeKind.joinedViaLink, 'سارة')),
              Container(margin: const EdgeInsets.all(12), padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: YoviaColors.surface2, borderRadius: BorderRadius.circular(14)), child: const Text('أهلا يا سارة')),
              GroupNotice(text: groupNoticeText(GroupNoticeKind.left, 'علي')),
            ]),
          ),
        ),
      ),
    ));
    await tester.runAsync(() async {
      final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 2);
      final d = await img.toByteData(format: ui.ImageByteFormat.png);
      File('/downloads/group-notices.png').writeAsBytesSync(d!.buffer.asUint8List());
    });
  });
}
