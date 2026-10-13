import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/controls.dart';
import '../models/snake_skin.dart';
import '../models/snake_view.dart';
import '../state/settings_store.dart';
import '../theme.dart';
import 'live_snake_preview.dart';
import 'responsive.dart';
import 'widgets.dart';

const List<(SnakeView, IconData, String)> _kViewOptions = [
  (SnakeView.thirdPerson, Icons.videocam_rounded, 'От 3-го лица'),
  (SnakeView.map, Icons.map_rounded, 'Вся карта сверху'),
  (SnakeView.topDown, Icons.grid_view_rounded, 'Сверху (2.5D)'),
];

/// Способы управления — по порядку [ControlScheme].
const List<(ControlScheme, IconData, String, String?)> _kControlOptions = [
  (ControlScheme.halves, Icons.touch_app_rounded, 'Тап слева / справа',
      'поворот от змейки'),
  (ControlScheme.head, Icons.ads_click_rounded, 'Тап у головы', 'по экрану'),
  (ControlScheme.swipe, Icons.swipe_rounded, 'Свайпы', null),
  (ControlScheme.buttons, Icons.gamepad_rounded, 'Кнопки-стрелки', null),
  (ControlScheme.joystick, Icons.control_camera_rounded, 'Джойстик',
      'под пальцем'),
];

/// Значки времени суток — по порядку [kTimesOfDay].
const List<IconData> _kTimeIcons = [
  Icons.schedule_rounded,
  Icons.wb_twilight_rounded,
  Icons.wb_sunny_rounded,
  Icons.wb_twilight_rounded,
  Icons.nights_stay_rounded,
  Icons.dark_mode_rounded,
];

/// Значки времени года — по порядку [kSeasons].
const List<IconData> _kSeasonIcons = [
  Icons.event_rounded,
  Icons.local_florist_rounded,
  Icons.wb_sunny_rounded,
  Icons.eco_rounded,
  Icons.ac_unit_rounded,
];

