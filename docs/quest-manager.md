# Как работает Quest Manager

## 1. Хранение квестов

Все квесты лежат в папке `data/quests/` как отдельные JSON-файлы. Один файл = один квест. Например, `find_astro.json`:

```json
{
  "id": "find_astro",
  "title_key": "QUEST_FIND_ASTRO_TITLE",
  "type": "SIDE",
  "planet": "Prime",
  "system": "Haven Mark",
  "steps": [...],
  "rewards": {...},
  "abandon_penalty": [...]
}
```

Рядом лежит `_index.json` — простой массив имён квестов: `["find_astro"]`. Он нужен потому что в экспортированном билде Godot не может сканировать папки внутри `.pck` архива.

---

## 2. Загрузка при старте игры

Когда игра запускается, автолоад `QuestManager` вызывает `_ready()`:

1. Открывает `_index.json`, читает массив `["find_astro"]`
2. Для каждого ID загружает файл `data/quests/find_astro.json`
3. Парсит JSON и кладёт в словарь `_definitions["find_astro"] = {...}`

Это **только определения** — шаблоны квестов. Никакого прогресса игрока здесь нет. Как книга рецептов — рецепты есть, но ничего ещё не готовится.

---

## 3. Игрок спрашивает про квест на планете

Игрок садится на планету -> загружается `planet-surface.gd` -> запускает диалог из `default.dialogue`.

NPC говорит "Greetings, traveller" и показывает 3 варианта. Игрок выбирает **"Do you have any quests for me?"**.

Диалог переходит в секцию `~ check_quests`:

```
if not GameState.has_planet_quests()
    => no_quests
```

`GameState.has_planet_quests()` берёт имя текущей планеты и системы из `GameState.landed_planet` и спрашивает QuestManager:

```
QuestManager.has_quests_for_planet("Prime", "Haven Mark")
```

QuestManager проверяет:
- Есть ли квест с `planet: "Prime"` и `system: "Haven Mark"` в определениях?
- Этот квест ещё не принят, не завершён, не отменён?

Если да -> `true` -> диалог показывает квестовую ветку.

---

## 4. Принятие квеста

Игрок выбирает "I'll take the job". Диалог выполняет:

```
do QuestManager.accept_quest("find_astro")
```

Что происходит внутри `accept_quest()`:

1. Берёт определение из `_definitions["find_astro"]`
2. Создаёт **рантайм-состояние** в `_active_quests["find_astro"]`:
   ```
   {
     "status": "ACTIVE",
     "steps": {
       "go_to_echo": "ACTIVE",      <- первый шаг сразу активен
       "find_capsule": "LOCKED",
       "give_water": "LOCKED",
       "gather_fake_evidence": "LOCKED",
       "return_to_prime": "LOCKED",
       "deliver_report": "LOCKED"
     },
     "hidden": {
       "gather_fake_evidence": true   <- скрыт в UI
     },
     "flags": {}
   }
   ```
3. Показывает нотификацию "NEW MISSION -- FIND ASTRO"

Теперь квест виден в Quest Panel.

---

## 5. Отображение в Quest Panel

Когда игрок открывает Quest Panel (кнопка QUESTS или клавиша J), вызывается:

```
QuestManager.get_active_quests_for_ui()
```

Этот метод **объединяет** определение (шаблон) с рантайм-состоянием (прогресс):
- Берёт шаги из определения (названия, подсказки)
- Берёт статусы из рантайма (ACTIVE/LOCKED/COMPLETED)
- Переводит все строки через `tr()` (локализация)
- Скрывает шаги где `hidden: true`
- Собирает награды (для ветвящихся наград показывает диапазон: "3000-10000 c")

Результат — массив словарей в формате который Quest Panel уже умеет рисовать.

---

## 6. Автоматическое продвижение шагов

Квестовые проверки работают в нескольких местах:

### 6a. Вход в звёздную систему (universe.gd)

При прыжке в новую систему вызывается `_check_system_quest_steps()`:

```gdscript
if GameState.current_system == "Echo Refuge"
   and QuestManager.get_step_status("find_astro", "go_to_echo") == "ACTIVE":
    QuestManager.complete_step("find_astro", "go_to_echo")
```

Прилетел в Echo Refuge -> шаг "go_to_echo" завершён.

### 6b. Что делает complete_step()

1. Меняет статус шага: `"go_to_echo": "COMPLETED"`
2. Показывает нотификацию "OBJECTIVE COMPLETE"
3. **Автоматически активирует следующий шаг**: находит первый LOCKED шаг в порядке определения (пропуская скрытые) и ставит ему "ACTIVE"

Так `"find_capsule"` становится ACTIVE.

### 6c. Спавн капсулы (universe.gd)

