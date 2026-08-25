import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/snake_skin.dart';
import '../models/snake_view.dart';
import '../state/settings_store.dart';
import '../theme.dart';
import 'live_snake_preview.dart';

const List<(SnakeView, String)> _kViewOptions = [
  (SnakeView.thirdPerson, 'От 3-го лица'),
  (SnakeView.firstPerson, 'От 1-го лица'),
  (SnakeView.topDown, 'Сверху (2.5D)'),
];

/// Подпись-заголовок раздела настроек.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 12),
        child: Text(text,
            style: const TextStyle(
              color: Color(0xFF9FB6C6),
              fontSize: 14,
              fontWeight: FontWeight.w600,
              letterSpacing: 1,
            )),
      );
}

/// Простая кнопка выбора вида камеры (без рендера) — radio + подпись.
class _ViewButton extends StatelessWidget {
  const _ViewButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0x2237E0C8) : kPanel,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? kAccent : kPanelBorder,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color: selected ? kAccent : const Color(0xFF44586A),
                size: 22,
              ),
              const SizedBox(width: 14),
              Text(label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  )),
            ],
          ),
        ),
      ),
    );
  }
}

/// Квадрат-расцветка в сетке: градиент тела + точка-голова (или иконка для
/// «своего цвета»); выбранный обведён акцентом с галочкой.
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
    const size = 62.0;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [skin.bodyLight, skin.bodyDark],
          ),
          border: Border.all(
            color: selected ? kAccent : const Color(0x33FFFFFF),
            width: selected ? 3 : 1.5,
          ),
          boxShadow: selected
              ? const [BoxShadow(color: Color(0x6637E0C8), blurRadius: 8)]
              : null,
        ),
        child: Center(
          child: icon != null
              ? Icon(icon, color: Colors.white, size: 24)
              : (selected
                  ? const Icon(Icons.check_rounded,
                      color: Colors.white, size: 26)
                  : Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                          shape: BoxShape.circle, color: skin.head),
                    )),
        ),
      ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Настройки'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const _SectionHeader('Вид камеры'),
            // Простые кнопки-переключатели ракурса.
            ValueListenableBuilder<SnakeView>(
              valueListenable: gView,
              builder: (context, v, _) => Column(
                children: [
                  for (final o in _kViewOptions)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _ViewButton(
                        label: o.$2,
                        selected: v == o.$1,
                        onTap: () => gView.value = o.$1,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const _SectionHeader('Размер поля (классика)'),
            // В режиме «Уровни» размер задаёт сам уровень — настройка на него
            // не влияет, о чём и говорит подпись секции.
            ValueListenableBuilder<int>(
              valueListenable: gClassicSize,
              builder: (context, size, _) => Column(
                children: [
                  for (final o in kClassicSizes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _ViewButton(
                        label: '${o.$2}  ·  ${o.$1}×${o.$1}',
                        selected: size == o.$1,
                        onTap: () => gClassicSize.value = o.$1,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const _SectionHeader('Цвет змейки'),
            // Большой ЖИВОЙ предпросмотр выбранной расцветки (модель, как в игре).
            Center(
              child: AnimatedBuilder(
                animation: Listenable.merge([gSkinIndex, gCustomHsv]),
                builder: (context, _) => LiveSnakePreview(
                    skin: currentSkin(),
                    // Адаптивная ширина: не шире доступной области.
                    width:
                        math.min(320, MediaQuery.of(context).size.width - 40),
                    height: 150),
              ),
            ),
            const SizedBox(height: 16),
            // Сетка квадратиков-расцветок (8 пресетов + «свой цвет»).
            ValueListenableBuilder<int>(
              valueListenable: gSkinIndex,
              builder: (context, selected, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (var i = 0; i < kSnakeSkins.length; i++)
                        _ColorSquare(
                          skin: kSnakeSkins[i],
                          selected: i == selected,
                          onTap: () => gSkinIndex.value = i,
                        ),
                      // «Свой цвет» — квадрат текущего HSV с иконкой палитры.
                      ValueListenableBuilder<HSVColor>(
                        valueListenable: gCustomHsv,
                        builder: (context, hsv, _) => _ColorSquare(
                          skin: skinFromHsv(hsv),
                          selected: selected == kCustomIndex,
                          icon: Icons.palette_outlined,
                          onTap: () => gSkinIndex.value = kCustomIndex,
                        ),
                      ),
                    ],
                  ),
                  if (selected == kCustomIndex) ...[
                    const SizedBox(height: 18),
                    const _HsvPanel(),
                  ],
                ],
              ),
            ),
          ],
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
    return ValueListenableBuilder<HSVColor>(
      valueListenable: gCustomHsv,
      builder: (context, hsv, _) {
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xCC0A1C2A),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: kPanelBorder),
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
              const SizedBox(height: 16),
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
              const SizedBox(height: 16),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label,
                style: const TextStyle(
                    color: Color(0xFFAFC4D2), fontSize: 13)),
            const Spacer(),
            Text(valueText,
                style: const TextStyle(
                    color: kAccent,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
          ],
        ),
        const SizedBox(height: 7),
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
    const h = 28.0, thumb = 26.0;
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
                      border: Border.all(color: const Color(0x33000000)),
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
                      border: Border.all(color: const Color(0xFF0A1622), width: 3),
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
