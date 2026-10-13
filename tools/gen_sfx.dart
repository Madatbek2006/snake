// Генератор ретро-звуков змейки: синтезирует WAV прямо кодом — квадратные и
// треугольные волны, шум, скольжения высоты, как у приставок 8-бит. Никаких
// скачанных файлов: звук меняется правкой числа и повторным запуском.
//
// Запуск (из корня проекта): dart run tools/gen_sfx.dart
// Кладёт файлы в assets/sfx/. Хруст еды (eat.wav) — не отсюда, его не трогает.
//
// ГРОМКОСТЬ. Каждый звук выравнивается по самым громким 100 мс к своей цели
// (см. [_targets]). Ориентир — хруст еды: 0.116. Удар громче (он и должен
// «бить»), щелчок кнопки — тише (его слышно сотни раз).
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const int kRate = 44100;

const Map<String, double> _targets = {
  'crash': 0.24,
  'dizzy': 0.075,
  'lose': 0.13,
  'record': 0.13,
  'click': 0.07,
  'start': 0.10,
  'pause': 0.08,
};

void main() {
  Directory('assets/sfx').createSync(recursive: true);
  final sounds = <String, List<double>>{
    'crash': _crash(),
    'dizzy': _dizzy(),
    'lose': _lose(),
    'record': _record(),
    'click': _click(),
    'start': _start(),
    'pause': _pause(),
  };
  for (final e in sounds.entries) {
    final s = _level(e.value, _targets[e.key]!);
    File('assets/sfx/${e.key}.wav').writeAsBytesSync(_wav(s));
    stdout.writeln(
      'assets/sfx/${e.key}.wav  ${(s.length / kRate).toStringAsFixed(2)} с',
    );
  }
}

// ── Звуки ────────────────────────────────────────────────────────────────────

/// Удар о стену: глухой «бум» + хруст шума + мультяшное «бонь» с пружинкой.
List<double> _crash() {
  const dur = 0.55;
  final out = List<double>.filled((dur * kRate).round(), 0);
  final noise = _Noise(1);
  var thumpPh = 0.0, bonkPh = 0.0;
  for (var i = 0; i < out.length; i++) {
    final t = i / kRate;
    // Шум «сэмпл-и-держи»: частота обновления падает — хруст тускнеет.
    final crackle =
        noise.at(t, 7000 * math.exp(-t * 6) + 800) * math.exp(-t * 26) * 0.55;
    // Бум: синус 170 → 40 Гц.
    thumpPh += 2 * math.pi * (40 + 130 * math.exp(-t * 14)) / kRate;
    final thump = math.sin(thumpPh) * math.exp(-t * 10) * 0.95;
    // Бонь: квадрат 620 Гц, падает вниз и дрожит пружинкой.
    final wob = 1 + 0.16 * math.sin(2 * math.pi * 26 * t) * math.exp(-t * 4);
    bonkPh += (620 * math.exp(-t * 6.5) + 90) * wob / kRate;
    final bonk = _sq(bonkPh, 0.5) * _env(t, 0.002, 8) * 0.32;
    out[i] = crackle + thump + bonk;
  }
  return _lowpass(_fade(out), 5200);
}

/// Звёздочки над головой: «чик-чирик» по кругу — короткие взлёты высоты,
/// как птички над оглушённым героем мультфильма.
List<double> _dizzy() {
  const dur = 1.6;
  final out = List<double>.filled((dur * kRate).round(), 0);
  const gap = 0.16;
  const bases = [2350.0, 2900.0, 2600.0, 3150.0];
  for (var k = 0; k * gap < dur - 0.1; k++) {
    final t0 = k * gap;
    final f0 = bases[k % bases.length];
    var ph = 0.0;
    final n = (0.09 * kRate).round();
    final s0 = (t0 * kRate).round();
    // Хор к концу тише: голова «проясняется».
    final fadeK = math.max(0.0, 1 - t0 / dur * 0.85);
    for (var j = 0; j < n && s0 + j < out.length; j++) {
      final t = j / kRate;
      final f = f0 * (1 + 0.35 * math.min(1.0, t / 0.05));
      ph += f / kRate;
      out[s0 + j] += _tri(ph) * _env(t, 0.004, 34) * fadeK;
    }
  }
  return _fade(out);
}