Сразу после проверки шагов вызывается `_try_spawn_astro_capsule()`:

```gdscript
if GameState.current_system != "Echo Refuge": return
if GameState.has_crew_member("astro"): return
if QuestManager.get_step_status("find_astro", "find_capsule") != "ACTIVE": return
# спавним капсулу
```

Капсула появляется **только** когда шаг "find_capsule" активен. Без квеста — нет капсулы.

### 6d. Сбор капсулы (astro-capsule.gd)

Игрок подходит и нажимает E:

```gdscript
GameState.add_crew_member("astro", GameState.current_system)
if QuestManager.get_step_status("find_astro", "find_capsule") == "ACTIVE":
    QuestManager.complete_step("find_astro", "find_capsule")
```

Астро добавлен в экипаж -> шаг завершён -> следующий шаг "give_water" становится ACTIVE. Запускается диалог первой встречи (`astro_rescue.dialogue`).

---

## 7. Проверка предметов в карго (Таймер)

В `universe.gd` работает таймер (раз в секунду) с двумя проверками:

### 7a. Вода для Астро

```gdscript
func _check_water_quest_trigger():
    if шаг "give_water" ACTIVE
       and Астро в экипаже
       and в карго >= 5 Frozen Water Crystals:
        -> запустить диалог astro_rescue_water.dialogue
```

Диалог предлагает отдать воду. Если игрок соглашается:
- 5 кристаллов удаляются из карго
- Шаг "give_water" завершён
- Шаг "gather_fake_evidence" **раскрывается** (hidden -> false) и **активируется**
- Устанавливается флаг `water_given = true`

### 7b. Фальшивые улики

```gdscript
func _check_fake_evidence_quest():
    if шаг "gather_fake_evidence" ACTIVE
       and в карго >= 2 Circuit Boards
       and >= 2 Quantum Cells
       and >= 5 Metal Ore:
        -> завершить шаг "gather_fake_evidence"
```

Когда предметы собраны -> шаг завершён -> "return_to_prime" становится ACTIVE.

---

## 8. Посадка на планету квестодателя (planet-surface.gd)

```gdscript
func _check_quest_landing():
    if планета == "Prime" and система == "Haven Mark"
       and шаг "return_to_prime" ACTIVE:
        -> завершить шаг "return_to_prime"
```

Шаг "deliver_report" становится ACTIVE.

---

## 9. Моральный выбор (финал)

Игрок говорит с NPC и спрашивает про квест. `default.dialogue`:

```
if шаг "deliver_report" ACTIVE -> ветка return_branch
```

NPC спрашивает что нашёл. Варианты зависят от состояния:

**Если есть Астро в экипаже И фальшивые улики в карго:**
- "Я нашёл живое существо" -> сдать Астро
- "Источник уничтожен, вот обломки" -> обмануть

**Если есть Астро но нет улик:**
- Только "Я нашёл живое существо"

**Сдать Астро:**
```
do GameState.crew.erase("astro")           <- Астро удалён из экипажа
do QuestManager.complete_step(...)
do QuestManager.complete_quest("find_astro", "give_astro")  <- ключ награды
```

**Обмануть:**
```
do QuestManager.remove_from_cargo(...)     <- предметы изъяты
do QuestManager.complete_quest("find_astro", "trick")       <- другой ключ
```

---

## 10. Завершение квеста

`complete_quest("find_astro", "give_astro")` внутри:

1. Берёт массив наград по ключу `"give_astro"` из определения:
   ```json
   [
     { "type": "MONEY", "amount": 10000 },
     { "type": "FACTION_REP", "target": "Lizards", "amount": 5 }
   ]
   ```
2. Применяет каждую награду:
   - **MONEY** -> `_add_money(10000)` — добавляет кредиты игроку
   - **FACTION_REP** -> пока логирует warning (система репутации не реализована)
3. Переносит квест из `_active_quests` в `_completed_quests`
4. Показывает нотификацию "MISSION COMPLETE"

---

## 11. Отмена квеста

Если игрок нажимает "ABANDON MISSION" в Quest Panel:

1. Логирует warning о штрафе (`-10 Lizards rep` — пока не применяется)
2. Переносит квест в `_abandoned_quests`
3. Показывает нотификацию "MISSION ABANDONED"

Отменённый квест нельзя взять повторно — `is_quest_available()` проверяет что квест не в `_abandoned_quests`.

---

## 12. Сохранение и загрузка

При сохранении игры `GameState.save_to_slot()` вызывает:

```gdscript
data["quests"] = QuestManager.serialize()
```

Сериализуется: `_active_quests`, `_completed_quests`, `_abandoned_quests` — весь рантайм-прогресс.

