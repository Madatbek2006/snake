import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import '../game/season.dart';
import '../game/time_of_day.dart';
import '../state/audio_store.dart';
import '../theme.dart';
import 'responsive.dart';

/// ============================================================================
/// НАБОР ВИДЖЕТОВ ИНТЕРФЕЙСА — мультяшный, как карта классики
/// ============================================================================
/// Объёмные кнопки с бортиком снизу (нажатие их «вдавливает»), пергаментные
/// панели с лентой-заголовком, небо с облаками. Все экраны собраны из них —
/// одна манера на всё приложение.

/// Цвет кнопки по смыслу.
enum Tone {
  /// Главное действие экрана: «Играть», «Продолжить».
  gold,

  /// Навигация и второстепенное: «Меню», «Настройки».
  blue,

  /// Подтверждение/выбор: «Заново», «Понятно».
  green,

  /// Опасное/проигрыш.
  red,
}

class _ToneColors {
  const _ToneColors(this.top, this.bottom, this.lip, this.edge);
  final Color top, bottom, lip, edge;
}

const _tones = {
  Tone.gold: _ToneColors(
      Color(0xFFFFE27A), Color(0xFFFFB524), Color(0xFFD9821A), Color(0xFF6B3A0E)),
  Tone.blue: _ToneColors(
      Color(0xFF8ED2FF), Color(0xFF3F92F2), Color(0xFF2763BC), Color(0xFF10306A)),
  Tone.green: _ToneColors(
      Color(0xFFA6EE64), Color(0xFF52BE31), Color(0xFF358A1F), Color(0xFF184510)),
  Tone.red: _ToneColors(
      Color(0xFFFF9A86), Color(0xFFF0503E), Color(0xFFB32F22), Color(0xFF5A140E)),
};

/// Объёмная кнопка: градиент, блик сверху, толстая обводка и бортик снизу.
/// Нажатие опускает лицо кнопки на бортик — «вдавливается» — и щёлкает.
class ChunkyButton extends StatefulWidget {
  const ChunkyButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.tone = Tone.gold,
    this.height = 56,
    this.width,
    this.fontSize,
    this.sound = Sfx.click,
  });
  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  final Tone tone;
  final double height;
  final double? width;
  final double? fontSize;

  /// Звук нажатия; null — кнопка молчит (свой звук играет её действие).
  final String? sound;

  @override
  State<ChunkyButton> createState() => _ChunkyButtonState();
}

class _ChunkyButtonState extends State<ChunkyButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final c = _tones[widget.tone]!;
    final fs = widget.fontSize ?? widget.height * 0.36;
    final lip = widget.height * 0.11;
    final r = widget.height * 0.32;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: () {
          final snd = widget.sound;
          if (snd != null) playUi(snd);
          widget.onTap();
        },
        child: AnimatedScale(
          // Нажатая кнопка чуть сжимается — палец чувствует, что попал.
          scale: _down ? 0.95 : 1,
          duration: const Duration(milliseconds: 70),
          child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: Container(
            decoration: BoxDecoration(
              color: c.edge,
              borderRadius: BorderRadius.circular(r + 3),
              boxShadow: const [
                BoxShadow(color: Color(0x40000000), blurRadius: 6, offset: Offset(0, 4)),
              ],
            ),
            padding: const EdgeInsets.all(3),
            child: Container(
              decoration: BoxDecoration(
                color: c.lip,
                borderRadius: BorderRadius.circular(r),
              ),
              child: AnimatedPadding(
                duration: const Duration(milliseconds: 70),
                padding: EdgeInsets.only(
                    top: _down ? lip * 0.8 : 0, bottom: _down ? 0 : lip),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(r),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [c.top, c.bottom],
                    ),
                  ),
                  child: Stack(
                    children: [
                      // Блик — светлая полоса по верхней трети.
                      Positioned(
                        left: r * 0.5,
                        right: r * 0.5,
                        top: 3,
                        height: widget.height * 0.2,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0x55FFFFFF),
                            borderRadius: BorderRadius.circular(r),
                          ),
                        ),
                      ),
                      if (widget.label.isEmpty && widget.icon != null)
                        // Круглая кнопка: одна иконка ровно по центру, без
                        // боковых полей (иначе иконка не влезала и резалась).
                        Center(
                          child: _OutlinedIcon(widget.icon!,
                              size: fs * 1.25, outline: c.edge),
                        )
                      else
                      Center(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: r * 0.5),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (widget.icon != null) ...[
                                _OutlinedIcon(widget.icon!,
                                    size: fs * 1.25, outline: c.edge),
                                if (widget.label.isNotEmpty)
                                  SizedBox(width: fs * 0.35),
                              ],
                              if (widget.label.isNotEmpty)
                                Flexible(
                                  child: Text(
                                    widget.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.fade,
                                    softWrap: false,
                                    style: gameText(fs, outline: c.edge),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }
}

/// Круглая объёмная кнопка с иконкой (HUD: домой, пауза, назад).
class ChunkyIconButton extends StatelessWidget {
  const ChunkyIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tone = Tone.blue,
    this.size = 54,
    this.sound = Sfx.click,
  });
  final IconData icon;
  final VoidCallback onTap;
  final Tone tone;
  final double size;
  final String? sound;

  @override
  Widget build(BuildContext context) => ChunkyButton(
        label: '',
        icon: icon,
        onTap: onTap,
        tone: tone,
        height: size,
        width: size,
        fontSize: size * 0.38,
        sound: sound,
      );
}

