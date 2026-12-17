// SPDX-License-Identifier: GPL-3.0-or-later
// Full RU->EN table and fragment rules from the original v1.12.0 i18n data.
var exact = {
  "Замер": "Benchmark",
  "Настройки": "Settings",
  "О программе": "About",
  "Подключения": "Connections",
  "ПОДКЛЮЧЕНИЕ": "CONNECTION",
  "ВЫХОД": "EXIT",
  "ПИНГ": "PING",
  "ПИНГ / ДЖИТТЕР": "PING / JITTER",
  "TTFB": "TTFB",
  "↓ СКАЧИВАНИЕ": "↓ DOWNLOAD",
  "↑ ОТДАЧА": "↑ UPLOAD",
  "БАЛЛ": "SCORE",
  "▶ Запустить замер": "▶ Run benchmark",
  "■ Остановить": "■ Stop",
  "★ Лучший VPN": "★ Best VPN",
  "Тест": "Test",
  "Снять": "None",
  "Очистить": "Clear",
  "Проверить эту точку": "Test this target",
  "Включить этот VPN": "Enable this VPN",
  "Отключить VPN": "Disable VPN",
  "Активен сейчас": "Currently active",
  "Действия для этой точки (или правый клик по строке)": "Actions for this target (or right-click the row)",
  "Не проверялся": "Not tested yet",
  "Пропуск в групповом замере": "Skipped in batch run",
  "В очереди на замер…": "Queued for benchmark…",
  "Выполняется измерение…": "Measuring…",
  "Остановлено пользователем": "Stopped by user",
  "Эталон": "Baseline",
  "Эталон ISP": "ISP baseline",
  "Прямой маршрут провайдера": "Direct provider route",
  "Каналы: {checked}/{total}": "Targets: {checked}/{total}",
  "Выбрать подключения для группового замера": "Select targets for the batch run",
  "Все": "All",
  "Только VPN": "VPN only",
  "Рейтинг:": "Rating:",
  "Режим:": "Mode:",
  "Баланс": "Balanced",
  "Мин. пинг": "Min ping",
  "Скорость": "Speed",
  "Selective": "Selective",
  "Full": "Full",
  "Автовкл. лучшего": "Auto-best",
  "⚡ Быстрый": "⚡ Fast",
  "Поток (0–600 Мбит/с):": "Throughput (0–600 Mbit/s):",
  "● Идёт замер…": "● Benchmark running…",
  "● Переключение…": "● Switching…",
  "Автовыбор и переключение VPN": "Automatic VPN selection and switching",
  "Управление тем, как утилита выбирает и включает лучший туннель.": "Controls how the tool picks and enables the best tunnel.",
  "Параметры измерения скорости и пинга": "Speed and ping measurement parameters",
  "Сохранённые данные": "Stored data",
  "Интерфейс": "Interface",
  "Язык интерфейса": "Interface language",
  "Сразу включать лучший VPN после замера": "Enable the best VPN right after the benchmark",
  "Если выключено — утилита возвращает ровно то подключение (или режим Без VPN), что было активно до старта": "When off, the tool restores exactly the connection (or No VPN state) that was active before the run",
  "Целевой режим при включении VPN": "Target mode when enabling a VPN",
  "Синхронизирует и живой системный туннель, и выбранную карточку в меню Caelestia Shell": "Syncs both the live system tunnel and the selected card in the Caelestia Shell menu",
  "Критерий определения лучшего VPN": "Criterion for choosing the best VPN",
  "Selective (повседневный)": "Selective (everyday)",
  "Full (весь трафик)": "Full (all traffic)",
  "Длительность фаз Download и Upload": "Download and Upload phase duration",
  "12 потоков DL и 10 потоков UL с отсечкой прогрева TCP Slow-Start после TLS-рукопожатия": "12 DL and 10 UL streams with TCP Slow-Start warmup cut after the TLS handshake",
  "Узел замера прямого канала (Без VPN · enp34s0)": "Direct-channel measurement node (No VPN · enp34s0)",
  "По умолчанию берёт ближайший региональный узел Яндекс CDN для честной проверки тарифа провайдера": "By default uses the nearest regional Yandex CDN node for an honest provider-plan check",
  "Очистить сохранённые результаты замеров": "Clear saved benchmark results",
  "Удаляет локальный кэш таблицы (~/.local/state/caelestia-vpn-bench/last-results.json)": "Removes the local table cache (~/.local/state/caelestia-vpn-bench/last-results.json)",
  "В каком режиме включать VPN кнопками «Лучший VPN» и «Включить»": "Which mode to use for the «Best VPN» and «Enable» buttons",
  "Русский": "Русский",
  "English": "English",
  "Обновить список VPN-профилей и состояние сети (Ctrl+R)": "Refresh the VPN profile list and network state (Ctrl+R)",
  "Сначала выполните замер хотя бы одного VPN": "Run a benchmark for at least one VPN first",
  "Сначала выполните замер хотя бы одного VPN-туннеля": "Run a benchmark for at least one VPN tunnel first",
  "Нажмите «Запустить замер» или «Тест» в нужной строке": "Press «Run benchmark» or «Test» in the desired row",
  "Выберите хотя бы один канал в меню «Каналы»": "Select at least one target in the «Targets» menu",
  "Сохранённые результаты замеров очищены": "Saved benchmark results cleared",
  "Останавливаем замер и возвращаем исходный VPN перед закрытием…": "Stopping the benchmark and restoring the original VPN before closing…",
  "Остановка замера и возврат исходного подключения…": "Stopping the benchmark and restoring the original connection…",
  "Подготовка к измерению…": "Preparing to measure…",
  "Подготовка…": "Preparing…",
  "—": "—",
  "…": "…",
  "На время замера выбранные VPN-туннели поочерёдно поднимаются в режиме Full (по 1 разу на сервер без дублирования пар Selective/Full), после чего исходное состояние сети восстанавливается автоматически.": "During the run the selected VPN tunnels are brought up one by one in Full mode (each server once, no Selective/Full duplicates), then the original network state is restored automatically.",
  "Интерфейс и подписи переключаются сразу, без перезапуска приложения.": "The interface and all labels switch instantly, no app restart needed.",
  "Баланс (рекомендуется)": "Balanced (recommended)",
  "Минимум пинга и отклик": "Minimum ping and responsiveness",
  "Максимум скорости": "Maximum speed",
  "70% Download · 15% Upload · 15% Пинг": "70% Download · 15% Upload · 15% Ping",
  "Стандартный (прогрев + 5 с замера)": "Standard (warmup + 5 s measured)",
  "Быстрый (прогрев + 3.2 с замера)": "Fast (warmup + 3.2 s measured)",
  "Яндекс CDN (региональный РФ)": "Yandex CDN (RU regional)",
  "Зарубежный узел (Clouvider EU — прямое сравнение с Европой)": "Foreign node (Clouvider EU - direct comparison with Europe)",
  "RU · Яндекс CDN": "RU · Yandex CDN",
  "RU · Провайдер": "RU · Provider",
  "Selectel РФ + Clouvider": "Selectel RU + Clouvider",
  "Ошибка измерения Download": "Download measurement error",
  "Ошибка измерения Upload": "Upload measurement error",
  "Ошибка измерения пинга": "Ping measurement error",
  "Не удалось получить подтверждение HTTP 200 при тесте Upload": "Upload test did not get HTTP 200 confirmation",
  "Не удалось получить поток Download от тестового узла": "Failed to get a Download stream from the test node",
  "Не выбрано ни одного подключения для проверки.": "No connections selected for testing.",
  "Другой экземпляр проверки скорости уже выполняется.": "Another benchmark instance is already running.",
  "Прямое подключение не является VPN-туннелем.": "The direct connection is not a VPN tunnel.",
  "Отключение VPN для замера прямого канала…": "Disabling VPN to measure the direct channel…",
  "Проверка узла выхода и подбор ближайшего CDN…": "Checking the exit node and picking the nearest CDN…",
  "Тариф РФ (Яндекс CDN — ближайший региональный узел)": "Provider plan (Yandex CDN - nearest regional node)",
  "Сохранить параметры переключения": "Save switching settings",
  "Записывает эту группу в settings.json сразу, не дожидаясь выхода": "Writes this group to settings.json right away, no need to quit",
  "Сохранить параметры замера": "Save benchmark settings",
  "Записывает длительность фаз и узел прямого канала в settings.json": "Writes the phase duration and direct-channel target to settings.json",
  "Параметры переключения сохранены": "Switching settings saved",
  "Параметры замера сохранены": "Benchmark settings saved",
  "Не удалось сохранить параметры переключения": "Could not save switching settings",
  "Не удалось сохранить параметры замера": "Could not save benchmark settings",
  "Шкала: 0 — %s Мбит/с": "Scale: 0 — %s Mbit/s",
  "Пинг": "Ping",
  "Джиттер": "Jitter",
  "Внешнее кольцо · RTT": "Outer ring · RTT",
  "Внутреннее кольцо · джиттер": "Inner ring · jitter",
  "отлично": "excellent",
  "хорошо": "good",
  "так себе": "fair",
  "плохо": "poor",
  "Статистика": "Statistics",
  "Обзор": "Overview",
  "Лидерборд": "Leaderboard",
  "Лоб в лоб": "Head to head",
  "Провайдер": "Provider",
  "Лучший день": "Best day",
  "Лучший провайдер": "Best provider",
  "Медиана ↓": "Median ↓",
  "Тренд недели": "Week trend",
  "Свежесть": "Freshness",
  "Год": "Year",
  "Всё, включая Direct": "All, incl. Direct",
  "Только Direct": "Direct only",
  "Год: медиана score по дням": "Year: daily score median",
  "Чем ярче клетка, тем выше балл. Клик по дню — детали за этот день.": "The brighter the cell, the higher the score. Click a day for details.",
  "за год": "last year",
  "Часы × дни недели: медиана ↓": "Hours × weekdays: median ↓",
  "Истории пока нет — сделайте прогон замера": "No history yet — run a benchmark",
  "{n} зам. · score {s}": "{n} samples · score {s}",
  "{n} дн. с прогонами": "{n} days with runs",
  "{n} зам.": "{n} samples",
  "score {s}": "score {s}",
  "{v} Мбит/с": "{v} Mbit/s",
  "↑ {v} Мбит/с": "↑ {v} Mbit/s",
  "{v} %": "{v} %",
  "к прошлой неделе": "vs last week",
  "только что": "just now",
  "{n} мин назад": "{n} min ago",
  "{n} ч назад": "{n} h ago",
  "{n} дн назад": "{n} d ago",
  "нет данных": "no data",
  "Пн": "Mo",
  "Вт": "Tu",
  "Ср": "We",
  "Чт": "Th",
  "Пт": "Fr",
  "Сб": "Sa",
  "Вс": "Su",
  "янв": "Jan",
  "фев": "Feb",
  "мар": "Mar",
  "апр": "Apr",
  "май": "May",
  "июн": "Jun",
  "июл": "Jul",
  "авг": "Aug",
  "сен": "Sep",
  "окт": "Oct",
  "ноя": "Nov",
  "дек": "Dec",
  "Закрыть": "Close",
  "пинг": "ping",
  "балл": "score",
  "↓ медиана": "↓ median",
  "↑ медиана": "↑ median",
  "Данных за этот день нет": "No data for this day",
  "Медиана": "Median",
  "Все замеры": "All runs",
  "время": "time",
  "{n} зам. · медиана за день": "{n} samples · daily median",
  "Ошибка: {e}": "Error: {e}",
  "Рейтинг провайдеров": "Provider ranking",
  "Сортировка": "Sorting",
  "замеров": "samples",
  "Балл": "Score",
  "пинг {v} мс": "ping {v} ms",
  "джиттер {v} мс": "jitter {v} ms",
  "потери {v} %": "loss {v} %",
  "последний замер {d}": "last run {d}",
  "мало данных: меньше {n} замеров": "little data: fewer than {n} samples",
  "Медианы за год по всем замерам. «*» — меньше {n} замеров, такой строке рано в рейтинг.": "Yearly medians over all samples. «*» — fewer than {n} samples; too early to rank.",
  "За год замеров нет — сделайте прогон замера": "No samples for the year — run a benchmark",
  "По какому столбцу сортировать рейтинг": "Which column to sort the ranking by",
  "Выгрузить замеры в CSV или JSON": "Export samples to CSV or JSON",
  "Выгрузка не удалась: {e}": "Export failed: {e}",
  "Выгружено строк: {n} → {p}": "Exported rows: {n} → {p}",
  "Два провайдера против друг друга": "Two providers head to head",
  "Первый": "First",
  "Второй": "Second",
  "Канал, который сравниваем": "Channel being compared",
  "Канал, с которым сравниваем": "Channel to compare against",
  "метрика": "metric",
  "разница": "difference",
  "Выберите два разных провайдера": "Pick two different providers",
  "Выбран один и тот же провайдер — сравнивать нечего": "The same provider is selected on both sides — nothing to compare",
  "{a} лучше в {x} дн., {b} — в {y} дн., поровну {z}": "{a} better on {x} days, {b} on {y}, tie on {z}",
  "Парных дней: {n} — только дни, когда оба канала замерялись в одну дату.": "Paired days: {n} — only days when both channels were measured on the same date.",
  "Медиана разницы балла по этим дням: {v}": "Median score difference across those days: {v}",
  "Мало парных дней — вывод предварительный.": "Few paired days — the conclusion is preliminary.",
  "Парных дней нет: каналы замерялись в разные даты.": "No paired days: the channels were measured on different dates.",
  "Счёт по дням не считается, сравнивайте медианы выше.": "Day score is not counted; compare the medians above.",
  "джиттер": "jitter",
  "потери": "loss",
  "▲ — у первого больше, ▼ — меньше; зелёная — лучше для первого, красная — хуже; = — одинаково": "▲ — the first is higher, ▼ — lower; green — better for the first, red — worse; = — equal",
  "ед.": "unit",
  "Мбит/с": "Mbit/s",
  "мс": "ms",
  "%": "%",
  "/100": "/100",
  "скорость ↓": "speed ↓",
  "скорость ↑": "speed ↑",
  "Один канал: как он держится": "One channel over time",
  "Канал": "Channel",
  "Канал, который разбираем": "Channel being profiled",
  "Выберите канал": "Pick a channel",
  "История по дням: медиана балла за день": "History by day: median score per day",
  "Часы × дни недели: медиана балла": "Hours × weekdays: median score",
  "медиана за год": "median over the year",
  "Замеров по этому каналу нет.": "No measurements for this channel yet.",
  "Скорость ↓": "Speed ↓",
  "Скорость ↑": "Speed ↑",
  "Замеров": "Runs",
  "{n} дн. с замерами": "{n} days with runs",
  "Лучший день: {d} · {v}": "Best day: {d} · {v}",
  "неудачных замеров: {n}": "failed measurements: {n}",
  "мало замеров: меньше {n}": "few measurements: fewer than {n}"
};
var rules = [
  [
    "Обновлено · Уникальных VPN: ",
    "Updated · Unique VPNs: "
  ],
  [
    "Обновлено: ",
    "Updated: "
  ],
  [
    "Лучший: ",
    "Best: "
  ],
  [
    "Балл ",
    "Score "
  ],
  [
    "Пинг ",
    "Ping "
  ],
  [
    "Активно: ",
    "Active: "
  ],
  [
    "Идёт замер…",
    "Benchmark running…"
  ],
  [
    "Переключение…",
    "Switching…"
  ],
  [
    "Переключение сети на «",
    "Switching network to «"
  ],
  [
    "Переключение системы на «",
    "Switching system to «"
  ],
  [
    "Переключить систему и Caelestia на «",
    "Switch system and Caelestia to «"
  ],
  [
    "Включён лучший VPN: ",
    "Best VPN enabled: "
  ],
  [
    "Замер завершён · Сеть: ",
    "Benchmark finished · Network: "
  ],
  [
    "Остановлено · Сеть возвращена: ",
    "Stopped · Network restored: "
  ],
  [
    "Ошибка переключения: ",
    "Switch error: "
  ],
  [
    "Ошибка: ",
    "Error: "
  ],
  [
    "Потери пакетов: ",
    "Packet loss: "
  ],
  [
    "Без VPN (Прямое · ",
    "No VPN (Direct · "
  ],
  [
    "% от прямого",
    "% of direct"
  ],
  [
    "РФ-сайты в Full закрыты",
    "RU sites blocked in Full"
  ],
  [
    "· Профиль 1",
    "· Profile 1"
  ],
  [
    "· Частота USB: ",
    "· USB polling rate: "
  ],
  [
    "Мбит/с",
    "Mbit/s"
  ],
  [
    " мс",
    " ms"
  ],
  [
    "мс",
    "ms"
  ],
  [
    "Гц",
    "Hz"
  ],
  [
    "Каналы: ",
    "Targets: "
  ],
  [
    "Версия ",
    "Version "
  ],
  [
    "· Python 3 + GTK4 / Libadwaita · 0 фоновых демонов",
    "· Python 3 + GTK4 / Libadwaita · 0 background daemons"
  ],
  [
    "★ Включить: ",
    "★ Enable: "
  ],
  [
    "Лучший VPN по рейтингу · ",
    "Best VPN by rating · "
  ],
  [
    "Не удалось поднять туннель ",
    "Failed to bring the tunnel up "
  ],
  [
    "Переключение на лучший VPN (",
    "Switching to the best VPN ("
  ],
  [
    "Возврат исходного состояния сети (",
    "Restoring the original network state ("
  ],
  [
    "DNS не вернул IPv4 для ",
    "DNS returned no IPv4 for "
  ],
  [
    " не ответил на серию замеров пинга",
    " did not answer the ping series"
  ],
  [
    "Подъём туннеля ",
    "Bringing the tunnel up "
  ],
  [
    "Скачивание (",
    "Download ("
  ],
  [
    "Отдача (",
    "Upload ("
  ],
  [
    "прогрев ",
    "warmup "
  ],
  [
    "замер ",
    "measured "
  ],
  [
    "Узел ",
    "Node "
  ],
  [
    ", код ",
    ", code "
  ],
  [
    "(прогрев ×",
    "(warmup ×"
  ],
  [
    "(замер ×",
    "(measured ×"
  ]
];
