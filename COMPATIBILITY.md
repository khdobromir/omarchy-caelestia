# Совместимость с Omarchy

## Исходное окружение этапа 4

Пакеты сверены в локальной системе 6 декабря 2026 года. Результаты испытаний по этапам приводятся отдельно.

| Компонент | Установленная версия |
| --- | --- |
| Omarchy | `omarchy-dev 4.6.0.r8899.g8b52200-1` |
| Hyprland | `0.57.2-12` |
| Quickshell | `0.3.2.r7.g2b4501a-15` |
| Qt Base и Wayland | `6.12.1-1` |
| Omasnap | `1.27.0-1` |
| GPU Screen Recorder | `6.2.1-1` |

## Системные интерфейсы

| Функция | Контракт установленной версии |
| --- | --- |
| Профиль сеанса | Hyprland Lua `o.rebind`, пользовательские toggles, IPC Quickshell; Omarchy bar, dock и notifications управляются собственными командами Omarchy. |
| Захват | `omarchy capture screenshot` делегирует Omasnap; `omasnap --file PATH` открывает готовое изображение для редактирования и вывода. `omarchy capture text` и `omarchy capture qr` используют собственный захват и передают результат в буфер. |
| Запись | `omarchy capture screenrecording --status`, `--stop-recording`, `--fullscreen`, `--with-desktop-audio`, `--with-microphone-audio`. Штатная команда сериализует запуск и управляет выбранным backend. `OMARCHY_SCREENRECORD_DIR` переопределяет каталог. |
| Idle | `omarchy toggle idle stay-awake` и `allow-idle`. Служба `omarchy.idle` наблюдает `~/.local/state/omarchy/indicators/stay-awake`. |
| Буфер | `omarchy.clipboard` хранит `~/.local/state/omarchy/clipboard-history.json` и изображения в `omarchy/clipboard-images` под каталогом XDG state. Штатный плагин владеет писателями и фильтрацией чувствительных записей. |
| Меню | `omarchy-menu summon ROUTE`, системный `default/omarchy/omarchy-menu.jsonc` и пользовательский `extensions/omarchy-menu.jsonc`. Плагин объединяет каталоги, вычисляет guards и вызывает динамические providers. |
| Темы и обои | `omarchy theme list --folders`, `omarchy theme set`, состояние `~/.local/state/omarchy/current` и хук `theme-set`. Переопределения темы берутся из `~/.config/omarchy/themes`. |
| Обновление | `omarchy-update` вызывает `omarchy-hook post-update` после пакетов, миграций и перезапуска сервисов, перед mise и AUR. Поддерживаемое место расширения — `~/.config/omarchy/hooks/post-update.d/`. |

## Проверки этапа 4.1

Изолированный Sway с программным рендером, Quickshell `0.3.2.r7.g2b4501a-15`, Qt `6.12.1`, `grim 1.5.0` и `omasnap 1.27.0`. Профиль проверен через Lua и изолированные тесты жизненного цикла. В рабочем Hyprland 0.57.2 проверены оба хоткея, выбор окна, Escape и штатный запуск Omasnap после выключения Caelestia. Штатные команды OCR и QR сверены по исходникам, распознавание отдельно не прогонялось.

## Проверки этапа 4.2

Остановка внешней записи из карточки проверена в Hyprland `0.57.2-12` с Omarchy `4.6.0.r8935.gc517c7c-1`, Quickshell `0.3.2.r7.g2b4501a-16`, Qt `6.12.1` и GPU Screen Recorder. Управление записью делегировано `omarchy capture screenrecording`. Для восстановления таймера используется PID, записанный backend в `omarchy-screenrecord-pid`. Без этого PID таймер показывает время с момента обнаружения. Окно в обычном picker захватывается как его область экрана. Пауза в этом интерфейсе Omarchy недоступна.

На реальном сеансе проверяли экран без звука. Передачу параметров микрофона и звука системы проверяли с подставным backend. Захват через портал и фактические звуковые дорожки требуют отдельного прогона.

## Проверки этапа 4.3

В той же версии Omarchy `4.6.0.r8935.gc517c7c-1` переключатель Caelestia, штатный IPC `omarchy-shell idle` и команда `omarchy toggle idle` проверены в одном реальном сеансе. После перезапуска Caelestia режим сохранился. Исходное значение восстановлено. В standalone-профиле испытан локальный Wayland idle inhibitor с изолированным HOME. Блокировку по таймеру и suspend/resume в этой ревизии не запускали.

## Проверки этапа 4.4

Omarchy `4.6.0.r8935.gc517c7c-1` загружает `caelestia.clipboard` как расширение `omarchy.clipboard` через `omarchy.clonedFrom`. Сценарий использует `omarchy-shell shell call`, штатные функции работы с историей и `omarchy-clipboard-paste-file`. Чувствительные записи фильтрует штатный capture backend, поиск сохраняет его предел предпросмотра в 8192 символа на текстовую запись. Панель показывает до 50 результатов. Отключение профиля возвращает штатный интерфейс буфера, а удаление расширения переключает загрузчик на встроенный плагин.

Копирование, удаление и очистку проверяли только в отдельном Wayland-сеансе с тестовой историей. В рабочем Hyprland проверены запуск по Super+Ctrl+V в обоих профилях и единственная пара штатных наблюдателей для текста и изображений.
