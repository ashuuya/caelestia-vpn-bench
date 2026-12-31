# Caelestia VPN Bench

Нативное приложение Caelestia для замера задержки и скорости прямого канала и VPN-туннелей, выбора лучшего подключения и истории замеров. Функциональный паритет с `caelestia-vpn-bench` v1.12.0.

Отображаемое имя — Caelestia VPN Bench. Технические имена и каталоги установленной второй копии содержат суффикс `-2`, чтобы она могла работать рядом с оригинальным Python-приложением и не трогать его файлы, конфиг и состояние.

Стек: Qt 6 / QML / Quickshell для интерфейса, C++17 / Qt 6 (Core, Network, Sql) для демона и CLI, SQLite для статистики. Цвета, шрифты, отступы и анимации — только из палитры и токенов Caelestia.

## Состав

- `shell.qml`, `MainWindow.qml`, `PageBench.qml`, `PageStatistics.qml`, `PageSettings.qml` — окно Caelestia и страницы.
- `App.qml`, `Backend.qml`, `I18n.qml`, `Colours.qml` — состояние, сокетный клиент, RU/EN, палитра.
- `SpeedGauge.qml`, `GaugeRing.qml`, `GaugeMetric.qml`, `GaugeProgress.qml`, `GaugeChart.qml`, `GaugeMath.js`, `Heatmap.qml`, `ResultsTable.qml`, `DayDetail.qml`, `KpiCard.qml`, `Card.qml`, `Rail.qml`, `Cs*.qml` — прибор (метрики ping/jitter в строке, кольца на `QtQuick.Shapes` рядом с графиком текущей фазы, голова на `MaterialShape` со свечением вне Canvas, волновая полоса с морфом linear↔wavy), хитмапы, таблицы и компоненты.
- `backend/` — демон `caelestia-vpn-bench-2d`: обнаружение каналов, замеры, возврат сети, настройки, SQLite-статистика и экспорт.
- `cli/main.cpp` — `caelestia-vpn-bench-2ctl`.
- `bin/`, `data/`, `extern/caelestia-palette/`, `compat/Caelestia/Images/` — враппер, desktop-файл, иконка, сабмодуль палитры и shim `ImageAnalyser` (враппер подключает его через `QML_IMPORT_PATH`, если в системе нет модуля `Caelestia.Images`).

Требования и критерии приёмки — в `../docs/SPEC.md`; дизайн-специфика — в `../DESIGN.md`; read-only копия оригинала — в `../docs/reference/caelestia-vpn-bench/`.

## Сборка и установка

```sh
./setup.sh
cmake -S . -B build -DCMAKE_INSTALL_PREFIX="$HOME/.local"
cmake --build build
cmake --install build
```

`setup.sh` делает `git init` и подключает палитру сабмодулем `extern/caelestia-palette`. Установка кладёт QML в `~/.local/share/caelestia-vpn-bench-2`, бинарники `caelestia-vpn-bench-2d` и `caelestia-vpn-bench-2ctl` в `bin`, враппер `caelestia-vpn-bench-2`, `.desktop` `caelestia-vpn-bench-2.desktop` и иконку `caelestia-vpn-bench-2.svg`.

## CLI

```sh
caelestia-vpn-bench-2ctl status [--json]
caelestia-vpn-bench-2ctl list
caelestia-vpn-bench-2ctl run [--only id,id] [--vpn-only] [--preset balanced|latency|throughput] \
    [--direct-mode yandex_ru|eu_unified] [--fast] [--apply-best] [--mode selective|full] [--json]
caelestia-vpn-bench-2ctl switch-best [--preset ...] [--mode selective|full]
caelestia-vpn-bench-2ctl switch --target <id> [--mode selective|full]
caelestia-vpn-bench-2ctl clear
caelestia-vpn-bench-2ctl version
```

Демон запускается по требованию клиентом, владеет Unix-сокетом в runtime-каталоге, `bench.lock`, замерами, состоянием и статистикой и завершается после простоя без клиентов и активного замера. Конфиг и состояние — в `~/.config/caelestia-vpn-bench-2/` и `~/.local/state/caelestia-vpn-bench-2/`. Оригинальный исходный каталог `/data/Projects/caelestia-vpn-bench/`, его установленные файлы, конфиг и состояние не изменяются.

## Палитра

Сабмодуль отдаёт синглтон `CaelestiaPalette`; импорт обычный, без алиаса:

```qml
import "extern/caelestia-palette"

readonly property var palette: CaelestiaPalette
```

Имя синглтона и версию сверять с `extern/caelestia-palette/qmldir`. При обновлении сабмодуля обновить список файлов палитры в `CMakeLists.txt`.

Приложение не запускать без просьбы владельца.