/// Проигрыш: грустное «ва-ва-ва-ваааа» — четыре ноты вниз, последняя
/// тянется с вибрато и съезжает.
List<double> _lose() {
  const notes = [392.0, 369.99, 349.23, 329.63];
  const lens = [0.30, 0.30, 0.30, 0.95];
  const gap = 0.035;
  final total = lens.fold(0.0, (a, b) => a + b) + gap * notes.length + 0.05;
  final out = List<double>.filled((total * kRate).round(), 0);
  var start = 0.0;
  for (var k = 0; k < notes.length; k++) {
    final last = k == notes.length - 1;
    final s0 = (start * kRate).round();
    final n = (lens[k] * kRate).round();
    var ph = 0.0;
    for (var j = 0; j < n && s0 + j < out.length; j++) {
      final t = j / kRate, p = t / lens[k];
      // «Ва»: нота входит чуть сверху.
      var f = notes[k] * (1 + 0.035 * math.exp(-t * 30));
      if (last) {
        f *=
            1 + 0.03 * math.sin(2 * math.pi * 5.5 * t) * math.min(1.0, t / 0.3);
        f *= 1 - 0.07 * p * p;
      }
      ph += f / kRate;
      final wave = _sq(ph, 0.25) * 0.55 + _tri(ph) * 0.6;
      final att = math.min(1.0, t / 0.025);
      final rel = math.min(1.0, (lens[k] - t) / (last ? 0.35 : 0.06));
      out[s0 + j] += wave * att * rel * (last ? 1.0 : 0.9);
    }
    start += lens[k] + gap;
  }
  return _lowpass(_fade(out), 2600);
}

/// Новый рекорд: фанфара вверх (до-ми-соль-до) и звонкий аккорд с блёстками.
List<double> _record() {
  const run = [523.25, 659.25, 783.99, 1046.5];
  const step = 0.085;
  const hold = 0.75;
  final total = run.length * step + hold;
  final out = List<double>.filled((total * kRate).round(), 0);
  void note(
    double t0,
    double len,
    double f,
    double amp,
    double duty, {
    double vib = 0,
  }) {
    final s0 = (t0 * kRate).round();
    final n = (len * kRate).round();
    var ph = 0.0;
    for (var j = 0; j < n && s0 + j < out.length; j++) {
      final t = j / kRate;
      ph +=
          f *
          (1 + vib * math.sin(2 * math.pi * 6 * t) * math.min(1.0, t / 0.2)) /
          kRate;
      final rel = math.min(1.0, (len - t) / 0.08);
      out[s0 + j] +=
          (_sq(ph, duty) * 0.5 + _tri(ph) * 0.5) *
          math.min(1.0, t / 0.004) *
          rel *
          amp;
    }
  }

  for (var k = 0; k < run.length; k++) {
    note(k * step, step * 0.9, run[k], 0.8, 0.5);
  }
  final h0 = run.length * step;
  note(h0, hold, 1046.5, 0.6, 0.5, vib: 0.012);
  note(h0, hold, 1318.5, 0.45, 0.25, vib: 0.012);
  note(h0, hold, 783.99, 0.35, 0.5, vib: 0.012);
  // Блёстки сверху.
  const sparkle = [2093.0, 2637.0, 3136.0, 4186.0, 3136.0, 4186.0];
  for (var k = 0; k < sparkle.length; k++) {
    note(h0 + 0.05 + k * 0.07, 0.06, sparkle[k], 0.22, 0.5);
  }
  return _lowpass(_fade(out), 6000);
}

/// Нажатие кнопки: короткий мягкий «тык».
List<double> _click() {
  const dur = 0.07;
  final out = List<double>.filled((dur * kRate).round(), 0);
  var ph = 0.0;
  for (var i = 0; i < out.length; i++) {
    final t = i / kRate;
    ph += (900 + 700 * math.min(1.0, t / 0.02)) / kRate;
    out[i] = _sq(ph, 0.5) * _env(t, 0.001, 55);
  }
  return _lowpass(_fade(out), 3500);
}

