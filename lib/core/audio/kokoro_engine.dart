import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'kokoro_model_files.dart';
import 'kokoro_voice_catalog.dart';

/// On-device Kokoro-82M (through sherpa-onnx) running in one long-lived
/// background isolate, off the UI thread. The model loads once and requests
/// run one at a time.
class KokoroEngine {
  KokoroEngine(this._files);

  final KokoroModelFiles _files;

  /// Threads for ONNX Runtime. Two leave headroom for playback and the UI.
  static const int numThreads = 2;

  SendPort? _requests;
  Future<void>? _starting;
  final ReceivePort _replies = ReceivePort();
  final Map<int, Completer<int>> _pending = {};
  int _nextId = 0;

  /// Synthesizes [text] with [voice] and writes raw little-endian mono PCM16
  /// to [pcmPath]. Returns the sample rate.
  Future<int> synthesizeToPcm({
    required String text,
    required KokoroVoice voice,
    required String pcmPath,
  }) async {
    await (_starting ??= _start());
    final id = _nextId++;
    final completer = _pending[id] = Completer<int>();
    _requests!.send(_Request(
      id: id,
      text: text,
      sid: voice.sid,
      lexicon: voice.usesBritishLexicon ? _files.lexiconGb : _files.lexiconUs,
      pcmPath: pcmPath,
    ));
    return completer.future;
  }

  Future<void> _start() async {
    final problems = _files.problems();
    if (problems.isNotEmpty) {
      _starting = null; // Let the next call check again after setup.
      throw KokoroModelException('Voice model files in ${_files.directory}:\n${problems.join('\n')}');
    }
    final ready = Completer<SendPort>();
    _replies.listen((message) {
      switch (message) {
        case final SendPort port:
          ready.complete(port);
        case (final int id, final int sampleRate):
          _pending.remove(id)?.complete(sampleRate);
        case (final int id, final String error):
          _pending.remove(id)?.completeError(KokoroModelException(error));
      }
    });
    await Isolate.spawn(
      _worker,
      (_replies.sendPort, _files.directory),
      debugName: 'kokoro',
    );
    _requests = await ready.future;
  }

  Future<void> dispose() async {
    _requests?.send(null); // The worker frees the models and exits.
    _replies.close();
    for (final c in _pending.values) {
      c.completeError(StateError('KokoroEngine disposed'));
    }
    _pending.clear();
  }
}

class _Request {
  const _Request({
    required this.id,
    required this.text,
    required this.sid,
    required this.lexicon,
    required this.pcmPath,
  });

  final int id;
  final String text;
  final int sid;
  final String lexicon;
  final String pcmPath;
}

/// Isolate entry point. Holds one OfflineTts at a time: each instance loads
/// the full 325 MB model, so switching between the British and US lexicons
/// frees the old instance before creating the new one.
void _worker((SendPort, String) args) {
  final (replies, directory) = args;
  final files = KokoroModelFiles(directory);
  sherpa.initBindings();
  String? loadedLexicon;
  sherpa.OfflineTts? tts;
  final requests = ReceivePort();
  replies.send(requests.sendPort);

  requests.listen((message) {
    if (message is! _Request) {
      tts?.free();
      requests.close();
      return;
    }
    final step = files.engineStepFile;
    try {
      if (tts == null || loadedLexicon != message.lexicon) {
        tts?.free();
        tts = null;
        step.writeAsStringSync('loading the voice model with ${p.basename(message.lexicon)} '
            '(sherpa-onnx ${sherpa.getVersion()})', flush: true);
        tts = _create(files, message.lexicon);
        loadedLexicon = message.lexicon;
      }
      step.writeAsStringSync('speaking "${message.text}" with speaker ${message.sid}', flush: true);
      final audio = tts!.generate(text: message.text, sid: message.sid);
      step.deleteSync();
      if (audio.samples.isEmpty) {
        throw StateError('Kokoro produced no audio for "${message.text}"');
      }
      File(message.pcmPath).writeAsBytesSync(_toPcm16(audio.samples), flush: true);
      replies.send((message.id, audio.sampleRate));
    } catch (e) {
      if (step.existsSync()) step.deleteSync(); // A Dart error, not a crash.
      replies.send((message.id, e is KokoroModelException ? e.message : '$e'));
    }
  });
}

/// sherpa-onnx reports why creation failed only to logcat, so the error names
/// the files and what to try. The sizes were already checked by
/// [KokoroModelFiles.problems].
sherpa.OfflineTts _create(KokoroModelFiles files, String lexicon) {
  final config = sherpa.OfflineTtsConfig(
    model: sherpa.OfflineTtsModelConfig(
      kokoro: sherpa.OfflineTtsKokoroModelConfig(
        model: files.model,
        voices: files.voices,
        tokens: files.tokens,
        lexicon: lexicon,
        dataDir: files.espeakData,
      ),
      numThreads: KokoroEngine.numThreads,
      debug: false,
    ),
  );
  try {
    return sherpa.OfflineTts(config);
  } catch (e) {
    throw KokoroModelException('sherpa-onnx ${sherpa.getVersion()} could not load the voice model from '
        '${files.directory} ($e). The files have the right sizes, so model.onnx is probably damaged: '
        'import a freshly extracted kokoro-multi-lang-v1_0 folder. Details: adb logcat -s sherpa-onnx');
  }
}

Uint8List _toPcm16(Float32List samples) {
  final out = ByteData(samples.length * 2);
  for (var i = 0; i < samples.length; i++) {
    final v = (samples[i].clamp(-1.0, 1.0) * 32767).round();
    out.setInt16(i * 2, v, Endian.little);
  }
  return out.buffer.asUint8List();
}