/// Иконка с тёмной обводкой — в пару к надписям [gameText].
class _OutlinedIcon extends StatelessWidget {
  const _OutlinedIcon(this.icon, {required this.size, required this.outline});
  final IconData icon;
  final double size;
  final Color outline;

  @override
  Widget build(BuildContext context) {
    final w = (size / 12).clamp(1.2, 3.0);
    return Icon(icon, size: size, color: Colors.white, shadows: [
      for (var i = 0; i < 8; i++)
        Shadow(
            color: outline,
            offset: Offset(math.cos(i * math.pi / 4) * w,
                math.sin(i * math.pi / 4) * w)),
      Shadow(color: outline, offset: Offset(0, w * 2)),
    ]);
  }
}

/// Пергаментная панель в деревянной рамке; [title] — лента-заголовок сверху.
class CartoonPanel extends StatelessWidget {
  const CartoonPanel({
    super.key,
    required this.child,
    this.title,
    this.ribbon = Tone.blue,
    this.padding = const EdgeInsets.fromLTRB(18, 18, 18, 18),
    this.width,
  });
  final Widget child;
  final String? title;
  final Tone ribbon;
  final EdgeInsets padding;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    final pad = padding * k;
    final panel = Container(
      width: width == null ? null : width! * k,
      decoration: BoxDecoration(
        color: kOutline,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(color: Color(0x55000000), blurRadius: 18, offset: Offset(0, 8)),
        ],
      ),
      padding: const EdgeInsets.all(3),
      child: Container(
        decoration: BoxDecoration(
          color: kPanelEdge,
          borderRadius: BorderRadius.circular(21),
        ),
        padding: const EdgeInsets.fromLTRB(5, 5, 5, 8),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [kCream, kCreamDark],
            ),
          ),
          padding: title == null ? pad : pad.copyWith(top: pad.top + 22 * k),
          child: child,
        ),
      ),
    );
    if (title == null) return panel;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.topCenter,
      children: [
        Padding(padding: EdgeInsets.only(top: 24 * k), child: panel),
        Ribbon(text: title!, tone: ribbon),
      ],
    );
  }
}

/// Окно «выпрыгивает»: из маленького с перелётом и пружинкой, как в
/// мультфильме. Ставится вокруг панели диалога.
class PopIn extends StatelessWidget {
  const PopIn({super.key, required this.child, this.delay = Duration.zero});
  final Widget child;

  /// Пауза перед появлением (окно до неё прозрачно).
  final Duration delay;

  static const Duration duration = Duration(milliseconds: 520);

