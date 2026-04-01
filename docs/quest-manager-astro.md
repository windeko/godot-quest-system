# Квест "Find Astro" — пошаговое прохождение

Это описание того, что видит игрок на каждом этапе квеста и что происходит под капотом.

---

## Шаг 0. До квеста

Игрок летает по галактике. В системе Haven Mark есть планета Prime (research). На ней NPC — профессор Врзорах, главная генетик станции ящеров.

Капсула Астро в космосе **не существует**. Она появится только когда квест будет принят.

**Quest Panel:** пуст, нет активных квестов.

---

## Шаг 1. Получение квеста

Игрок садится на планету Prime в системе Haven Mark. Начинается диалог с NPC.

**Что видит игрок:**
```
Governor: Greetings, traveller.
  > Tell me about this planet.
  > Do you have any quests for me?
  > I'll be on my way.
```

Игрок выбирает "Do you have any quests for me?". Система проверяет: есть ли квесты для этой планеты? Профессор Врзорах представляется и описывает задание:

```
Governor: I am Professor Vrzorakh, Chief Geneticist of this station.
Governor: We detected an anomalous biological signal from Echo Refuge...
Governor: I require a field operative to investigate the source...
  > I'll take the job.
  > Not interested.
```

Игрок принимает. Появляется нотификация: **"NEW MISSION — FIND ASTRO"**.

**Quest Panel показывает:**
```
[SIDE] FIND ASTRO

  ● Go to Echo Refuge system          <- ACTIVE (голубая точка)
  ○ Find the signal source            <- LOCKED (серая)
  ○ Give Astro 5 Frozen Water Crystals <- LOCKED
  ...                                  <- LOCKED
  ...                                  <- LOCKED

PROJECTED OUTCOME
  3000-10000 c    +5 Lizards
```

Обратите внимание: шаг "Gather fake evidence" **скрыт** — игрок его не видит.

---

## Шаг 2. Прибытие в Echo Refuge

Игрок открывает Galaxy Map, выбирает систему Echo Refuge и совершает прыжок.

**Что происходит при входе в систему:**
1. Нотификация: **"OBJECTIVE COMPLETE — Go to Echo Refuge system"**
2. Шаг "go_to_echo" становится COMPLETED (зелёная галочка)
3. Шаг "find_capsule" автоматически становится ACTIVE
4. В космосе появляется капсула Астро (она спавнится только когда этот шаг активен)

**Quest Panel:**
```
  ✓ Go to Echo Refuge system          <- COMPLETED (зелёная, зачёркнута)
  ● Find the signal source            <- ACTIVE
  ○ Give Astro 5 Frozen Water Crystals
  ...
  ...
```

---

## Шаг 3. Нахождение капсулы

Игрок летит по системе и видит вращающуюся капсулу. Подлетает ближе — появляется подсказка "Press E to investigate". Нажимает E.

**Что происходит:**
1. Астро добавлен в экипаж
2. Нотификация: **"OBJECTIVE COMPLETE — Find the signal source"**
3. Запускается диалог первой встречи с Астро (шутки про Coldplay, реакции экипажа)
4. Шаг "give_water" становится ACTIVE

**Quest Panel:**
```
  ✓ Go to Echo Refuge system
  ✓ Find the signal source
  ● Give Astro 5 Frozen Water Crystals    <- ACTIVE, есть кнопка [?] с подсказкой
  ...
  ...
```

Кнопка [?] показывает подсказку от ATLAS: "Astro seems dehydrated after hours in the capsule. Check your cargo for water crystals."

---

## Шаг 4. Вода для Астро

Игроку нужно 5 Frozen Water Crystals. Он может:
- Уже иметь их в карго (купил ранее на станции)
- Купить на любой торговой планете
- Найти в космосе (лут с пиратов)

**Когда 5 кристаллов есть в карго**, через ~1 секунду автоматически запускается диалог:

```
Astro: Captain. I need water.
Astro: Eight hours in a sealed capsule with recycled air...
Astro: You have frozen water crystals in cargo. Five units would do.
  > Give 5 Frozen Water Crystals to Astro.
  > Not now.
```

Игрок отдаёт воду.

**Что происходит:**
1. 5 кристаллов исчезают из карго
2. Нотификация: **"OBJECTIVE COMPLETE — Give Astro 5 Frozen Water Crystals"**
3. Астро благодарит и предлагает план обмана — вместо себя отдать профессору фальшивые обломки
4. В Quest Panel появляется **новый шаг** (раньше был скрыт):

**Quest Panel:**
```
  ✓ Go to Echo Refuge system
  ✓ Find the signal source
  ✓ Give Astro 5 Frozen Water Crystals
  ● Gather 2 Circuit Boards, 2 Quantum Cells, 5 Metal Ore    <- НОВЫЙ! был скрыт
  ○ Return to Professor Vrzorakh on Prime
  ○ Deliver the report
```