/// Поехали: монетка «дзынь» — две ноты вверх.
List<double> _start() {
  const a = 0.075, b = 0.30;
  final out = List<double>.filled(((a + b) * kRate).round(), 0);
  var ph = 0.0;
  for (var i = 0; i < out.length; i++) {
    final t = i / kRate;
    final second = t >= a;
    ph += (second ? 1318.5 : 987.77) / kRate;
    final env = second ? _env(t - a, 0.001, 9) : 1.0;
    out[i] = _sq(ph, 0.5) * env;
  }
  return _lowpass(_fade(out), 5000);
}

/// Пауза: две ноты вниз, тихо.
List<double> _pause() {
  const a = 0.07, b = 0.12;
  final out = List<double>.filled(((a + b) * kRate).round(), 0);
  var ph = 0.0;
  for (var i = 0; i < out.length; i++) {
    final t = i / kRate;
    final second = t >= a;
    ph += (second ? 783.99 : 1046.5) / kRate;
    out[i] = _tri(ph) * (second ? _env(t - a, 0.001, 18) : 1.0);
  }
  return _fade(out);
}

// ── Помощники синтеза ─────────────────────────────────────────────────────────

/// Квадрат со скважностью [duty] по фазе в оборотах.
double _sq(double ph, double duty) => (ph % 1.0) < duty ? 1.0 : -1.0;

/// Треугольник по фазе в оборотах.
double _tri(double ph) {
  final p = ph % 1.0;
  return 4 * (p < 0.5 ? p : 1 - p) - 1;
}

/// Огибающая: короткая атака [att] секунд и экспоненциальный спад.
double _env(double t, double att, double decay) =>
    math.min(1.0, t / att) * math.exp(-t * decay);

/// Шум «сэмпл-и-держи»: новое случайное значение с частотой [rate].
class _Noise {
  _Noise(int seed) : _rng = math.Random(seed);
  final math.Random _rng;
  double _next = 0, _v = 0;
  double at(double t, double rate) {
    if (t >= _next) {
      _v = _rng.nextDouble() * 2 - 1;
      _next = t + 1 / rate;
    }
    return _v;
  }
}

/// Однополюсный фильтр: срезает писк квадратной волны выше [cutoff] Гц.
List<double> _lowpass(List<double> x, double cutoff) {
  final a = 1 - math.exp(-2 * math.pi * cutoff / kRate);
  var y = 0.0;
  return [for (final v in x) y += (v - y) * a];
}

/// Короткие фейды на концах — без щелчка.
List<double> _fade(List<double> x) {
  const n = 96;
  for (var i = 0; i < n && i < x.length; i++) {
    final k = i / n;
    x[i] *= k;
    x[x.length - 1 - i] *= k;
  }
  return x;
}

/// Выровнять громкость: самые громкие 100 мс — к [target] (среднеквадратично),
/// пик — не выше 0.95.
List<double> _level(List<double> x, double target) {
  const win = kRate ~/ 10;
  var loud = 0.0;
  for (var i = 0; i + win <= x.length || i == 0; i += kRate ~/ 100) {
    var s = 0.0;
    final end = math.min(x.length, i + win);
    for (var j = i; j < end; j++) {
      s += x[j] * x[j];
    }
    loud = math.max(loud, math.sqrt(s / (end - i)));
    if (end == x.length) break;
  }
  var g = loud > 0 ? target / loud : 1.0;
  final peak = x.fold(0.0, (m, v) => math.max(m, v.abs()));
  if (peak * g > 0.95) g = 0.95 / peak;
  return [for (final v in x) v * g];
}

/// Моно 16-бит PCM WAV.
Uint8List _wav(List<double> s) {
  final data = ByteData(44 + s.length * 2);
  var o = 0;
  void str(String v) {
    for (final c in v.codeUnits) {
      data.setUint8(o++, c);
    }
  }

  void u32(int v) {
    data.setUint32(o, v, Endian.little);
    o += 4;
  }

  void u16(int v) {
    data.setUint16(o, v, Endian.little);
    o += 2;
  }

  str('RIFF');
  u32(36 + s.length * 2);
  str('WAVE');
  str('fmt ');
  u32(16);
  u16(1); // PCM
  u16(1); // моно
  u32(kRate);
  u32(kRate * 2);
  u16(2);
  u16(16);
  str('data');
  u32(s.length * 2);
  for (final v in s) {
    data.setInt16(o, (v.clamp(-1.0, 1.0) * 32767).round(), Endian.little);
    o += 2;
  }
  return data.buffer.asUint8List();
}
