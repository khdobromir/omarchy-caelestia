# Аудит Omarchy Caelestia

Срез локальной системы от 4 декабря 2026 года. Исходная ревизия форка `016188e1`, рабочая ветка `system-adaptation`. Аудит включал чтение установленного кода Omarchy и запросы к работающему сеансу. Исходный установщик в сеансе не запускался.

## Окружение

| Компонент | Наблюдение |
| --- | --- |
| Omarchy | `omarchy-dev 4.6.0.r8827.g28d0d07-1` |
| Hyprland | `0.57.2-12`, активный Lua-конфиг, `hyprctl configerrors` без ошибок |
| Quickshell | `0.3.2.r7.g2b4501a-15`, сборка пакета Omarchy, активен `/usr/share/omarchy/shell/shell.qml` |
| Qt | Qt Base, Declarative, Wayland и ShaderTools `6.12.1` |
| Инструменты | CMake 4.5.1, Ninja 1.13.2, Clang 23.1.5, GCC 16.2.1 |
| Сеанс | UWSM, eDP-1 с 1920×1080 при 60 Гц и масштабе 1⅓, Ryzen 5 7430U с Radeon, Mesa 26.3.1 |
| Службы | NetworkManager, Bluetooth, UPower, power-profiles-daemon, polkit, logind, PipeWire/WirePlumber, порталы Hyprland/GTK, `omarchy-sleep-lock.service` |
| Блокировка | `ethereal.lock` активен как клон `omarchy.lock`. IPC вернул один реальный экран, настроенный парольный PAM и отсутствие fingerprint. Idle lock 300 с, screensaver 150 с |
| Темы | Активна Ethereal. Палитра в `~/.local/state/omarchy/current/theme/colors.toml`, фон указан символьной ссылкой `current/background`. Omarchy меняет фон отдельно от `theme-set` |
| Биндинги | `Super+Space` — Omarchy menu, `Super+Alt+C` — Capture menu. Медиа и яркость частично идут через Omarchy GlobalShortcuts. Пользовательские Lua-привязки загружаются после системных |
| D-Bus | Уведомления и StatusNotifierWatcher принадлежали процессу Omarchy Shell. Слой dock был загружен, режим `hidden` позволяет открыть его наведением |
| Сборка | Системные libqalculate и PipeWire найдены. Установленный пакет `cava` не предоставляет требуемый SDK. Отсутствовали `aubio`, `libcava` и QML-модуль `M3Shapes` |

## Найденные проблемы

| Приоритет | Место в исходной ревизии | Причина и эффект |
| --- | --- | --- |
| Блокирует сборку | `CMakeLists.txt`, `plugin/CMakeLists.txt` | `git describe --tags` завершился ошибкой в нетегированном клоне. С явным `VERSION=1.0.0` конфигурация дошла до обязательного `aubio` и остановилась |
| Высокий | `shell.qml`, `modules/IdleMonitors.qml`, `modules/lock/Lock.qml` | Пустые idle-таймауты из `79c136a0` оставили подписку Caelestia на logind Lock/Unlock и собственный Wayland lock. Есть риск конкуренции с Ethereal и потери locker при убийстве Caelestia |
| Высокий | `services/Notifs.qml`, `modules/osd/Wrapper.qml`, `modules/BatteryMonitor.qml` | Уведомления Caelestia пытаются зарегистрироваться на том же D-Bus имени. Обе оболочки реагируют на изменение звука/яркости. Caelestia также содержит независимый таймер критической гибернации |
| Высокий | `omarchy/install.sh`, `omarchy/update.sh`, `omarchy/scripts/caelestia-toggle.sh` | Жизненный цикл разнесён по разным скриптам. PID и окружение не подтверждают готовность QML. Поиск `pgrep -x qs` несовместим с именем процесса `quickshell` в данном сеансе. Нет проверки принадлежности к display, а путь удаления может эскалировать до SIGKILL |
| Высокий | `omarchy/install.sh`, `omarchy/uninstall.sh` | Проверки конфликтов происходят после части изменений. Повторная установка меняет снимок привязок. Файл bindings целиком перезаписывается при восстановлении, а extras и состояние отключения не входят в единый откат |
| Средний | `omarchy/install.sh`, `omarchy/scripts/caelestia-toggle.sh` | Привязка запуска заменяет `Super+Space` даже при выключенной Caelestia. `Super+Alt+C` конфликтует с меню захвата. Две панели одновременно занимают края экрана |
| Средний | `omarchy/hooks/theme-set-caelestia.sh`, `services/Wallpapers.qml` | Тема обновляет копию пути к фону только через theme-set. Самостоятельная смена фона этим хуком не покрыта. При отсутствии копии пути оболочка вызывает отсутствующий в системе CLI |
| Средний | `modules/bar/components/OmarchyPlugins.qml`, `services/Nmcli.qml` | Виджет запускает несколько команд каждые 30 с на каждый экземпляр панели. Сетевой монитор повторяет запуск через 2 с после завершения, в том числе когда NM недоступен. Остальные таймеры требуют измерения в контексте видимости и реальных событий |

### Границы проверки

Статус PAM получен запросом IPC. Пароль, блокировка после простоя, сон и возобновление требуют ручной проверки. Активный Omarchy, конфигурация Ethereal Glass и системные пакеты в ходе аудита сохранены. Источник реализации сравнивался с установленным Omarchy и локальными описаниями QML-типов Quickshell.

## Сверка интеграции

- Установленный Omarchy читает флаг `bar-off` и обновляет видимость по IPC `omarchy.bar syncHidden`. Команда `omarchy toggle bar` использует этот интерфейс. Она подходит для временного переключения, сохраняя процессы Omarchy и загруженные сервисы.
- Системные шорткаты Omarchy запускают блокировку из `omarchy-system-lock`, а `omarchy-sleep-lock.service` отвечает за путь сна. Профиль Caelestia загружает IPC для запроса блокировки Omarchy, собственные WlSessionLock и обработчики idle остаются в самостоятельном профиле Caelestia.
- Установленный Quickshell предоставляет `Hyprland.usingLua`. Вариант Lua для рабочих пространств уже был в исходниках. Путь active screen получил проверку отсутствующего monitor при старте и при изменении состава экранов. Для состояния темы профиль использует наблюдение за `current` и отдельно за `theme.name`. Это покрывает замену фоновой ссылки и записи файла на месте. [Исходный код FileView в установленной ревизии Quickshell](https://github.com/quickshell-mirror/quickshell/blob/2b4501a282689792b62e94f3fb30d8f512324fe6/src/io/fileview.cpp)
- Компоненты анимации и параметры кадрового рендера оставлены исходными. У dashboard, лаунчера и OSD уже есть условная загрузка, у визуализатора кадровый цикл останавливается после стабилизации, у Recorder периодический опрос включается при открытых controls. Наблюдавшиеся повторы убрать можно без изменения качества рендеринга.
- У исходного GCC Release есть предупреждение в `ImageCacher::runJob` о возможном неинициализированном `scaleMode`. Все текущие перечисленные значения `FillMode` покрыты. Сценарий с неверным значением и рост кэшей на длительном графическом сеансе не воспроизводились.

Исходный форк сверялся с его репозиторием. [Hitesh754/omarchy-caelestia](https://github.com/Hitesh754/omarchy-caelestia)
