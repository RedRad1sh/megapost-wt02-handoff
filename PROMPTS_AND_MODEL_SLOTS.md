# Гайд по генерации 3D-моделей (Промпты) и слотам в проекте Godot 4 («ПОЧТА» / MegaPost)

В проект встроена система **`AutoModelSlot` (`res://core/AutoModelSlot.gd`)**.
Это значит, что **игра уже полностью работает на серых бетонных Whitebox-блоках прямо сейчас**, а как только вы сгенерируете 3D-модель в формате **`.glb`** и положите её по указанному ниже пути в папку `res://assets/models/...`, игра **автоматически** подменит заглушку вашей 3D-моделью и сама создаст для неё физический коллайдер (`Trimesh`).

## 1. Общие настройки для генераторов 3D (Tripo3D, Meshy, Trellis, Rodin, Hunyuan3D)

* **Формат экспорта**: `.glb` (glTF 2.0 с PBR-текстурами).
* **Одиночный изолированный объект**: всегда генерируйте **один** модульный элемент за раз (не всю сцену целиком, а отдельно платформу, отдельно будку, отдельно дверь, отдельно коробку).
* **Ориентация и пивот (если поправляете в Blender)**:
  * Для платформ и мостов (`chunks/`): длина вдоль оси **Z** (от `0` до `-24` метров), верхняя плоскость пола на высоте `Y = 0`.
  * Для пропсов и будок (`props/`): пивот (точка опоры) внизу по центру объекта (`Y = 0`).
* **Если генерируете в режиме Image-to-3D**: в папке проекта `res://reference_concepts/` лежат все 16 концепт-артов из архива (`concept_*.jpg`), из которых можно вырезать референсы отдельных объектов.

## 2. Таблица слотов: Промпт → Имя файла `.glb` → Куда положить в проекте

### Категория А: Модули платформ и мостов (`res://assets/models/chunks/`)

| № | Что это за объект | Куда положить файл в проекте (точный путь) | В какой сцене Godot он автоматически появится | Промпт для 3D-генератора (Text-to-3D, копировать целиком) |
| :--- | :--- | :--- | :--- | :--- |
| **1** | **Платформа Курьерской станции** (широкая бетонная плита с металлическими перилами и кабелями снизу) | `res://assets/models/chunks/platform_station.glb` | `res://biomes/chunks/Chunk_01_StationStart.tscn` → узел `PlatformSlot` | `Brutalist concrete suspended platform slab, industrial megastructure walkway, rusted iron safety railings on left and right sides, hanging black power cables underneath, weathered grey concrete with oil stains, flat walkable top surface, single modular game asset, PBR textures, isolated object` |
| **2** | **Ферменный мост над бездной** (узкий стальной/бетонный переход из `concept_transit_canyon.jpg`) | `res://assets/models/chunks/bridge_truss.glb` | `res://biomes/chunks/Chunk_02_StraightBridge.tscn` → узел `BridgeSlot` | `Industrial brutalist steel truss bridge walkway module, grated metal floor, heavy weathered concrete support beams, side handrails, dystopian sci-fi megastructure architecture, straight modular bridge section, flat walkable top, PBR material, isolated 3D game asset` |
| **3** | **Сортировочная платформа** (широкая консоль из `concept_sorting_hub.jpg`) | `res://assets/models/chunks/platform_sorting.glb` | `res://biomes/chunks/Chunk_03_SortingPlatform.tscn` → узел `SortingPlatformSlot` | `Massive brutalist concrete cantilevered platform module, industrial sorting hub floor slab, exposed steel rebar and fluorescent light fixtures underneath, heavy brutalist architecture, flat top surface for walking, dark weathered concrete PBR texture, isolated game asset` |
| **4** | **Разорванная платформа с балкой** (прыжковый сегмент над пропастью) | `res://assets/models/chunks/platform_gap.glb` | `res://biomes/chunks/Chunk_04_GapJump.tscn` → узел `GapPlatformSlot` | `Broken brutalist concrete walkway platform with a narrow steel I-beam spanning a central gap, industrial hazard stripes on edges, weathered grey concrete and rusted steel, flat walkable surface, modular game environment asset, PBR textures, isolated` |

### Категория Б: Интерактивные объекты и пропсы (`res://assets/models/props/`)

