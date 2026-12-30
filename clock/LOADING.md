# Проверка загрузки модуля

## Где он находится

- Код: `clock/TandyClock.mm`, точки подключения: `clock/Tweak.xm`.
- Результат сборки: `clock/.theos/obj/TandyClock.dylib`.
- Пакет Theos должен устанавливать его в
  `/var/jb/Library/MobileSubstrate/DynamicLibraries/TandyClock.dylib`
  и соседний `TandyClock.plist` с фильтром `com.apple.springboard`.
- GIF: `/var/jb/Library/Application Support/TandyClock/Anime/`.

Это схема размещения в уже работающей rootless tweak-среде. На телефоне
пользователя эти файлы не установлены. Локальные `.theos`-библиотеки из
предыдущей Linux-сборки не считаются совместимыми готовыми артефактами.

## Что требуется для запуска

Проверка `otool -L` обнаружила зависимость
`@rpath/CydiaSubstrate.framework/CydiaSubstrate`. Logos генерирует обращения
к API перехвата этой среды. Её предоставляет совместимый загрузчик твиков,
который должен работать **внутри SpringBoard**. Подпись приложения, App Group
и доступ к файлам PosterBoard такого загрузчика не предоставляют.

Наше SwiftUI-приложение не пытается `dlopen`-ить библиотеку в своём процессе:
это не загрузило бы её в SpringBoard и не заменило системные часы.

## Почему Tweak Loader из Larp не подходит напрямую

Прочитаны `TweakLoader/README.md`, `docs/TWEAK_LOADER.md` и
`lara/Customization/AnimeClock.h` в nofy541/Larp-iOS.
Tweak Loader принимает декларативные JSON-рецепты и темы, затем вызывает
существующие функции Lara. Это не установщик произвольных `.dylib`.
Функция Larp `lara_flexclock(RemoteCall *proc, ...)` требует готовую
RemoteCall-сессию и создаёт объекты часов через неё, а не загружает наш твик.

Lara F2 заявляет iOS 27.0–27.2.1 и исключает 27.3+. Terminus также ограничен
27.0–27.2.1. Подтверждённый совместимый загрузчик на **stock iOS 27.3**
не найден. Смена deployment target на 27.3 решает только требование к версии
собранного кода, не его загрузку.

В приложении есть обмен `app.tandy.clock.ping` → `app.tandy.clock.pong`.
Ответ означает только, что модуль уже выполняется и зарегистрировал обработчик.
Это не способ загрузки и не криптографическое доказательство источника ответа.
Настройки применяются лишь после ответа; неизвестное состояние не выдаётся за успех.

Источники:

- https://github.com/nofy541/Larp-iOS/blob/main/docs/TWEAK_LOADER.md
- https://github.com/nofy541/Larp-iOS/blob/main/lara/Customization/AnimeClock.h
- https://github.com/Ping-2o/lara-f2#supported-ios
- https://github.com/Revealer-team/Terminus/blob/main/readme.md

## Проверка декларативных часов в обоях — 30 декабря 2026

Дополнительно проверен вариант, при котором часы рисовал бы штатный движок
по данным пакета, без загрузки TandyClock в системный процесс.

В просмотренном пакете `Cipher.tendies` из каталога SerStars/nugget-wallpapers
найден `com.apple.posterkit.provider.instance.titleStyleConfiguration.plist`.
Это NSKeyedArchiver с `PRPosterTitleStyleConfiguration` и
`PRPosterSystemTimeFontConfiguration`: присутствуют `timeFontIdentifier`,
`titleColor`, `timeNumberingSystem`. В данном пакете выбран
`PRTimeFontIdentifierSoft`. Это описание оформления штатного времени;
ресурсов сменных цифр или источника текущего времени для CAML в проверенных
файлах этого пакета не обнаружено. Один пакет не описывает все возможности iOS.

Для независимой проверки изучен `Camlo/Engine/PosterStyleGenerator.swift`
проекта Kianuni/Camlo (Git blob `a1f46d71d8ed95d1075524be1506cd645152f3f6`).
Его генератор записывает шесть встроенных идентификаторов шрифта и цвет
в `titleStyleConfiguration`; он не реализует анимированные пользовательские
цифры системных часов. Код не переносился в Tandy. Заявления о совместимости
Camlo не являются проверкой на устройстве пользователя.

Итог этой проверки: подтверждён формат оформления системных часов в пакете,
но способ реализовать требуемые анимированные HH:MM:SS на stock iOS 27.3
не получен. Зацикленная анимация обоев не является подтверждённой привязкой
к текущему времени; её нельзя выдавать за работающие часы. Изменений
системных файлов или функциональности приложения при этой проверке не было.

Источники:

- https://github.com/SerStars/nugget-wallpapers/blob/main/wallpapers/custom/Cipher.tendies
- https://github.com/Kianuni/Camlo/blob/main/Camlo/Engine/PosterStyleGenerator.swift
- https://github.com/Kianuni/Camlo/blob/main/docs/FEATURES_EN.md

## Ограничения IPSW

29 декабря 2026 года проверены ограничения по документации Apple, без загрузки
образа и без попытки восстановления телефона. IPSW содержит системное ПО для
установки, но само извлечение файлов не предоставляет выполнение кода в
SpringBoard. Изменённый системный образ не становится разрешённым обновлением:
Apple проверяет подписанные измерения компонентов, а загрузчик проверяет
подпись системного тома. Подпись собственного приложения не заменяет эти подписи.

Поэтому IPSW не реализует недостающий загрузчик TandyClock. Работа над обходом
криптографических проверок не выполняется. Никакой совместимый загрузчик на
stock iOS 27.3 этим исследованием не получен.

- https://support.apple.com/guide/security/secure-software-updates-secf683e0b36/web
- https://support.apple.com/guide/security/signed-system-volume-security-secd698747c9/web
- https://support.apple.com/guide/security/app-code-signing-process-sec7c917bf14/web
