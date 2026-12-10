import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../core/api.dart';
import 'conversation_screen.dart';
import 'theme.dart';

/// Join a group by pasting its invite link. The code is only used for the two
/// calls below and is never logged or sent anywhere else.
class JoinScreen extends StatefulWidget {
  const JoinScreen({super.key, this.initialLink});
  final String? initialLink;

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  final _ctrl = TextEditingController();
  InvitePreview? _preview;
  String? _code;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialLink != null) {
      _ctrl.text = widget.initialLink!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _look());
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text == null) return;
    _ctrl.text = data!.text!;
    await _look();
  }

  String _message(ApiException e) {
    if (e.code == 'invite_invalid' || e.status == 404) return 'الرابط ده مش شغال. اطلب رابط جديد من صاحب الجروب.';
    if (e.code == 'blocked' || e.status == 403) return 'مش مسموح لك تنضم للجروب ده.';
    return e.message;
  }

  Future<void> _look() async {
    final code = inviteCodeFrom(_ctrl.text);
    if (code == null) {
      setState(() {
        _preview = null;
        _code = null;
        _error = 'اللينك مش مظبوط. الصق لينك الدعوة كامل.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final p = await AppScope.of(context).api.invitePreview(code);
      if (!mounted) return;
      setState(() {
        _preview = p;
        _code = code;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _preview = null;
        _error = _message(e);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _join() async {
    final code = _code;
    if (code == null) return;
    final state = AppScope.of(context);
    setState(() => _busy = true);
    try {
      final id = await state.api.joinInvite(code);
      await state.refreshChats(quiet: true);
      if (!mounted) return;
      if (id.isEmpty) {
        setState(() => _error = 'حصلت مشكلة، جرب تاني.');
        return;
      }
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => ConversationScreen(chatId: id)),
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => JoinView(
        controller: _ctrl,
        preview: _preview,
        error: _error,
        busy: _busy,
        onPaste: _paste,
        onLook: _look,
        onJoin: _join,
      );
}

class JoinView extends StatelessWidget {
  const JoinView({
    super.key,
    required this.controller,
    required this.preview,
    required this.error,
    required this.busy,
    required this.onPaste,
    required this.onLook,
    required this.onJoin,
  });

  final TextEditingController controller;
  final InvitePreview? preview;
  final String? error;
  final bool busy;
  final VoidCallback onPaste;
  final VoidCallback onLook;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final p = preview;
    final _ctrl = controller;
    final _busy = busy;
    final _error = error;
    final _paste = onPaste;
    final _look = onLook;
    final _join = onJoin;
    return Scaffold(
      appBar: AppBar(title: const Text('الانضمام برابط')),
      body: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _ctrl,
              onSubmitted: (_) => _look(),
              maxLines: 2,
              minLines: 1,
              textDirection: TextDirection.ltr,
              textInputAction: TextInputAction.go,
              decoration: InputDecoration(
                hintText: 'الصق لينك الدعوة هنا',
                suffixIcon: IconButton(
                  tooltip: 'لصق',
                  onPressed: _paste,
                  icon: const Icon(Icons.content_paste_rounded, color: YoviaColors.gold),
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_busy) const Center(child: CircularProgressIndicator(color: YoviaColors.gold)),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: YoviaColors.danger, fontSize: 13.5)),
            if (p != null && !_busy) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: YoviaColors.surface2,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text('${p.memberCount} عضو',
                        style: const TextStyle(color: YoviaColors.muted, fontSize: 13)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _join,
                child: Text(p.alreadyMember ? 'افتح الجروب' : 'انضم للجروب'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
