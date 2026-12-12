# MegaPost — задания на новые 3D-модели по `reference_concepts`

## Как читать это ТЗ

Референсы показывают не набор отдельных комнат, а **вертикально связанный
почтовый город**: несколько этажей над игроком, лестницы вверх и вниз, галереи,
мосты между корпусами, почтовые машины и адресные фасады.

Генерировать нужно **один модульный объект за раз**, не целую комнату и не всю
локацию. Каждая модель должна быть пригодна для повторного использования в
детерминированном procedural graph.

Общие требования ко всем заданиям:

- формат `GLB / glTF 2.0`, PBR-текстуры, без ground plane;
- pivot внизу по центру объекта;
- реальный масштаб: дверь 2.2 м, человек 1.8 м;
- изолированный объект без фона и соседних объектов;
- отдельные материалы для бетона, окрашенной стали, ржавой стали, резины,
  стекла и аварийного света;
- не наносить бетонную текстуру на металл, стекло, резину или лампы;
- для мостов, лестниц и галерей сделать чистую walkable-геометрию;
- при отсутствии надёжной collision mesh физика будет добавлена в Godot простыми
  BoxShape3D, поэтому геометрия должна иметь ясные прямоугольные габариты.

---

## P0 — сначала сгенерировать эти 10 моделей

### 1. Двустороннее лестничное ядро здания

**Референсы:** `concept_transit_canyon.jpg`, `concept_sorting_hub.jpg`,
`concept_energy_center.jpg`, `concept_zero_km.jpg`  
**Файл:** `assets/models/chunks/stair_core_tower.glb`  
**Роль:** главный вертикальный графовый узел; соединяет этажи выше и ниже
маршрута, имеет площадки слева и справа для перехода в корпуса.

**Промпт:**

```text
Single modular vertical stair core for a gigantic brutalist postal megastructure, two opposing industrial stair flights with intermediate landings, open grated stairs, heavy concrete side walls, painted steel handrails, maintenance doors, cable conduits, small amber route lights, walkable flat landings at bottom middle and top, no room interior, no ground plane, isolated GLB game asset, PBR materials, realistic 1.8 meter human scale
```

**Технически:** низ нижней площадки `Y=0`, верхняя площадка `Y=9`, длина вдоль
`Z` 12–16 м, ширина 8–10 м. Нужен вариант с открытыми ступенями, чтобы игрок
видел другие ярусы.

### 2. Глубокая фасадная секция с настоящим дверным проёмом

**Референсы:** `concept_living_tier.jpg`, `concept_route_bureau.jpg`  
**Файл:** `assets/models/chunks/facade_bay_door_opening.glb`  
**Роль:** заменяет мыльные боковые стены. Это не плоская стена, а секция
гигантского корпуса с нишей двери, почтовыми номерами и сервисной галереей.

**Промпт:**

```text
Modular brutalist megabuilding facade bay with a real open rectangular doorway, deep steel door frame, recessed address plate, rows of numbered postal apartment mail slots, narrow external service balcony with railing, exposed concrete beams, utility pipes and cable clamps, flat back for snapping to neighboring bays, isolated GLB architectural module, PBR concrete and painted steel, no interior room, no ground plane
```

**Технически:** ширина 12 м, высота 10 м, глубина 3 м, открытый проход не меньше
3×4 м. Коллизия должна блокировать стену, но не закрывать дверной проём.

### 3. Мост между двумя корпусами с опорами и абатментами

**Референсы:** `concept_transit_canyon.jpg`, `concept_void_tier.jpg`  
**Файл:** `assets/models/chunks/building_to_building_bridge.glb`  
**Роль:** физическая связь между левым и правым корпусом. Не отдельная плита,
висящая в центре.

**Промпт:**

```text
Walkable inter-building postal megastructure bridge module, steel grating deck embedded into two massive concrete end abutments, side handrails, under-deck truss, cable trays, inspection lamps, expansion joints, believable load-bearing attachment points on both ends, straight modular bridge, isolated GLB, PBR weathered steel and concrete, no floating platform, no background scene
```

**Технически:** длина 36–42 м, ширина 4.5 м, верх пола `Y=0`; оба конца должны
заканчиваться несущими абатментами. Никаких декоративных опор в воздухе.

### 4. Лестничный марш наружной галереи

**Референсы:** `concept_sorting_hub.jpg`, `concept_energy_center.jpg`  
**Файл:** `assets/models/chunks/external_stair_flight_9m.glb`  
**Роль:** короткая связь между соседними этажами, размещаемая вдоль фасада.

**Промпт:**