  @override
  Widget build(BuildContext context) {
    final total = delay + duration;
    final lead = delay.inMicroseconds / total.inMicroseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      builder: (context, v, child) {
        final t = lead >= 1 ? 1.0 : ((v - lead) / (1 - lead)).clamp(0.0, 1.0);
        return Opacity(
          opacity: Curves.easeOut.transform(math.min(1.0, t * 2.5)),
          child: Transform.scale(
            scale: 0.55 + 0.45 * Curves.elasticOut.transform(t),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// Переход между экранами: новый экран чуть подрастает и проявляется, а
/// старый слегка уходит в тень — мягко, без системного «выезда сбоку».
class BouncyRoute<T> extends PageRouteBuilder<T> {
  BouncyRoute({required WidgetBuilder builder})
      : super(
          transitionDuration: const Duration(milliseconds: 380),
          reverseTransitionDuration: const Duration(milliseconds: 260),
          pageBuilder: (context, _, _) => builder(context),
          transitionsBuilder: (context, a, b, child) {
            final grow = CurvedAnimation(
                parent: a,
                curve: Curves.easeOutBack,
                reverseCurve: Curves.easeInCubic);
            return FadeTransition(
              opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
              child: ScaleTransition(
                scale: Tween(begin: 0.92, end: 1.0).animate(grow),
                child: child,
              ),
            );
          },
        );
}

/// ЗАНАВЕС ПОВЕРХ МИРА, пока тот собирается: небо меню этого часа, а
/// когда мир нарисован ([shown]), — плавно растворяется.
///
/// Вместо экрана загрузки движка (тёмный, с полосой): переход из меню в
/// партию и обратно — это смена картинки, а не «загрузка уровня». Касаний
/// не ловит никогда.
class WorldCurtain extends StatelessWidget {
  const WorldCurtain({super.key, required this.shown});
  final ValueListenable<bool> shown;

  @override
  Widget build(BuildContext context) {
    final sky = DayLook.current().uiSky;
    return IgnorePointer(
      child: ValueListenableBuilder<bool>(
        valueListenable: shown,
        builder: (context, up, child) => AnimatedOpacity(
          opacity: up ? 0 : 1,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOut,
          child: child,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [sky.top, sky.mid, sky.low],
            ),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// Лента-заголовок: объёмная плашка с надписью (вешается на панель).
class Ribbon extends StatelessWidget {
  const Ribbon({super.key, required this.text, this.tone = Tone.blue});
  final String text;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final c = _tones[tone]!;
    final k = context.ui.s;
    return Container(
      decoration: BoxDecoration(
        color: c.edge,
        borderRadius: BorderRadius.circular(16 * k),
      ),
      padding: const EdgeInsets.all(3),
      child: Container(
        padding: EdgeInsets.fromLTRB(26 * k, 6 * k, 26 * k, 10 * k),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(13 * k),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [c.top, c.bottom],
          ),
          border: Border(bottom: BorderSide(color: c.lip, width: 4)),
        ),
        child: Text(text, style: gameText(24 * k, outline: c.edge)),
      ),
    );
  }
}

/// Плитка выбора на пергаменте (вид камеры, размер поля): выбранная —
/// зелёная с галочкой, остальные — светлые.
class ChoiceTile extends StatelessWidget {
  const ChoiceTile({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.caption,
  });
  final String label;
  final String? caption;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    final edge = selected ? const Color(0xFF184510) : const Color(0xFFC9A877);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        playUi(Sfx.click);
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: EdgeInsets.fromLTRB(12 * k, 10 * k, 12 * k, 12 * k),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16 * k),
          border: Border.all(color: edge, width: selected ? 3 : 2),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: selected
                ? const [Color(0xFFB5F27A), Color(0xFF6FCB45)]
                : const [Color(0xFFFFFCF3), Color(0xFFF5E8CC)],
          ),
          boxShadow: [
            BoxShadow(
                color: selected ? const Color(0xFF358A1F) : const Color(0xFFD9C29A),
                offset: const Offset(0, 3)),
          ],
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon,
                  size: 26 * k,
                  color: selected ? Colors.white : kInkMuted,
                  shadows: selected
                      ? const [Shadow(color: Color(0xFF184510), offset: Offset(0, 2))]
                      : null),
              SizedBox(width: 10 * k),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Узкая плитка — подпись ужимается, а не обрезается
                  // многоточием («Обычн…»).
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(label,
                        maxLines: 1,
                        style: selected
                            ? gameText(17 * k,
                                outline: const Color(0xFF184510))
                            : rubik(17 * k, weight: 800, color: kInk)),
                  ),
                  if (caption != null)
                    Text(caption!,
                        style: rubik(12.5 * k,
                            weight: 600,
                            color: selected ? const Color(0xFF1F5A14) : kInkMuted)),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded,
                  color: Colors.white,
                  size: 24 * k,
                  shadows: [Shadow(color: Color(0xFF184510), offset: Offset(0, 2))]),
          ],
        ),
      ),
    );
  }
}

/// Небо классики: градиент как у панорамы карты и пухлые облака — в цветах
/// ЧАСА ([DayLook.uiSky]): днём голубое, на закате розово-оранжевое, ночью
/// тёмно-синее со звёздами и луной. Меню и мир живут в одном времени суток.
class SkyBackdrop extends StatefulWidget {
  const SkyBackdrop({super.key, this.child, this.seed = 7});
  final Widget? child;
  final int seed;

