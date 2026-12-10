# Snake 3D

The classic snake game in 3D, built with Flutter on top of **tiny3d**, my own 3D engine.
Crawl across a floating island, eat apples, grow longer and don't hit the edge or your own tail.

![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white)
![Platforms](https://img.shields.io/badge/Android%20·%20iOS%20·%20macOS%20·%20Windows%20·%20Linux%20·%20Web-555)

<p>
  <img src="docs/screenshots/01_play.jpg" width="49%" alt="Third-person view">
  <img src="docs/screenshots/03_map.jpg" width="49%" alt="Whole map from above">
  <img src="docs/screenshots/05_night.jpg" width="49%" alt="Night with fireflies">
  <img src="docs/screenshots/06_seasons.jpg" width="49%" alt="Seasons">
</p>

## Features

- **Three camera views**: third person, the whole map from above (like the classic 2D snake), and a top-down camera that follows the head.
- **A living island**: day and night follow the device clock, seasons follow the calendar (blossoms, falling leaves, snow). At night the island glows with fireflies and lights.
- **Five control schemes**: tap left/right, tap around the head, swipes, on-screen arrows and a floating joystick. Each one adapts to the current camera, and a second turn in one step is queued.
- **Make it yours**: eight snake colors plus a custom color, four field sizes from 11×11 to 27×27, and a best score saved for each size.
- Works offline on phones, tablets and desktops. Keyboard support: arrows / WASD, `P` or `Space` to pause, `V` to switch the camera.

## Tech stack

| Area | Used |
|---|---|
| UI | Flutter, custom HUD and menus, responsive layouts for phone / tablet / desktop |
| 3D | [tiny3d](#engine): scene graph, cameras, lighting, fog, glTF models |
| Rendering | CPU software rasterizer: native C through `dart:ffi` on desktop and mobile, WebAssembly on the web, pure Dart fallback |
| State and storage | Small store classes (`lib/state`), `shared_preferences` |
| Tests | Unit, widget and integration tests (29 test files) |

## Project structure

```
lib/
├── game/     # SnakeGame (extends Engine3D), arena builder, seasons, time of day, night effects
├── models/   # grid cells, levels, skins, camera views, control schemes
├── state/    # settings, audio, sky and model stores
└── ui/       # home, game, settings, splash screen, control tutorial
```

## Engine

The game runs on **tiny3d**, a reusable 3D engine for Flutter that I am building in a separate
repository. It is connected as a path dependency (`tiny3d: path: ../tiny3d`) and is not public yet,
so this repository cannot be built on its own for now.

## Run

```bash
flutter pub get
flutter run -d macos     # or windows / linux / chrome / an Android or iOS device
flutter test
```
