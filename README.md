# Caelestia VPN Bench

Нативное приложение Caelestia для замера задержки и скорости прямого канала и VPN-туннелей, выбора лучшего подключения и истории замеров. Функциональный паритет с `caelestia-vpn-bench` v1.12.0.

Стек: Qt 6 / QML / Quickshell для интерфейса, C++17 / Qt 6 (Core, Network, Sql) для демона и CLI, SQLite для статистики. Цвета, шрифты, отступы и анимации — только из палитры и токенов Caelestia.

## Состав

- `shell.qml`, `MainWindow.qml`, `PageBench.qml`, `PageStatistics.qml`, `PageSettings.qml` — окно Caelestia и страницы.
- `App.qml`, `Backend.qml`, `I18n.qml`, `Colours.qml` — состояние, сокетный клиент, RU/EN, палитра.
- `SpeedGauge.qml`, `Heatmap.qml`, `ResultsTable.qml`, `DayDetail.qml`, `KpiCard.qml`, `Card.qml`, `Rail.qml`, `Cs*.qml` — прибор, хитмапы, таблицы и компоненты.
- `backend/` — демон `caelestia-vpn-benchd`: обнаружение каналов, замеры, возврат сети, настройки, SQLite-статистика и экспорт.
- `cli/main.cpp` — `caelestia-vpn-benchctl`.
- `bin/`, `data/`, `extern/caelestia-palette/` — враппер, desktop-файл, иконка, сабмодуль палитры.

Требования и критерии приёмки — в `../docs/SPEC.md`; дизайн-специфика — в `../DESIGN.md`; read-only копия оригинала — в `../docs/reference/caelestia-vpn-bench/`.

## Сборка и установка

```sh
./setup.sh
cmake -S . -B build -DCMAKE_INSTALL_PREFIX="$HOME/.local"
cmake --build build
cmake --install build
```

`setup.sh` делает `git init` и подключает палитру сабмодулем `extern/caelestia-palette`. Установка кладёт QML в `~/.local/share/caelestia-vpn-bench`, бинарники `caelestia-vpn-benchd` и `caelestia-vpn-benchctl` в `bin`, враппер `caelestia-vpn-bench`, `.desktop` и иконку.

## CLI

```sh
caelestia-vpn-benchctl status [--json]
caelestia-vpn-benchctl list
caelestia-vpn-benchctl run [--only id,id] [--vpn-only] [--preset balanced|latency|throughput] \
    [--direct-mode yandex_ru|eu_unified] [--fast] [--apply-best] [--mode selective|full] [--json]
caelestia-vpn-benchctl switch-best [--preset ...] [--mode selective|full]
caelestia-vpn-benchctl clear
caelestia-vpn-benchctl version
```

Демон запускается по требованию клиентом, владеет Unix-сокетом в runtime-каталоге, `bench.lock`, замерами, состоянием и статистикой и завершается после простоя без клиентов и активного замера. Конфиг и состояние — в `~/.config/caelestia-vpn-bench/` и `~/.local/state/caelestia-vpn-bench/`. Оригинальный исходный каталог `/data/Projects/caelestia-vpn-bench/` не изменяется.

## Палитра

Сабмодуль отдаёт синглтон `CaelestiaPalette`; импорт обычный, без алиаса:

```qml
import "extern/caelestia-palette"

readonly property var palette: CaelestiaPalette
```

Имя синглтона и версию сверять с `extern/caelestia-palette/qmldir`. При обновлении сабмодуля обновить список файлов палитры в `CMakeLists.txt`.

Приложение не запускать без просьбы владельца.