При загрузке — `QuestManager.deserialize(data)` восстанавливает состояние. Определения загружаются заново из JSON (они не меняются).

При новой игре — `QuestManager.reset()` очищает всё.

---

## Схема потока данных

```
data/quests/*.json          -> _definitions (шаблоны, read-only)
                                    |
accept_quest()              -> _active_quests (рантайм-состояние)
                                    |
complete_step()             -> обновляет статусы шагов, активирует следующий
                                    |
get_active_quests_for_ui()  -> объединяет шаблон + состояние -> Quest Panel
                                    |
complete_quest()            -> применяет награды -> _completed_quests
                                    |
serialize() / deserialize() -> save/load через GameState
```

---

## 13. Data-driven триггеры

Квестовые триггеры описываются в JSON, а не в коде. QuestManager обрабатывает их через три метода:

### on_system_entered(system_name)
Вызывается из `universe.gd` при прыжке в новую систему. QuestManager проходит по всем активным квестам и проверяет `triggers.on_system_enter` — если система совпадает и шаг ACTIVE, завершает его.

### on_planet_landed(planet, system)
Вызывается из `planet-surface.gd` при посадке. Аналогично проверяет `triggers.on_planet_land`.

### check_cargo_triggers()
Вызывается по таймеру (раз в секунду) из `universe.gd`. Проверяет два типа:

- **cargo_checks** — если все предметы из списка есть в карго, автозавершает шаг
- **dialogue_triggers** — если шаг ACTIVE + экипаж + предметы на месте, запускает диалог (один раз за сессию)

Пример из `find_astro.json`:
```json
"triggers": {
    "on_system_enter": {
        "system": "Echo Refuge",
        "completes_step": "go_to_echo"
    },
    "cargo_checks": [
        {
            "completes_step": "gather_fake_evidence",
            "items": [
                { "path": "res://data/items/circuit_boards.tres", "count": 2 }
            ]
        }
    ],
    "dialogue_triggers": [
        {
            "step": "give_water",
            "requires_crew": "astro",
            "requires_items": [
                { "path": "res://data/items/frozen_water_crystals.tres", "count": 5 }
            ],
            "dialogue": "res://data/dialogue/astro_rescue_water.dialogue"
        }
    ]
}
```

Благодаря этому `universe.gd` и `planet-surface.gd` не содержат хардкода ID квестов — они вызывают один метод QuestManager, а тот сам знает что проверять.

---

## 14. Prerequisites (зависимости между квестами)

Поле `"requires"` в JSON квеста — массив ID квестов, которые должны быть завершены:

```json
"requires": ["find_astro"]
```

`is_quest_available()` проверяет что все ID из `requires` есть в `_completed_quests`. Если хотя бы один не завершён — квест недоступен и не появится в диалоге.

Пустой массив `[]` = нет зависимостей.

---

## 15. Валидация JSON при загрузке

При загрузке каждого `.json` QuestManager проверяет:
- Файл открывается и парсится как валидный JSON
- Корневой элемент — Dictionary
- Присутствуют обязательные поля: `id`, `type`, `steps`, `rewards`
- `steps` — непустой массив
- Каждый шаг имеет поле `id`

Если любая проверка не проходит — `push_error()` с указанием файла и проблемы. Квест не загружается.

---

## 16. Создание нового квеста

1. Скопировать `data/quests/_quest_template.json` в `data/quests/your_quest_id.json`
2. Заполнить все поля (шаблон содержит документацию для каждого поля)
3. Добавить ID в `data/quests/_index.json`
4. Добавить ключи перевода в `data/translations/ui.csv`
5. Если квест требует диалогов — создать `.dialogue` + `.csv` файлы

---

## Ключевые файлы

| Файл | Роль |
|------|------|
| `scripts/quest-manager.gd` | Автолоад, ядро системы |
| `data/quests/_index.json` | Индекс квестовых файлов |
| `data/quests/_quest_template.json` | Шаблон с документацией полей |
| `data/quests/find_astro.json` | Определение квеста |
| `scenes/ui/quest-panel/quest-panel.gd` | UI панель квестов |
| `scenes/universe/universe.gd` | Вызывает QuestManager.on_system_entered(), check_cargo_triggers() |
| `scenes/planet-surface/planet-surface.gd` | Вызывает QuestManager.on_planet_landed() |
| `scenes/space/astro-capsule/astro-capsule.gd` | Вызывает QuestManager.complete_step() при сборе |
| `data/dialogue/planets/default.dialogue` | Диалог выдачи и сдачи квеста |
| `data/dialogue/astro_rescue_water.dialogue` | Диалог с водой для Астро |
| `scripts/game-state.gd` | Save/load, has_planet_quests() |
| `data/translations/ui.csv` | Локализация квестовых строк |
