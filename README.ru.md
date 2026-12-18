# YASB v3: исходники 21 виджета

Официальный runtime YASB v3 устанавливается отдельно. Это комплект исходников, без готовых EXE и персональных настроек. См. BUILD.md и PROVENANCE.md.

## Раскладка панели (без персональных настроек)

Ниже полный шаблон расположения виджетов текущей панели. Идентификатор панели нейтральный; геометрия, тема и порядок виджетов сохранены. Не перенесены город, профили сети/телефона, настройки виджетов, токены, история, заметки или буфер. Идентификаторы `utilities` не надо убирать: они создают скрытые виджеты для карусели, в том числе «Питание».

```yaml
# Clean example. No location, connection or personal preferences.
update_check: false
theme: ruvez.amoled
bars:
  portable:
    layout: bar
    screens: [primary]
    edge: top
    thickness: 30
    always_on_top: true
    hide_on_fullscreen: true
    auto_hide: maximized
    reserve_space: true
    backdrop: true
    widgets:
      left: [ruvez.controlcenter, ruvez.displays, ruvez.widgetmenu, ruvez.music]
      center: [ruvez.clock, ruvez.weather, ruvez.commandpalette, ruvez.navigation]
      right: [ruvez.systray, ruvez.language, ruvez.network, ruvez.batteries, ruvez.volume, ruvez.notifications]
      utilities: [ruvez.powermenu, ruvez.shortcuts, ruvez.drives, ruvez.msu2, ruvez.usb, ruvez.notes, ruvez.clipboard]
```

## Переход со старых ID

| Старый ID | Новый ID |
|---|---|
| `amnweb.controlcenter` | `ruvez.controlcenter` |
| `avodahrwx.displays` | `ruvez.displays` |
| `avodahrwx.drives` | `ruvez.drives` |
| `Clock` | `ruvez.clock` |
| `Network` | `ruvez.network` |
| `Systray` | `ruvez.systray` |

Остальные уже имеют имя `ruvez.*` и не переименованы. Не трогайте установленные штатные каталоги YASB. Только после проверки новых компонентов уберите или замените **старые записи из вашего YAML**; Setup не удаляет каталоги. Не оставляйте одновременно обе записи для одного элемента панели. Для отката восстановите предыдущий YAML и вручную уберите новые каталоги, созданные установщиком, при закрытом YASB. Не удаляйте общую старую папку зависимостей, если другие виджеты её используют. Этот экспорт держит свою общую библиотеку в `ruvez.shared`.

## Установка на Windows

- Установите официальную сборку YASB v3. Запустите `Setup.ps1` для предварительной проверки; добавьте `-Apply` только после проверки журнала/доверенного архива и при закрытой программе.
- Новый профиль получает чистую конфигурацию, виджеты, тему и layout. В существующий профиль Setup добавляет **только отсутствующие** каталоги `widgets/ruvez.*`; существующие несовпадающие файлы остановят весь процесс. Перед ручной активацией сохраните свой `config.yaml`. При наличии другого layout или темы, сначала просмотрите и перенесите их вручную (Setup их не перезаписывает).
- В чистом профиле удалённое управление Ruve Media выключено до локального согласия. Регистрационные IDs виджетов не меняют существующий протокол Ruve Media/Power; аппаратные вызовы и реальное питание не тестировались на экспортном стенде. Нативные помощники x64 не подписаны Authenticode. ARM и другой физический ПК не проверены.
