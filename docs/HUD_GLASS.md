# HUD (стеклянный, из аддона MegaPost_HUD_Glass)

В игре один видимый HUD — `res://addons/megapost_hud/CourierHUD.tscn` (экземпляр `CourierHUD` в `world/MainGame.tscn`).

## Как устроено

Прежний `ui/HUD.tscn` остаётся в сцене как `LegacyHUD` и **видим**. Скрывать его целиком нельзя:
внутри того же `CanvasLayer` живут дневник (`NotebookModal`), диалоги (`DialogueModal`),
панель загрузки с `StartupCover` и баннер статуса. Скрытие слоя убивает их все разом.

Поэтому `ui/HUD.gd` при наличии стеклянного HUD гасит только дубли панелей
(`_hide_duplicate_panels()`): `TopBar`, `OrderPanel`, `ControlsHint`, `ChipPanel`,
`ChipMessage`, `ChipRouteLine`, а также свой прицел и подсказку `[E]`.
Всё остальное работает как раньше.

Логика игры (партия, посылки, чип) остаётся здесь же и уходит в стеклянный HUD
через `_push_to_glass()` каждый кадр.

## Слои

| Слой | Что | Замечание |
| --- | --- | --- |
| 1 | `LegacyHUD` | дневник, диалоги, загрузка, баннер |
| 10 | `CourierHUD` (аддон) | видимые панели, прицел, подсказки |
| 90 | `AtmospherePost` (CineCam) | пост-эффекты, `visible` только при пресете |
| 90 | `QATools` | дебаг: пикинг, noclip, баг-репорт |
| 95 | подсказка кинокамеры | текст управления |

**Не ставить `visible = false` на `LegacyHUD` в сцене.** Кинокамера (`CineCam._hide_ui`)
прячет видимые `CanvasLayer` при включении и возвращает их при выключении — со скрытым
слоем она «вернёт» его видимым, и панели-дубли всплывут.

Разделение:
- `ui/ChipState.gd` — логика чипа (срок, рейтинг, аномалия, режим маршрута);
- `ui/ChipRouteLine.gd` — линия маршрута в поле зрения;
- `ui/HUD.gd` — диалоги, блокнот, загрузка + передача данных в стеклянный HUD;
- `addons/megapost_hud/CourierHUD.gd` — отрисовка панелей (программная сборка, стеклянные подложки).

## Что передаётся

| Данные | Откуда | Куда |
| --- | --- | --- |
| Номер заказа, адрес, задача, срок | `GameManager.parcel_assigned` | `set_delivery()` |
| Дистанция до цели, секунды | `_push_to_glass()` каждый кадр | `update_navigation()` |
| Состояние груза | выдача / доставка | `set_cargo()` |
| Статус чипа и аномалия, % | `ChipState` | `set_chip()` |
| Скорость, высота | `PlayerCourier` | `set_motion()` (включён `Show Motion`) |
| Подсказка [E] | `get_interaction_prompt()` | `set_interaction_hint()` |

Проценты — в диапазоне 0–100. Значение `-1` скрывает показатель.
Аномалия уходит как `-1`, пока она равна нулю, иначе панель всегда показывала бы «0%» у чистого чипа.

## Отличия от значений по умолчанию

- `show_reticle = false` — прицел рисует контроллер курьера, второй не нужен
  (в `ui/HUD.gd` свой `Crosshair` тоже отключён).
- `show_motion = true` — в мегаструктуре перепад высот важнее компаса.
- `show_compass = false`, `show_notebook_hint = false` — компас без севера в пустоте бесполезен,
  подсказка блокнота дублирует строку управления.

## Проверка

```
Godot --headless --path . --script res://tools/test_glass_hud.gd
Godot --path . --resolution 1280x720 --script res://tools/probe_glass_layout.gd
Godot --path . --resolution 1280x720 --script res://tools/capture_glass_hud.gd
```

`test_glass_hud` проверяет: узел на месте, мост найден, номер и адрес
доходят до панелей, аномалия отображается процентом.
`probe_glass_layout` ловит обрезанный текст и элементы вне экрана (сейчас 22 лейбла, 0 проблем).

```
Godot --headless --path . --script res://tools/test_hud_integration.gd
Godot --path . --resolution 1280x720 --script res://tools/capture_hud_integration.gd
```

`test_hud_integration` — защита от той же ошибки: проверяет, что слой `LegacyHUD` видим,
дубли панелей скрыты, дневник открывается и закрывается, диалог показывается и убирается,
панель загрузки и баннер статуса на месте, `CineCam` и `QATools` загружены,
а прицел остался ровно один.

## Демосцена аддона

`addons/megapost_hud/demo/HUDPreview.tscn` — отдельная сцена с тестовыми данными
(G — положить груз, E — поднять, T — имитировать удар, R — блокнот, Пробел — сброс).
В игру не подключена, нужна только для проверки внешнего вида панелей.
