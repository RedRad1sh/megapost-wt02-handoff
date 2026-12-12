# Материал корпуса сканера

Три RGB8 PNG на **исходном UV0**, 3072². `scanner_albedo` — sRGB. `scanner_orm` — линейные AO / roughness / metallic в R / G / B; AO по лучам с исходного меша. `scanner_normal` — линейная tangent-space +Y, сила 1, зелёный не инвертировать. Настройки Godot для текстур — рядом с PNG (`.import`); mipmaps для всех, фильтр roughness только по G с `scanner_normal`.

Работать с ORM и normal как с данными: в PNG намеренно нет `sRGB` и `gAMA`; `gAMA=1.0` изменяет числовые значения при загрузке PNG в Godot 4.7.2.

Из корня проекта, на Win10 (Python 3.13 c numpy, scipy, numba, Pillow; Blender 5.3):

```
python tools/scanner_surface/scanner_surface_build.py assets/models/scanner --out assets/models/scanner/service --work C:/Users/Nikitos/AppData/Local/hermes/cache/scratch/scanner_surf
```

`--blender` может переопределить путь к blender.exe. Builder не экспортирует модель и не запускает Godot. Размер задан по донору; шаг износа использует его кривизну, UV и исходный цвет. Вывод `--out` — только три PNG. Сравнение: `captures/scanner_service/pbr_hull_before_after.png`.
