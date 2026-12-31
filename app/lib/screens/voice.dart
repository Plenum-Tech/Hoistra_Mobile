import 'dart:async';

import 'package:speech_to_text/speech_to_text.dart';

import '../core/words.dart' as w;
import '../ui/frame.dart';

/// Listens and writes down what is said. The words appear while the person speaks; null when nothing was said.
Future<String?> listen_(BuildContext context, {String? hint}) => sheet<String>(context, 'Say it', (_) => Listener_(hint: hint), sub: 'Speak as you would to a colleague.');

class Listener_ extends StatefulWidget {
  const Listener_({super.key, this.hint});
  final String? hint;
  @override
  State<Listener_> createState() => _ListenerState();
}

class _ListenerState extends State<Listener_> {
  final _s = SpeechToText();
  String _kept = '', _now = '';
  String? _bad;
  bool _on = false, _starting = true;
  double _loud = 0;

  String get _all => [_kept, _now].where((x) => x.isNotEmpty).join(' ');

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    unawaited(_s.cancel());
    super.dispose();
  }

  Future<void> _start() async {
    setState(() { _starting = true; _bad = null; });
    try {
      final ok = await _s.initialize(
        onStatus: (x) { if (mounted) setState(() => _on = x == 'listening'); },
        onError: (e) {
          if (!mounted) return;
          setState(() { _on = false; if (_all.isEmpty) _bad = e.errorMsg.contains('network') ? 'Speaking needs signal on this phone. Type it instead.' : 'Nothing was heard. Try again, closer to the phone.'; });
        },
      );
      if (!mounted) return;
      if (!ok) {
        return setState(() { _starting = false; _bad = _s.hasPermission.toString() == 'false' ? 'Hoistra may not use the microphone. Switch it on in the settings of the phone.' : 'This phone cannot write down speech just now. Type it instead.'; });
      }
      await _s.listen(
        listenOptions: SpeechListenOptions(partialResults: true, listenMode: ListenMode.dictation, pauseFor: const Duration(seconds: 6), listenFor: const Duration(minutes: 3), cancelOnError: false),
        onSoundLevelChange: (x) { if (mounted) setState(() => _loud = ((x + 2) / 12).clamp(0, 1).toDouble()); },
        onResult: (r) {
          if (!mounted) return;
          setState(() {
            _now = r.recognizedWords;
            if (r.finalResult) { _kept = _all; _now = ''; }
          });
        },
      );
      if (mounted) setState(() { _starting = false; _on = true; });
    } catch (_) {
      if (mounted) setState(() { _starting = false; _bad = 'This phone cannot write down speech just now. Type it instead.'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Stack_([
      Container(
        constraints: const BoxConstraints(minHeight: 120), padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: t.sunk, borderRadius: BorderRadius.circular(16)), alignment: Alignment.topLeft,
        child: _bad != null ? Text(_bad!, style: context.body.on(t.risk)) : Text(_all.isEmpty ? (_starting ? 'One moment…' : widget.hint ?? 'For example: changed the belt, tested it, runs quietly now.') : _all, style: context.body.on(_all.isEmpty ? t.muted : t.text)),
      ),
      SizedBox(height: 44, child: Center(child: _on ? Wave(n: 26, part: .25 + _loud * .75) : Text(_all.isEmpty ? '' : 'Stopped. Say more, or use it.', style: context.t4))),
      Row(children: [
        Expanded(child: Btn(_on ? 'Stop' : _bad != null ? 'Try again' : 'Say more', _on ? () async { await _s.stop(); if (mounted) setState(() { _kept = _all; _now = ''; _on = false; }); } : _start, icon: _on ? Ic.pause : Ic.microphoneFill)), const SizedBox(width: 10),
        Expanded(child: Btn.main('Use it', _all.isEmpty ? null : () => leave(context, w.cap(_all.trim())), enabled: _all.isNotEmpty)),
      ]),
    ]);
  }
}