```text
Modular external industrial stair flight for a gigantic postal building, nine wide grated metal steps rising exactly 9 meters, two intermediate steel landings, robust handrails on both sides, concrete attachment brackets at bottom and top, side cable conduit, hazard stripe edge markings, isolated GLB architectural module, PBR painted steel and concrete, walkable, no floating geometry
```

**Технически:** нижняя и верхняя площадка должны иметь плоские поверхности;
лестница не должна начинаться или заканчиваться в пустоте.

### 5. Почтовый сортировочный машинный блок

**Референсы:** `concept_sorting_hub.jpg`, `concept_energy_center.jpg`  
**Файл:** `assets/models/props/postal_sorting_machine_bank.glb`  
**Роль:** наполнить верхние этажи реальной работой почты, а не пустыми
платформами.

**Промпт:**

```text
Industrial postal sorting machine bank, three connected parcel sorting machines with rollers, chutes, belts, analog gauges, barcode scanner windows, orange maintenance panels, small control console, warning labels, compact modular prop with clear front and service back, isolated GLB, PBR painted steel rubber and glass, no room, no floor plane
```

**Технически:** ширина 6 м, глубина 3 м, высота 3.5 м; нижняя плоскость на
`Y=0`; не объединять с комнатой или стеной.

### 6. Вертикальный пневматический коллектор

**Референсы:** `concept_pneumatic_mail.jpg`, `concept_disappearance_point.jpg`  
**Файл:** `assets/models/props/pneumatic_mail_manifold_6way.glb`  
**Роль:** связывает этажи вертикально, создаёт узнаваемую почтовую функцию.

**Промпт:**

```text
Large six-way industrial pneumatic postal mail manifold, vertical cast iron pipe junction with six numbered branches, transparent capsule inspection windows, brass pressure gauges, red and cyan indicator lamps, bolted flanges, maintenance hatch, heavy wall brackets, isolated GLB prop, PBR rusted metal glass and painted steel, no environment
```

**Технически:** высота 8–10 м, нижний и верхний фланцы должны быть соосны;
ветви должны заканчиваться стандартными фланцами для процедурного соединения.

### 7. Клетка грузового подъёмника

**Референсы:** `concept_transit_canyon.jpg`, `concept_energy_center.jpg`  
**Файл:** `assets/models/props/freight_lift_cage_module.glb`  
**Роль:** настоящий вертикальный транспорт для курьеров и посылок.

**Промпт:**

```text
Open industrial freight elevator cage for a colossal postal shaft, grated floor, four sliding safety gates, pulley and counterweight hardware, guide wheels, control box with route display, emergency brake, warning placards, visible structural frame, isolated GLB module, PBR steel and rubber, no enclosed room, no background
```

**Технически:** кабина 6×6 м, высота 3.2 м; плоский пол и четыре стороны,
которые можно закрывать/открывать коллизиями.

### 8. Центральный узел «Нулевой километр»

**Референсы:** `concept_zero_km.jpg`  
**Файл:** `assets/models/chunks/zero_kilometer_hub.glb`  
**Роль:** графовый junction node с четырьмя реальными выходами, а не
декоративный круг в пустоте.

**Промпт:**

```text
Massive circular brutalist postal routing junction hub, walkable reinforced concrete and steel ring platform, four clearly separated radial bridge sockets at cardinal directions, central monumental first-mailbox kiosk, recessed route lights, cable channels, underside structural ribs and four load-bearing support towers, isolated modular GLB, no floating unsupported slab, PBR concrete and steel
```

**Технически:** диаметр 28–32 м, четыре входа шириной 5 м, каждый вход должен
заканчиваться конструктивным стыком. Центр оставить свободным для интерактива.

### 9. Почтовая стена с адресными ячейками

**Референсы:** `concept_living_tier.jpg`, `concept_lost_found.jpg`  
**Файл:** `assets/models/props/numbered_mailbox_wall_module.glb`  
**Роль:** игрок должен понимать, что он в почтовой мегаструктуре.

**Промпт:**

```text
Dense modular wall of numbered residential postal mailboxes, four vertical rows of mismatched metal doors, hundreds of small address labels, occupied and unoccupied indicator lamps, maintenance slots, narrow service conduit, concrete back slab and side connection brackets, isolated GLB prop, PBR painted metal concrete and emissive lights, flat back, no room
```

**Технически:** ширина 8 м, высота 5 м, глубина 0.8 м, задняя плоскость ровная;
номерные таблички должны быть геометрией или текстурой, не Label3D внутри модели.

### 10. Приёмный жёлоб исчезновения посылок