  @override
  State<SkyBackdrop> createState() => _SkyBackdropState();
}

class _SkyBackdropState extends State<SkyBackdrop> {
  UiSky _sky = DayLook.current().uiSky;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // За часами — раз в полминуты (смена плавная, шаг незаметен), и сразу,
    // когда игрок выбрал время в настройках.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
    DayLook.changes.addListener(_refresh);
  }

  void _refresh() {
    final s = DayLook.current().uiSky;
    if (mounted && s != _sky) setState(() => _sky = s);
  }

  @override
  void dispose() {
    _timer?.cancel();
    DayLook.changes.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sky = _sky;
    // Значки статус-бара (часы, сеть) — светлые на тёмном верху неба: ночью
    // тёмные сливались с ним целиком.
    final style = sky.top.computeLuminance() < 0.45
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: style.copyWith(statusBarColor: Colors.transparent),
      child: _backdrop(sky),
    );
  }

  Widget _backdrop(UiSky sky) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 600),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [sky.top, sky.mid, sky.low],
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _CloudsPainter(widget.seed, sky)),
            ),
          ),
          // Погода времени года: снежинки, листья, лепестки.
          const Positioned.fill(child: IgnorePointer(child: SeasonFall())),
          ?widget.child,
        ],
      ),
    );
  }
}

/// Пухлые облака: группы кругов с подбрюшьем цвета неба (как облака карты);
/// ночью под ними — звёзды и луна.
class _CloudsPainter extends CustomPainter {
  const _CloudsPainter(this.seed, this.sky);
  final int seed;
  final UiSky sky;

  @override
  void paint(Canvas canvas, Size size) {
    if (sky.stars > 0.02) _night(canvas, size);
    final rnd = math.Random(seed);
    final n = 6 + (size.width / 260).round();
    for (var k = 0; k < n; k++) {
      final cx = rnd.nextDouble() * size.width;
      final cy = size.height * (0.06 + rnd.nextDouble() * 0.85);
      final s = (28 + rnd.nextDouble() * 40) * (0.6 + cy / size.height * 0.6);
      // Целым слоем облако выглядит прозрачнее, чем стопка полупрозрачных
      // кругов, — поэтому плотнее (+0.2), чем было у кругов по отдельности.
      final alpha =
          math.min(1.0, 0.75 + rnd.nextDouble() * 0.4) * sky.cloudAlpha;
      final puffs = <(Offset, double)>[
        for (var i = 0; i < 5; i++)
          (
            Offset(cx + (i - 2) * s * 0.62 + rnd.nextDouble() * s * 0.2,
                cy - (i == 1 || i == 2 || i == 3 ? s * 0.32 : 0) * (0.6 + rnd.nextDouble() * 0.6)),
            s * (i == 2 ? 0.75 : 0.5 + rnd.nextDouble() * 0.15),
          ),
      ];
      // Облако — одним слоем с общей прозрачностью: иначе полупрозрачные
      // круги просвечивали друг сквозь друга пятнами (ночью — заметно).
      canvas.saveLayer(
          Rect.fromCenter(center: Offset(cx, cy), width: s * 4.5, height: s * 3),
          Paint()..color = Color.fromRGBO(0, 0, 0, alpha));
      // Силуэт облака — круги и плоское основание ОДНОЙ фигурой. Тень — та
      // же фигура, сдвинутая вниз: прежде тень рисовалась кругами, а
      // основание её не повторяло, и по низу облака шла прямая черта с
      // волнистой полосой под ней.
      final shape = Path();
      for (final (o, r) in puffs) {
        shape.addOval(Rect.fromCircle(center: o, radius: r * 0.94));
      }
      shape.addRRect(RRect.fromRectAndRadius(
          Rect.fromLTRB(puffs.first.$1.dx, cy - s * 0.1, puffs.last.$1.dx,
              cy + s * 0.45),
          Radius.circular(s * 0.4)));
      canvas.drawPath(
          shape.shift(Offset(0, s * 0.13)), Paint()..color = sky.cloudShade);
      canvas.drawPath(shape, Paint()..color = sky.cloud);
      canvas.restore();
    }
  }

