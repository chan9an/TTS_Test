/// One Kokoro-82M v1.0 voice.
class KokoroVoice {
  const KokoroVoice._(this.id, this.sid);

  /// The Kokoro voice id, such as `af_heart`. This is what `SettingsRepository`
  /// stores.
  final String id;

  /// The speaker id in sherpa-onnx `kokoro-multi-lang-v1_0/voices.bin`.
  final int sid;

  /// The display name, such as `Heart`.
  String get name => id[3].toUpperCase() + id.substring(4);

  /// The voice's accent or language, such as `American English`.
  String get language => _languages[id[0]]!;

  bool get isFemale => id[1] == 'f';

  /// British voices use the en-GB lexicon. Every other voice uses en-US.
  bool get usesBritishLexicon => id[0] == 'b';

  static const Map<String, String> _languages = {
    'a': 'American English',
    'b': 'British English',
    'e': 'Spanish',
    'f': 'French',
    'h': 'Hindi',
    'i': 'Italian',
    'j': 'Japanese',
    'p': 'Brazilian Portuguese',
    'z': 'Mandarin Chinese',
  };
}

/// All 54 voices, in sherpa-onnx speaker-id order. `em_santa` is sid 53 even
/// though it sorts earlier by name.
abstract final class KokoroVoiceCatalog {
  static const String defaultVoiceId = 'af_heart';

  static const List<String> _idsBySid = [
    'af_alloy', 'af_aoede', 'af_bella', 'af_heart', 'af_jessica', 'af_kore',
    'af_nicole', 'af_nova', 'af_river', 'af_sarah', 'af_sky', 'am_adam',
    'am_echo', 'am_eric', 'am_fenrir', 'am_liam', 'am_michael', 'am_onyx',
    'am_puck', 'am_santa', 'bf_alice', 'bf_emma', 'bf_isabella', 'bf_lily',
    'bm_daniel', 'bm_fable', 'bm_george', 'bm_lewis', 'ef_dora', 'em_alex',
    'ff_siwis', 'hf_alpha', 'hf_beta', 'hm_omega', 'hm_psi', 'if_sara',
    'im_nicola', 'jf_alpha', 'jf_gongitsune', 'jf_nezumi', 'jf_tebukuro',
    'jm_kumo', 'pf_dora', 'pm_alex', 'pm_santa', 'zf_xiaobei', 'zf_xiaoni',
    'zf_xiaoxiao', 'zf_xiaoyi', 'zm_yunjian', 'zm_yunxi', 'zm_yunxia',
    'zm_yunyang', 'em_santa',
  ];

  static final List<KokoroVoice> all = List.unmodifiable([
    for (var sid = 0; sid < _idsBySid.length; sid++) KokoroVoice._(_idsBySid[sid], sid),
  ]);

  /// The voice with [id], or the default voice if [id] is unknown.
  static KokoroVoice byId(String id) => all.firstWhere((v) => v.id == id,
      orElse: () => all.firstWhere((v) => v.id == defaultVoiceId));
}