**Референсы:** `concept_disappearance_point.jpg`, `concept_acoustic_drop_point.jpg`  
**Файл:** `assets/models/props/parcel_disappearance_chute.glb`  
**Роль:** труднодоступная точка доставки и понятный почтовый интерактив.

**Промпт:**

```text
Large brutalist postal parcel disappearance chute, deep sloped metal receiving funnel ending in a dark vertical shaft, roller conveyor approach, address scanner, yellow hazard lamps, service ladder and maintenance railing, side wall mounting brackets, isolated GLB prop, PBR concrete painted steel rubber and emissive lights, no surrounding room
```

**Технически:** входной роликовый участок на `Y=0`, край жёлоба не должен быть
фальшивой дырой в воздухе; нужен внешний корпус, к которому можно добавить
коллизию.

---

## P1 — ещё 5 моделей для наполнения и лора

### 11. Клетка архива невостребованных посылок

**Референсы:** `concept_undelivered_archive.jpg`, `concept_lost_found.jpg`  
**Файл:** `assets/models/props/unclaimed_parcel_archive_cage.glb`

```text
Tall locked archive cage packed with dusty postal parcels and stamped envelopes, steel mesh panels, numbered seals, small red alarm lamps, inspection hatch, bent shelf, one parcel protruding through the bars, isolated GLB prop, PBR steel cardboard dust and emissive red lights, flat base, no room
```

### 12. Центральный стол карантина с красной посылкой

**Референсы:** `concept_quarantine_block.jpg`, `concept_incident_department.jpg`  
**Файл:** `assets/models/props/quarantine_parcel_exam_table.glb`

```text
Heavy quarantine examination table for a postal megastructure, concrete pedestal, steel framed transparent containment cage, red sealed parcel inside, warning beacon, barcode reader, emergency intercom and yellow hazard labels, isolated GLB prop, PBR concrete steel glass and emissive red light, no room
```

### 13. Бюро происшествий: картотечная стена

**Референсы:** `concept_incident_department.jpg`, `concept_route_bureau.jpg`  
**Файл:** `assets/models/props/incident_casefile_wall.glb`

```text
Brutalist postal incident department casefile wall, tall steel filing cabinets, open drawers with route folders, red status lamps, punched cards, paper notices, old intercom and a narrow maintenance catwalk, modular flat-back prop, isolated GLB, PBR painted steel paper concrete and emissive red lights
```

### 14. Исторический почтовый экспонат

**Референсы:** `concept_postal_museum.jpg`  
**Файл:** `assets/models/props/postal_history_exhibit.glb`

```text
Single industrial postal history exhibit, antique hand-operated stamp press on a metal plinth, small glass display case with old envelopes, engraved plaque frame, guarded museum lamp, traces of dust, brutalist archive aesthetic, isolated GLB prop, PBR iron glass paper and concrete, no room or floor
```

### 15. Антенная площадка связи

**Референсы:** `concept_upper_antennas.jpg`, `concept_void_tier.jpg`  
**Файл:** `assets/models/chunks/postal_antenna_platform.glb`

```text
Modular high-altitude postal communications platform, narrow grated walkable deck with concrete equipment pedestal, two rusted satellite dishes, vertical relay mast, cable anchor points, safety railing, warning beacon, structural underside bracket, isolated GLB module, PBR weathered steel concrete glass and cables, no floating platform, clear attachment points on all sides
```

---

## Что не генерировать

1. Не генерировать целую комнату изнутри одним мешем — получится замкнутый
   «пузырь» с плохими нормалями и невозможной коллизией.
2. Не генерировать безопорные круглые платформы, если у них нет входов,
   абатментов, колонн или подвесов.
3. Не генерировать очередные абстрактные башни: их уже достаточно. Сейчас нужны
   связи между корпусами, лестницы, шахты, почтовая техника и адресные поверхности.
4. Не использовать одну бетонную текстуру на весь объект. В промпте явно указывать
   состав материалов.
5. Не объединять в один GLB мост, здание, лестницу и фон. Каждый объект должен
   иметь один понятный функциональный слот.

## Порядок генерации

1. `stair_core_tower.glb`
2. `facade_bay_door_opening.glb`
3. `building_to_building_bridge.glb`
4. `external_stair_flight_9m.glb`
5. `postal_sorting_machine_bank.glb`
6. `pneumatic_mail_manifold_6way.glb`
7. `freight_lift_cage_module.glb`
8. `zero_kilometer_hub.glb`
9. `numbered_mailbox_wall_module.glb`
10. `parcel_disappearance_chute.glb`

Эти десять объектов сначала дадут рабочий многоуровневый граф. Остальные пять
добавят лор, архив, карантин, музей и верхний антенный ярус.
