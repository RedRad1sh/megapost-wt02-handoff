## Сборка модели сканера

Сцена `assets/models/scanner/service/scanner_service.gltf` самодостаточна в игре (зависимости: соседний `.bin` и три PNG). Python и Blender не нужны игроку. Для повторной сборки геометрии запустите `build_model.py --meshopt <путь к meshoptimizer.dll>` из Python с NumPy и SciPy. Подходит `blender.shared/meshoptimizer.dll` из Blender 5.3. Донор — сохранённый `assets/models/scanner/scanner_drone_rigged.glb`. Скрипт не меняет донора и карты.

GLTF +Z вперёд, +Y вверх, исходный масштаб. У `Optic_Gimbal` шарнир в основании цилиндрического объектива, `Optic_Focus` — ход вдоль оси линзы, `EmitterSocket` — точка на её передней кромке, локальный +Z сокета направлен по оптической оси. Две нижние подвески и петли жгута отвешены отдельно; защитная клетка и наружный корпус следуют одной жёсткой кости. Пять игровых клипов и их амплитуды находятся в `motion.py`.