  /// Звёзды (в верхних двух третях, ярче к зениту) и луна с ореолом.
  void _night(Canvas canvas, Size size) {
    final a = sky.stars.clamp(0.0, 1.0);
    final rnd = math.Random(seed * 31 + 5);
    final n = (size.width * size.height / 2600).round().clamp(60, 420);
    final star = Paint();
    for (var i = 0; i < n; i++) {
      final y = math.pow(rnd.nextDouble(), 1.6) * size.height * 0.7;
      final x = rnd.nextDouble() * size.width;
      final r = 0.6 + rnd.nextDouble() * rnd.nextDouble() * 1.8;
      final k = (0.35 + rnd.nextDouble() * 0.65) * (1 - y / size.height) * a;
      star.color = const Color(0xFFF2F5FF).withValues(alpha: k.clamp(0.0, 1.0));
      canvas.drawCircle(Offset(x, y), r, star);
    }
    // Луна — когда ночь вошла в силу.
    final m = ((a - 0.4) / 0.6).clamp(0.0, 1.0);
    if (m <= 0) return;
    final c = Offset(size.width * 0.8, size.height * 0.11);
    final rad = math.min(size.width, size.height) * 0.055;
    canvas.drawCircle(
        c,
        rad * 4,
        Paint()
          ..shader = RadialGradient(colors: [
            const Color(0xFFB8C8FF).withValues(alpha: 0.35 * m),
            const Color(0x00B8C8FF),
          ]).createShader(Rect.fromCircle(center: c, radius: rad * 4)));
    canvas.drawCircle(
        c, rad, Paint()..color = const Color(0xFFF1F4FF).withValues(alpha: m));
    // Пара «морей» — луна, а не фонарь.
    final sea = Paint()..color = const Color(0xFFC9D2EE).withValues(alpha: m);
    canvas.drawCircle(c + Offset(-rad * 0.3, -rad * 0.2), rad * 0.28, sea);
    canvas.drawCircle(c + Offset(rad * 0.25, rad * 0.3), rad * 0.2, sea);
  }

  @override
  bool shouldRepaint(covariant _CloudsPainter old) =>
      old.seed != seed || old.sky != sky;
}

/// Погода времени года поверх неба меню: зимой снег, осенью листья, весной
/// лепестки (летом — ничего). Положение каждого хлопка — функция времени, а
/// не накопленное состояние: кадр рисуется заново без единого выделения.
class SeasonFall extends StatefulWidget {
  const SeasonFall({super.key});

  @override
  State<SeasonFall> createState() => _SeasonFallState();
}

class _SeasonFallState extends State<SeasonFall>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _time = ValueNotifier(0);
  Season _season = SeasonClock.current();

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) => _time.value = e.inMicroseconds / 1e6);
    SeasonClock.changes.addListener(_onSeason);
    _sync();
  }

  void _onSeason() {
    if (!mounted) return;
    setState(() => _season = SeasonClock.current());
    _sync();
  }

  // Летом падать нечему — тикер стоит и не будит кадры.
  void _sync() {
    final want = _season != Season.summer;
    if (want && !_ticker.isActive) _ticker.start();
    if (!want && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    SeasonClock.changes.removeListener(_onSeason);
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_season == Season.summer) return const SizedBox.shrink();
    return RepaintBoundary(
      child: CustomPaint(painter: _FallPainter(_season, _time)),
    );
  }
}

class _FallPainter extends CustomPainter {
  _FallPainter(this.season, this.time) : super(repaint: time);
  final Season season;
  final ValueNotifier<double> time;