Кнопка [?] у нового шага: "Astro's plan: bring fake salvage to the Professor instead of the real specimen."

---

## Шаг 5. Сбор фальшивых улик (опционально)

Игроку нужно собрать:
- 2 Circuit Boards
- 2 Quantum Cells
- 5 Metal Ore

Можно купить на торговых станциях или найти в космосе.

**Когда все предметы в карго** — шаг автоматически завершается:
1. Нотификация: **"OBJECTIVE COMPLETE — Gather 2 Circuit Boards, 2 Quantum Cells, 5 Metal Ore"**
2. Шаг "return_to_prime" становится ACTIVE

**Важно:** этот шаг опциональный. Игрок может вернуться к профессору без улик и просто сдать Астро.

**Quest Panel:**
```
  ✓ Go to Echo Refuge system
  ✓ Find the signal source
  ✓ Give Astro 5 Frozen Water Crystals
  ✓ Gather 2 Circuit Boards, 2 Quantum Cells, 5 Metal Ore
  ● Return to Professor Vrzorakh on Prime    <- ACTIVE, есть [?]
  ○ Deliver the report
```

Кнопка [?]: "Captain, navigation data indicates Professor Vrzorakh is stationed on planet Prime in the Haven Mark system. Plotting optimal jump route." (голос ATLAS)

---

## Шаг 6. Возвращение на Prime

Игрок летит обратно в Haven Mark и садится на планету Prime.

**При посадке:**
1. Нотификация: **"OBJECTIVE COMPLETE — Return to Professor Vrzorakh on Prime"**
2. Шаг "deliver_report" становится ACTIVE

**Quest Panel:**
```
  ✓ Go to Echo Refuge system
  ✓ Find the signal source
  ✓ Give Astro 5 Frozen Water Crystals
  ✓ Gather 2 Circuit Boards, 2 Quantum Cells, 5 Metal Ore
  ✓ Return to Professor Vrzorakh on Prime
  ● Deliver the report    <- ACTIVE
```

---

## Шаг 7. Моральный выбор

Игрок говорит с NPC и спрашивает про задание.

```
Governor: You have returned. Report. What did you find at Echo Refuge?
Governor: Proceed. What was the source of the signal?
```

**Если у игрока есть и Астро, и фальшивые улики — две опции:**
```
  > I found a living creature. Here it is.           <- сдать Астро
  > The source was destroyed. I recovered salvage.   <- обмануть
```

**Если только Астро (без улик) — одна опция:**
```
  > I found a living creature. Here it is.
```

### Вариант A: Сдать Астро

```
Governor: A living organism. Unclassified genus. Remarkable.
Governor: This will require extensive analysis. Tissue samples, neural mapping...
Governor: Your compensation has been processed. Efficient work, operative.
```

**Результат:**
- Астро удалён из экипажа навсегда
- +10 000 кредитов
- +5 репутации Lizards
- Нотификация: **"MISSION COMPLETE — FIND ASTRO"**

### Вариант B: Обмануть профессора

```
Governor: Destroyed. That is... suboptimal.
Governor: However, salvaged components may still contain residual trace data.
Governor: Minimal yield, but acceptable. Your payment stands.
```

**Результат:**
- Астро остаётся в экипаже
- 2 Circuit Boards, 2 Quantum Cells, 5 Metal Ore изымаются из карго
- +3 000 кредитов
- +5 репутации Lizards
- Нотификация: **"MISSION COMPLETE — FIND ASTRO"**

---

## После завершения

Квест перемещается из "активных" в "завершённые". Quest Panel снова пуст (пока нет других квестов).

Если игрок вернётся на Prime и спросит про квесты — NPC ответит "Not at the moment."

Если игрок сохранит и загрузит игру — состояние квеста (завершён + какой вариант выбрал) сохраняется.

---

## Альтернативный путь: Отмена квеста

В любой момент до завершения игрок может открыть Quest Panel и нажать "ABANDON MISSION".

**Результат:**
- Квест отменён
- Нотификация: **"MISSION ABANDONED — FIND ASTRO"**
- Штраф: -10 репутации Lizards (будет применён когда система репутации реализована)
- Квест нельзя взять повторно

---

## Визуальная сводка состояний шагов

| Статус | Иконка | Текст | Описание |
|--------|--------|-------|----------|
| ACTIVE | ● голубая | Обычный, яркий | Текущая цель |
| COMPLETED | ✓ зелёная | Зачёркнутый, тусклый | Выполнено |
| LOCKED | ○ серая | "..." | Ещё недоступно |
| HIDDEN | — | Не показан | Появится позже |