/// Квадрат-расцветка: градиент тела и точка-голова (или иконка «своего
/// цвета») в толстой обводке; выбранный — в золотой рамке с галочкой.
class _ColorSquare extends StatelessWidget {
  const _ColorSquare({
    required this.skin,
    required this.selected,
    required this.onTap,
    this.icon,
  });
  final SnakeSkin skin;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    const size = 60.0;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: size,
        height: size,
        padding: EdgeInsets.all(selected ? 4 : 3),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFFFB524) : kOutline,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
                color: selected ? const Color(0xFFD9821A) : const Color(0x55000000),
                offset: const Offset(0, 3)),
          ],
        ),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: selected ? Border.all(color: kOutline, width: 2) : null,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [skin.bodyLight, skin.bodyDark],
            ),
          ),
          child: Center(
            child: icon != null
                ? Icon(icon, color: Colors.white, size: 24,
                    shadows: const [Shadow(color: kOutline, offset: Offset(0, 2))])
                : (selected
                    ? const Icon(Icons.check_rounded, color: Colors.white, size: 28,
                        shadows: [Shadow(color: kOutline, offset: Offset(0, 2))])
                    : Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: skin.head,
                          border: Border.all(color: kOutline, width: 2),
                        ),
                      )),
          ),
        ),
      ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final k = ui.s;
    final w = ui.w;
    // Широкий экран (планшет, альбом): вид и поле слева, цвет справа —
    // всё видно сразу, без прокрутки через весь экран.
    final wide = w >= 860;
    final camera =
        CartoonPanel(
          title: 'Вид камеры',
          child: ValueListenableBuilder<SnakeView>(
            valueListenable: gView,
            builder: (context, v, _) => Column(
              children: [
                for (final o in _kViewOptions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ChoiceTile(
                      icon: o.$2,
                      label: o.$3,
                      selected: v == o.$1,
                      onTap: () => gView.value = o.$1,
                    ),
                  ),
              ],
            ),
          ),
        );
    // Управление пальцем: пять способов из известных змеек. Сменил способ —
    // в следующей партии покажут, как им пользоваться.
    final controls =
        CartoonPanel(
          title: 'Управление',
          ribbon: Tone.green,
          child: ListenableBuilder(
            listenable: Listenable.merge([gControls, gView]),
            builder: (context, _) => Column(
              children: [
                for (final o in _kControlOptions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ChoiceTile(
                      icon: o.$2,
                      label: o.$3,
                      caption: o.$4,
                      selected: gControls.value == o.$1,
                      onTap: () => gControls.value = o.$1,
                    ),
                  ),
                // Как выбранный способ работает при выбранном виде камеры.
                Text(
                  controlsHelp(gControls.value, gView.value),
                  textAlign: TextAlign.center,
                  style: rubik(14 * k, weight: 700, color: kInkMuted,
                      height: 1.3),
                ),
              ],
            ),
          ),
        );
    // Звук и вибрация — одним выбором: выключающий звук почти всегда хочет
    // тишины и от телефона.
    final sound = CartoonPanel(
      title: 'Звук',
      ribbon: Tone.green,
      child: ValueListenableBuilder<bool>(
        valueListenable: gSound,
        builder: (context, on, _) => Row(
          children: [
            Expanded(
              child: ChoiceTile(
                icon: Icons.volume_up_rounded,
                label: 'Включён',
                caption: 'и вибрация',
                selected: on,
                onTap: () => gSound.value = true,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ChoiceTile(
                icon: Icons.volume_off_rounded,
                label: 'Выключен',
                caption: 'тишина',
                selected: !on,
                onTap: () => gSound.value = false,
              ),
            ),
          ],
        ),
      ),
    );
    final size =
        CartoonPanel(
          title: 'Размер поля',
          ribbon: Tone.green,
          child: ValueListenableBuilder<int>(
            valueListenable: gClassicSize,
            builder: (context, size, _) => LayoutBuilder(
              builder: (context, c) {
                final tileW = (c.maxWidth - 10) / 2;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final o in kClassicSizes)
                      SizedBox(
                        width: tileW,
                        child: ChoiceTile(
                          label: o.$2,
                          caption: '${o.$1} × ${o.$1}',
                          selected: size == o.$1,
                          onTap: () => gClassicSize.value = o.$1,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        );
    // Время суток: «Авто» идёт по часам телефона, остальные закрепляют вид.
    // Смена видна сразу — небо этого экрана перекрашивается под выбор.
    final time =
        CartoonPanel(
          title: 'Время суток',
          ribbon: Tone.green,
          child: ValueListenableBuilder<int>(
            valueListenable: gTimeOfDay,
            builder: (context, t, _) => LayoutBuilder(
              builder: (context, c) {
                final tileW = (c.maxWidth - 10) / 2;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (var i = 0; i < kTimesOfDay.length; i++)
                      SizedBox(
                        width: tileW,
                        child: ChoiceTile(
                          icon: _kTimeIcons[i],
                          label: kTimesOfDay[i],
                          caption: i == 0 ? 'по часам' : null,
                          selected: t == i,
                          onTap: () => gTimeOfDay.value = i,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        );
    // Время года: «Авто» — по дате телефона. Остров перекрашивается, над ним
    // идёт снег, листопад или лепестки.
    final season =
        CartoonPanel(
          title: 'Время года',
          ribbon: Tone.gold,
          child: ValueListenableBuilder<int>(
            valueListenable: gSeason,
            builder: (context, v, _) => LayoutBuilder(
              builder: (context, c) {
                final tileW = (c.maxWidth - 10) / 2;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (var i = 0; i < kSeasons.length; i++)
                      SizedBox(
                        width: tileW,
                        child: ChoiceTile(
                          icon: _kSeasonIcons[i],
                          label: kSeasons[i],
                          caption: i == 0 ? 'по дате' : null,
                          selected: v == i,
                          onTap: () => gSeason.value = i,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        );
    final color =
        CartoonPanel(
          title: 'Цвет змейки',
          ribbon: Tone.gold,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Живой предпросмотр выбранной расцветки — модель, как в
              // игре, на «песчаной поляне».
              Center(
                child: Container(
                  decoration: BoxDecoration(
                    color: kOutline,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  padding: const EdgeInsets.all(3),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      gradient: const RadialGradient(
                        radius: 0.9,
                        colors: [Color(0xFFEFE2AE), Color(0xFFCDC57F), kGrass],
                        stops: [0.0, 0.62, 1.0],
                      ),
                    ),
                    child: AnimatedBuilder(
                      animation: Listenable.merge([gSkinIndex, gCustomHsv]),
                      builder: (context, _) => LiveSnakePreview(
                          skin: currentSkin(),
                          width: math.min(420 * k, (wide ? w / 2 : w) - 90 * k),
                          height: 140 * k,
                          borderRadius: 15),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Сетка расцветок (пресеты + «свой цвет»).
              ValueListenableBuilder<int>(
                valueListenable: gSkinIndex,
                builder: (context, selected, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (var i = 0; i < kSnakeSkins.length; i++)
                          _ColorSquare(
                            skin: kSnakeSkins[i],
                            selected: i == selected,
                            onTap: () => gSkinIndex.value = i,
                          ),
                        ValueListenableBuilder<HSVColor>(
                          valueListenable: gCustomHsv,
                          builder: (context, hsv, _) => _ColorSquare(
                            skin: skinFromHsv(hsv),
                            selected: selected == kCustomIndex,
                            icon: Icons.palette_rounded,
                            onTap: () => gSkinIndex.value = kCustomIndex,
                          ),
                        ),
                      ],
                    ),
                    if (selected == kCustomIndex) ...[
                      const SizedBox(height: 16),
                      const _HsvPanel(),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
    return CartoonPage(
      title: 'Настройки',
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wide ? 1100 : 560 * k),
          child: ListView(
            padding: EdgeInsets.fromLTRB(16 * k, 12 * k, 16 * k, 28 * k),
            children: [
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Слева — как играть (вид и управление рядом: способ
                    // подстраивается под вид), справа — как выглядит. Раньше
                    // всё, кроме цвета, шло одной левой колонкой, и до
                    // управления на телефоне приходилось долго листать.
                    Expanded(
                      child: Column(children: [
                        camera,
                        SizedBox(height: 18 * k),
                        controls,
                        SizedBox(height: 18 * k),
                        sound,
                      ]),
                    ),
                    SizedBox(width: 20 * k),
                    Expanded(
                      child: Column(children: [
                        color,
                        SizedBox(height: 18 * k),
                        size,
                        SizedBox(height: 18 * k),
                        time,
                        SizedBox(height: 18 * k),
                        season,
                      ]),
                    ),
                  ],
                )
              else ...[
                camera,
                SizedBox(height: 18 * k),
                controls,
                SizedBox(height: 18 * k),
                size,
                SizedBox(height: 18 * k),
                time,
                SizedBox(height: 18 * k),
                season,
                SizedBox(height: 18 * k),
                color,
                SizedBox(height: 18 * k),
                sound,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Панель произвольного цвета: предпросмотр + три HSV-ползунка.
class _HsvPanel extends StatelessWidget {
  const _HsvPanel();

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    return ValueListenableBuilder<HSVColor>(
      valueListenable: gCustomHsv,
      builder: (context, hsv, _) {
        return Container(
          padding: EdgeInsets.fromLTRB(14 * k, 12 * k, 14 * k, 14 * k),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFCF3),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFC9A877), width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Живую модель своего цвета показывает большой предпросмотр
              // вверху раздела — здесь только ползунки HSV.
              _SliderRow(
                label: 'Тон',
                valueText: '${hsv.hue.round()}°',
                value: hsv.hue / 360.0,
                gradient: [
                  for (var i = 0; i <= 12; i++)
                    HSVColor.fromAHSV(1, (i * 30) % 360, 1, 1).toColor(),
                ],
                onChanged: (f) =>
                    gCustomHsv.value = hsv.withHue((f * 360).clamp(0.0, 359.9)),
              ),
              SizedBox(height: 16 * k),
              _SliderRow(
                label: 'Насыщенность',
                valueText: '${(hsv.saturation * 100).round()}%',
                value: hsv.saturation,
                gradient: [
                  hsv.withSaturation(0).toColor(),
                  hsv.withSaturation(1).toColor(),
                ],
                onChanged: (f) => gCustomHsv.value = hsv.withSaturation(f),
              ),
              SizedBox(height: 16 * k),
              _SliderRow(
                label: 'Яркость',
                valueText: '${(hsv.value * 100).round()}%',
                value: hsv.value,
                gradient: [
                  hsv.withValue(0).toColor(),
                  hsv.withValue(1).toColor(),
                ],
                onChanged: (f) => gCustomHsv.value = hsv.withValue(f),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.valueText,
    required this.value,
    required this.gradient,
    required this.onChanged,
  });
  final String label;
  final String valueText;
  final double value;
  final List<Color> gradient;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: rubik(14 * k, weight: 800, color: kInk)),
            const Spacer(),
            Text(valueText,
                style: rubik(14 * k, weight: 800, color: kInkMuted)),
          ],
        ),
        SizedBox(height: 7 * k),
        _GradientSlider(value: value, gradient: gradient, onChanged: onChanged),
      ],
    );
  }
}

/// Ползунок с градиентной дорожкой (тон/насыщенность/яркость).
class _GradientSlider extends StatelessWidget {
  const _GradientSlider({
    required this.value,
    required this.gradient,
    required this.onChanged,
  });
  final double value;
  final List<Color> gradient;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    // Палец на планшете тот же, но дорожка в 28 точек посреди крупной
    // панели теряется — растёт вместе с интерфейсом.
    final k = context.ui.s;
    final h = 28.0 * k, thumb = 26.0 * k;
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        void setFrom(double dx) => onChanged((dx / w).clamp(0.0, 1.0));
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => setFrom(d.localPosition.dx),
          onHorizontalDragUpdate: (d) => setFrom(d.localPosition.dx),
          child: SizedBox(
            height: h,
            width: double.infinity,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(h / 2),
                      gradient: LinearGradient(colors: gradient),
                      border: Border.all(color: kOutline, width: 2.5),
                    ),
                  ),
                ),
                Positioned(
                  left: (value * (w - thumb)).clamp(0.0, w - thumb),
                  top: (h - thumb) / 2,
                  child: Container(
                    width: thumb,
                    height: thumb,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      border: Border.all(color: kOutline, width: 3),
                      boxShadow: const [
                        BoxShadow(color: Color(0x55000000), blurRadius: 4),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