  static const _leafColors = [
    Color(0xFFF27A1A),
    Color(0xFFD8342A),
    Color(0xFFF6C21E),
    Color(0xFFA8642E),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final (count, fall, sway, base) = switch (season) {
      Season.winter => (70, 38.0, 18.0, 2.4),
      Season.autumn => (16, 46.0, 40.0, 9.0),
      _ => (26, 30.0, 34.0, 5.0),
    };
    final rnd = math.Random(17);
    final paint = Paint();
    final span = size.height + 40;
    for (var i = 0; i < count; i++) {
      final x0 = rnd.nextDouble() * size.width;
      final y0 = rnd.nextDouble() * span;
      final speed = fall * (0.6 + rnd.nextDouble() * 0.8);
      final ph = rnd.nextDouble() * 100;
      final r = base * (0.7 + rnd.nextDouble() * 0.6);
      final kind = rnd.nextInt(4);
      final y = (y0 + t * speed) % span - 20;
      final x = x0 + math.sin(t * 0.8 + ph) * sway + t * 6 % size.width;
      final px = x % (size.width + 20) - 10;
      switch (season) {
        case Season.winter:
          paint.color = Colors.white.withValues(alpha: 0.85);
          canvas.drawCircle(Offset(px, y), r, paint);
        case Season.autumn:
          canvas.save();
          canvas.translate(px, y);
          canvas.rotate(t * (0.8 + kind * 0.3) + ph);
          // Лист «переворачивается»: сплющивается по одной оси.
          canvas.scale(1, 0.35 + 0.65 * math.cos(t * 2 + ph).abs());
          paint.color = _leafColors[kind];
          canvas.drawOval(
              Rect.fromCenter(center: Offset.zero, width: r * 1.1, height: r * 2.2),
              paint);
          canvas.restore();
        default:
          canvas.save();
          canvas.translate(px, y);
          canvas.rotate(t * 1.3 + ph);
          canvas.scale(1, 0.4 + 0.6 * math.cos(t * 2.4 + ph).abs());
          paint.color =
              kind < 3 ? const Color(0xFFFFB8D2) : const Color(0xFFFFF4F8);
          canvas.drawOval(
              Rect.fromCenter(center: Offset.zero, width: r * 1.6, height: r),
              paint);
          canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _FallPainter old) => old.season != season;
}

/// Экран-страница: небо, кнопка «назад» и лента-заголовок.
class CartoonPage extends StatelessWidget {
  const CartoonPage({
    super.key,
    required this.title,
    required this.child,
    this.seed = 11,
  });
  final String title;
  final Widget child;
  final int seed;

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    return Scaffold(
      body: SkyBackdrop(
        seed: seed,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                child: Row(
                  children: [
                    ChunkyIconButton(
                      icon: Icons.arrow_back_rounded,
                      onTap: () => Navigator.of(context).maybePop(),
                      size: 50 * k,
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        // Длинный заголовок ужимается, а не наползает на
                        // кнопку «назад».
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(title, style: gameText(28 * k)),
                        ),
                      ),
                    ),
                    SizedBox(width: 50 * k),
                  ],
                ),
              ),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// Плашка-счётчик (HUD, рекорд): кремовая «таблетка» с иконкой.
class CounterPill extends StatelessWidget {
  const CounterPill({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.value,
    this.label,
  });
  final IconData icon;
  final Color iconColor;
  final String value;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    return Container(
      decoration: BoxDecoration(
        color: kOutline,
        borderRadius: BorderRadius.circular(30 * k),
        boxShadow: const [
          BoxShadow(color: Color(0x40000000), blurRadius: 6, offset: Offset(0, 3)),
        ],
      ),
      padding: const EdgeInsets.all(3),
      child: Container(
        padding: EdgeInsets.fromLTRB(4 * k, 3 * k, 12 * k, 4 * k),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(27),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [kCream, kCreamDark],
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 30 * k,
              height: 30 * k,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: iconColor,
                border: Border.all(color: kOutline, width: 2.5),
              ),
              child: Icon(icon, color: Colors.white, size: 17 * k),
            ),
            SizedBox(width: 7 * k),
            if (label != null) ...[
              Text(label!, style: rubik(13 * k, weight: 700, color: kInkMuted)),
              const SizedBox(width: 6),
            ],
            Text(value, style: rubik(21 * k, weight: 900, color: kInk)),
          ],
        ),
      ),
    );
  }
}

/// Логотип: «SNAKE» крупно, с обводкой, и зелёный значок «3D», чуть
/// наклонённый. Главная и заставка рисуют один и тот же — заставка перетекает
/// в главный экран, а не сменяется другой картинкой.
class GameTitle extends StatelessWidget {
  const GameTitle({super.key});

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    // Ужимается под ширину колонки (в альбоме меню — узкая правая колонка).
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'SNAKE',
            style: gameText(
              64 * k,
              letterSpacing: 3,
              color: const Color(0xFFFFF4C7),
            ),
          ),
          SizedBox(width: 6 * k),
          Transform.rotate(
            angle: 0.12,
            child: Container(
              margin: const EdgeInsets.only(top: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF184510),
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.all(3),
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFA6EE64), Color(0xFF52BE31)],
                  ),
                  border: const Border(
                    bottom: BorderSide(color: Color(0xFF358A1F), width: 4),
                  ),
                ),
                child: Text(
                  '3D',
                  style: gameText(26 * k, outline: const Color(0xFF184510)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
