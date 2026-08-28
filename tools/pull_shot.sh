#!/usr/bin/env bash
# ============================================================================
# Достать кадр, выведенный снимком в stdout (GS_DUMP), и сохранить в PNG
# ============================================================================
#
# Нужен там, где файл забрать НЕЛЬЗЯ: на телефоне `flutter test` сносит пакет
# сразу после прогона, и `adb run-as` его уже не находит, а писать в общее
# хранилище Android без разрешений приложение не может. Поэтому кадр приезжает
# через лог.
#
#   bash tools/pull_shot.sh out.png -d RZCW11N3PFJ --dart-define=GS_DUMP=711
#
# Всё после имени файла уходит в `flutter test` как есть.
set -euo pipefail

out="${1:?укажите имя выходного PNG}"
shift

log="$(mktemp)"
trap 'rm -f "$log"' EXIT

flutter test integration_test/gpu_frame_shot_test.dart "$@" 2>&1 | tee "$log"

# Вырезаем ровно то, что между маркерами, и склеиваем обратно. Маркеры печатает
# сам тест; без GS_DUMP их не будет — об этом и говорим.
if ! grep -q 'gpu-shot/png:begin' "$log"; then
  echo
  echo "✗ в выводе нет кадра: передайте --dart-define=GS_DUMP=<ширина>"
  exit 1
fi

size="$(sed -n 's/.*gpu-shot\/png:begin \([0-9x]*\)\].*/\1/p' "$log" | head -1)"
sed -n '/gpu-shot\/png:begin/,/gpu-shot\/png:end/p' "$log" \
  | sed '1d;$d' \
  | tr -d '\r\n ' \
  | base64 --decode > "$out"

echo
echo "✓ кадр $size сохранён в $out ($(wc -c < "$out") байт)"
