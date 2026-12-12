# MegaPost City v4 — снимок исходников (worktree wt02)

Снимок рабочего дерева `megapost_city_v4_wt02` на 2026-12-12: только тексты исходников,
без бинарных ассетов. Все пути в репозитории совпадают с путями `res://` в Godot 4.

Рендерер проекта: `gl_compatibility`. Точка входа сцены: `world/MainGame.tscn`.

## Графика V8 и Ночная смена

В этой ветке фасады V5 работают с обновлённой графикой. Надзиратель 781 и Смотритель МП‑07 заменены в основной сцене города. [Установка моделей и звуков, управление и проверка](docs/WARDEN_781.md). Репозиторий по-прежнему содержит только исходники. MANIFEST.sha256 и SIZES.txt относятся к базовому снимку wt02.

## Что внутри

| Папка | Содержимое |
|---|---|
| `world/city/` | генератор города: `CityPlan.gd`, `CityConfig.gd`, `CityBuild.gd`, `CityTower.gd`, `CityParts.gd`, `FacadePlanV5.gd`, `FacadeV5.gd`, `Megastructure.gdshader` |
| `world/` | остальной мир: `WorldStreamer.gd`, районы, интерьеры, сканеры |
| `player/` | персонаж: `CourierAvatar.gd`, `PlayerCourier.gd`, `parkour/` (Motor, Presentation, Walls), `RetargetRig.gd` |
| `core/` | `Atmosphere.gdshader` (единственный полноэкранный пост-эффект), `CineCam.gd` (пресеты), `CityLook.gd` (LUT), `Surface.gdshader`, `Parts.gd`, `Geometry.gd` |
| `biomes/`, `locations/`, `ui/`, `autoload/` | биомы, локации, интерфейс, автолоады |
| `tools/` | проверки и верификаторы: `test_*.gd`, `VerifyFacadesV5.gd`, `MegaPost_AuditV5.gd` |
| `docs/` | заметки по прологу |
| `addons/` | сторонние аддоны с сохранёнными файлами лицензий |

## Чего здесь нет намеренно

- `assets/` — модели, текстуры, анимации (2.1 ГБ бинарей)
- `captures/` — снимки для визуальной проверки
- `references_patch/`, `reference_concepts/`, `image_to_3d_refs/` — референсы
- `.godot/` — кэш импорта движка
- временные зонды `tools/_probe_*` и `tools/_capture_*`
- `.git` — снимок сделан одним коммитом, истории нет

## Состояние базового снимка генератора

Применены нумерованные патчи 1, 2, 3, 3b, 3c, 4a, 4b, 4c, 5a, 5a2 и фасадный пакет V5.
Маркеры, по которым узнаётся актуальная версия: `MONO_GROW := 3.0`, `_ub_mix`,
массивы `URBAN_SEC_*`, `urban_biome`, диапазоны `UPPER` 1100–1700 / `ZENITH` 1800–2400,
`LAYOUT_VERSION = 4`, `FACADE_V5 = true`.

Открытые линии: `5a3` (4 отказа у трущоб — фит считает по сырым `grow`, а `intersection(mono)`
срезает положительные до 3 м), `5b` (основание и высоты по биому), `6` (z-fighting,
проверяется только рендер-снимками, в headless движок не рисует).

## Как ссылаться на файлы

Сырое содержимое по прямому URL:

```
https://raw.githubusercontent.com/<владелец>/<репо>/main/world/city/CityPlan.gd
```

Полное дерево одним запросом:

```
https://api.github.com/repos/<владелец>/<репо>/git/trees/main?recursive=1
```

`MANIFEST.sha256` в корне — sha256, размер и путь каждого файла снимка. Сверка на Linux:
`sha256sum -c MANIFEST.sha256`.