| № | Что это за объект | Куда положить файл в проекте (точный путь) | В какой сцене Godot он автоматически появится | Промпт для 3D-генератора (Text-to-3D, копировать целиком) |
| :--- | :--- | :--- | :--- | :--- |
| **5** | **Будка Курьерской станции (Окно выдачи)** (из `concept_courier_station.jpg`) | `res://assets/models/props/courier_booth.glb` | `res://world/CourierStationBooth.tscn` → узел `BoothModelSlot` | `Brutalist concrete and sheet metal dispatch kiosk booth, small service window with counter tray at chest height, retro-industrial postal terminal, metal lockers and stencil numbers on side, warm fluorescent lamp above window, weathered dystopian PBR textures, isolated single game prop` |
| **6** | **Дверь адресата / Ячейка приёма** (из `concept_living_tier.jpg` и `concept_quarantine_block.jpg`) | `res://assets/models/props/delivery_door.glb` | `res://world/DeliveryDoor.tscn` → узел `DoorModelSlot` | `Heavy industrial brutalist metal apartment door with integrated mail chute slot and steel frame, small indicator lamp on top, dystopian concrete megastructure doorway module, scratched painted steel PBR texture, flat back, isolated game prop` |
| **7** | **Секция пневмотрубы со светящейся капсулой** (из `concept_pneumatic_mail.jpg`) | `res://assets/models/props/pneumatic_pipe.glb` | `res://biomes/chunks/Chunk_02_StraightBridge.tscn` → узел `PneumaticPipeSlot` | `Industrial pneumatic mail tube section, heavy rusted cast iron flanges with transparent glass cylinder middle section containing a glowing amber mail capsule inside, retro-futuristic brutalist postal pipe, PBR metallic and glass material, isolated game asset` |
| **8** | **Почтовый конвейер с роликами** (из `concept_sorting_hub.jpg`) | `res://assets/models/props/conveyor_belt.glb` | `res://biomes/chunks/Chunk_03_SortingPlatform.tscn` → узел `ConveyorSlot` | `Industrial postal sorting conveyor belt table, steel rollers, weathered rubber belt, heavy metal frame legs, brutalist factory equipment prop, PBR textures, isolated single object` |
| **9** | **Пучок свисающих в бездну силовых кабелей** | `res://assets/models/props/hanging_cables.glb` | `res://biomes/chunks/Chunk_04_GapJump.tscn` → узел `HangingCablesSlot` | `Cluster of heavy black industrial power cables and steel suspension wires hanging vertically, metal clamps and brackets at top, brutalist megastructure detail prop, PBR material, isolated object` |

### Категория В: Предметы в руках игрока (`res://assets/models/parcels/`)

| № | Что это за объект | Куда положить файл в проекте (точный путь) | В какой сцене Godot он автоматически появится | Промпт для 3D-генератора (Text-to-3D, копировать целиком) |
| :--- | :--- | :--- | :--- | :--- |
| **10** | **Почтовая коробка (посылка в руках курьера)** | `res://assets/models/parcels/parcel_box.glb` | `res://player/PlayerCourier.tscn` → `Head/Camera3D/HandSocket/HeldParcelSlot` | `Sealed industrial cardboard and reinforced plastic postal parcel box, bound with heavy packing straps, barcode stencil stamp, matte surface suitable for color tinting, clean low-poly game prop, PBR textures, isolated object` |
| **11** | **Бумажное письмо со штампом** (безопасный слой, клавиша `R`) | `res://assets/models/parcels/letter_envelope.glb` | `res://player/PlayerCourier.tscn` → `Head/Camera3D/HandSocket/HeldLetterSlot` | `Aged paper postal envelope with red wax seal and black bureaucratic ink stamps, slightly crumpled corners, dystopian postal service letter prop, PBR paper texture, isolated object` |

### Категория Г: Фоновые конструкции бездны (`res://assets/models/abyss/`)

| № | Что это за объект | Куда положить файл в проекте (точный путь) | В какой сцене Godot он автоматически появится | Промпт для 3D-генератора (Text-to-3D, копировать целиком) |
| :--- | :--- | :--- | :--- | :--- |
| **12** | **Дальняя бруталистская башня / опора в тумане** (размножается через `MultiMeshInstance3D`) | `res://assets/models/abyss/abyss_pillar.glb` | `res://world/MainGame.tscn` → узел `AbyssBackground` (`custom_pillar_model_path`) | `Gigantic brutalist concrete megastructure vertical pillar tower, recessed industrial vents, protruding ledges and small distant glowing windows, monolithic architecture, low-poly background game asset, grey concrete PBR, isolated vertical column` |

## 3. Как добавить свои дополнительные модели вручную в редакторе Godot 4

