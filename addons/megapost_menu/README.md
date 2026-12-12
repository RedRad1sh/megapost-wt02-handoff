# megapost_menu — главное меню, пауза и настройки в стиле стеклянного HUD

Полностью cc-free: те же шрифты DejaVu (см. `addons/megapost_hud/fonts/LICENSE.txt`), палитра и
GlassPlate-шейдер из `addons/megapost_hud`; иконок нет — всё рисуется кодом. Код аддона — MIT (`LICENSE.txt`),
выписка лицензий для экрана «Лицензии» — `LICENSES.txt`.

## Состав

| Файл | Роль |
|---|---|
| `GameSettings.gd` | autoload (первый в списке): плоские ключи `раздел/параметр`, сохранение в `user://megapost_settings.cfg` (дебаунс 0.35 с), применение к дереву |
| `MenuStyle.gd` | палитра, шрифты, тема, фабрики `label/mono/heading/button/keycap/hairline` |
| `MenuPlate.gd` | пластина: стекло (GlassPlate) или рамка 1 px с уголком (`framed = true`) |
| `SettingsPanel.gd` | страницы `video · graphics · audio · input · interface`, сигнал `back_requested` |
| `KeyBindRow.gd` | переназначение клавиши: клик → «НАЖМИТЕ КЛАВИШУ…», Esc — отмена |
| `PauseMenu.gd/.tscn` | CanvasLayer 50 внутри `world/MainGame.tscn`: сводка смены, настройки, лицензии, выход |
| `MainMenu.gd/.tscn` | отдельная сцена: титул, «начать смену» → `MainGame.tscn`, настройки, лицензии |

## Ключи настроек

- `video/window_mode` (0 оконный · 1 без рамки · 2 полный экран), `video/resolution`, `video/vsync`, `video/fps_limit` (0 = по профилю), `video/brightness`
- `graphics/profile` (`low|high` через `core/GraphicsProfile.gd`), `graphics/fov`, `graphics/glass_blur`
- `audio/Master|Music|SFX|Voice|Ambience` — шины из `default_bus_layout.tres`; музыка — первый файл из `assets/audio/music/`
- `input/sensitivity`, `input/invert_y`, `input/bindings` (словарь действие → код клавиши)
- `interface/ui_scale` (0.75–1.25), `interface/show_motion` (панель скорости и высоты)

Вступительный диалог и профиль графики применяются в `GameManager.begin_session()` (вызывается из `ui/HUD.gd`),
поэтому при запуске сцены напрямую и через меню поведение одинаковое.

## Проверка

```
Godot --headless --path . --script res://tools/test_menu.gd            # autoload, шины, InputMap, пауза, сохранение
Godot --headless --path . --script res://tools/menu_geometry_check.gd  # ничего не обрезано / не пересекается / в кадре
Godot --path . --resolution 1440x810 --script res://tools/capture_menu.gd   # captures/menu_*.png + .rects.json
python tools/menu_contrast_check.py captures                             # тексты заметны и в кадре
python tools/screenshot_ascii_view.py captures/menu_00_main.png 160     # грубый просмотр структуры без глаз
```

## Ограничения

- В шрифтах HUD нет глифов `▌ │ № ─ ┌ ┐ └ ┘` — в текстах меню их не использовать.
- `main_scene` в `project.godot` осталась `world/MainGame.tscn`; чтобы играть начиналось с меню, укажите `addons/megapost_menu/MainMenu.tscn`.