Если вы захотите собрать новые уникальные чанки (например, *Почтовый музей*, *Нулевой километр* или *Верхние антенны*):
1. Скопируйте сгенерированный `.glb` файл в папку `res://assets/models/props/` или `res://assets/models/chunks/`.
2. Откройте любую сцену чанка в `res://biomes/chunks/` (или продублируйте `Chunk_03_SortingPlatform.tscn` через `Ctrl+D`).
3. Добавьте узел `Node3D`, прикрепите к нему скрипт `res://core/AutoModelSlot.gd` и в Инспекторе выберите ваш `.glb` в поле **`Model Path`** (или просто перетащите `.glb` из панели FileSystem прямо в 3D-вьюпорт).
4. Если перетаскиваете `.glb` напрямую во вьюпорт без `AutoModelSlot`, выделите узел меша, нажмите в верхнем меню 3D-окна **`Mesh → Create Trimesh Static Body`** — и по модели сразу можно будет ходить.

### Категория Д: Внутренние помещения и коридоры (`res://assets/models/indoors/`)

**Важное правило для ИИ-генераторов 3D:** никогда не генерируйте «комнату изнутри целиком» одним промптом — генераторы создают замкнутый снаружи «пузырь» с вывернутыми нормалями и заблокированным входом. В проекте применена правильная архитектура: полый бетонный короб коридора вырезан через `CSGBox3D (Subtraction)` в сценах `Chunk_05_LivingCorridor.tscn` и `Chunk_06_ArchiveQuarantineHall.tscn`, а его стены, потолок и зал наполняются модульными `.glb`-объектами ниже:

| № | Что это за объект | Куда положить файл в проекте (точный путь) | В какой сцене Godot он автоматически появится | Промпт для 3D-генератора (Text-to-3D, копировать целиком) |
| :--- | :--- | :--- | :--- | :--- |
| **13** | **Портальная арка / Шлюз входа в туннель** (переход с моста внутрь помещения из `concept_route_bureau.jpg`) | `res://assets/models/indoors/tunnel_arch_portal.glb` | `res://biomes/chunks/Chunk_05_LivingCorridor.tscn` → `EntryPortalSlot` | `Brutalist concrete hexagonal tunnel entrance archway frame, heavy industrial steel blast doorway header with stencil warning markings, open walk-through center, weathered dark grey concrete PBR texture, isolated architectural frame game asset` |
| **14** | **Секция жилых ячеек-капсул у стены** (из `concept_living_tier.jpg` — `BOX 1287-A OCCUPIED`) | `res://assets/models/indoors/living_pod_stack.glb` | `res://biomes/chunks/Chunk_05_LivingCorridor.tscn` → `LeftPodWallSlot_01` и `RightPodWallSlot_01` | `Modular brutalist concrete wall unit of stacked tiny sleeping cubicles and mail-slot apartment doors, stencil numbers BOX 1287 OCCUPIED, recessed square windows and metal hatches, dystopian megastructure interior wall module, flat back, PBR concrete and metal, isolated game asset` |
| **15** | **Потолочная бетонная П-образная балка / арка** (рёбра свода из `concept_undelivered_archive.jpg`) | `res://assets/models/indoors/ceiling_rib_arch.glb` | `res://biomes/chunks/Chunk_06_ArchiveQuarantineHall.tscn` → `CeilingRibSlot_01`, `CeilingRibSlot_02` | `Heavy brutalist concrete ceiling support rib beam arch, industrial bunker interior structural frame with hanging fluorescent tube lamp and ventilation pipe attached, weathered grey concrete PBR texture, isolated modular game asset` |
| **16** | **Стеллаж с невостребованными коробками** (из `concept_undelivered_archive.jpg` и `concept_lost_found.jpg`) | `res://assets/models/indoors/archive_shelf_rack.glb` | `res://biomes/chunks/Chunk_06_ArchiveQuarantineHall.tscn` → `ArchiveRackLeftSlot` | `Tall industrial steel warehouse shelving rack packed with dusty cardboard postal boxes and stamped parcels, cobwebs and handwritten sector labels, dystopian postal archive prop, PBR textures, isolated single object` |
| **17** | **Крио-шкаф Карантинного блока** (с зелёной био-подсветкой из `concept_quarantine_block.jpg`) | `res://assets/models/indoors/quarantine_locker.glb` | `res://biomes/chunks/Chunk_06_ArchiveQuarantineHall.tscn` → `QuarantineLockerRightSlot` | `Sci-fi brutalist biohazard quarantine containment locker unit, thick glass front window glowing with eerie green light, yellow biohazard warning decals, heavy grey steel frame and ventilation hoses, PBR textures with emission, isolated game prop` |
| **18** | **Стол оператора Бюро маршрутов с ЭЛТ-терминалом** (из `concept_route_bureau.jpg`) | `res://assets/models/indoors/bureau_desk.glb` | `res://biomes/chunks/Chunk_06_ArchiveQuarantineHall.tscn` → `BureauDeskSlot` | `Retro-dystopian brutalist metal office desk with bulky vintage CRT computer monitor, stacks of stamped paper route forms, rubber stamp and desk lamp, grey painted steel PBR texture, isolated game prop` |
